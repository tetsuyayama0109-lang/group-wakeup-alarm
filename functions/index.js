// サーバー側の処理（Firebase Cloud Functions）。
// 声が届いたら、受け取る人のiPhoneに通知を送る（ロック中でも届く）。
// 公開には Firebase の従量課金プラン（Blaze）と、Apple の通知用の鍵（APNs）の登録が必要。
const { onDocumentCreated, onDocumentDeleted } = require('firebase-functions/v2/firestore');
const { initializeApp } = require('firebase-admin/app');
const { FieldPath, FieldValue, getFirestore } = require('firebase-admin/firestore');
const { getAuth } = require('firebase-admin/auth');
const { getMessaging } = require('firebase-admin/messaging');
const { defineSecret } = require('firebase-functions/params');
const crypto = require('node:crypto');
const fs = require('node:fs');
const http2 = require('node:http2');
const path = require('node:path');
const { isQuiet } = require('./quiet');

// Apple の通知用の鍵（APNs の .p8）。Apple Developer 登録後に `firebase functions:secrets:set` で入れる
// Apple の鍵が入るまでは、鍵が必要な関数（iPhoneアプリ用）は公開せず、鍵の宣言もしない
// （宣言があるだけで、公開ツールが鍵の保管場所を確認しに行って止まるため）。
// 公開の仕組み（deploy-functions.yml）が、鍵を入れたあとに functions/apple-ready という空のファイルを置くと公開される。
// 環境変数では、公開ツールの中にも、動いているサーバーにも伝わらないため、ファイルで伝える。
const APPLE_READY = fs.existsSync(path.join(__dirname, 'apple-ready'));
const APNS_KEY = APPLE_READY ? defineSecret('APNS_KEY') : null;
const APNS_KEY_ID = APPLE_READY ? defineSecret('APNS_KEY_ID') : null;
const APNS_TEAM_ID = APPLE_READY ? defineSecret('APNS_TEAM_ID') : null;
const BUNDLE_ID = 'com.groupwakeup.groupWakeup';

initializeApp();
const REGION = 'asia-northeast1';

// 声が届いた → 受け取る人に通知
exports.notifyVoice = onDocumentCreated(
  { document: 'groups/{groupId}/voices/{voiceId}', region: REGION },
  async (event) => {
    const v = event.data && event.data.data();
    if (!v || !v.to || v.to === v.from) return;
    const db = getFirestore();
    const { groupId } = event.params;
    const [toUser, fromMember] = await Promise.all([
      db.doc(`users/${v.to}`).get(),
      db.doc(`groups/${groupId}/members/${v.from}`).get(),
    ]);
    const name = fromMember.get('name') || 'メンバー';
    await webPush(db, v.from, [v.to], { title: `${name}さんから声が届きました`, body: 'アプリを開くと聞けます', tag: `voice-${groupId}` }, groupId);
    const token = toUser.get('fcmToken');
    if (!token || hasBlocked(toUser, v.from)) return;
    await sendSafely(db, v.to, {
      token,
      notification: { title: `${name}さんから声が届きました`, body: 'アプリを開くと聞けます' },
      data: { kind: 'voice', groupId, clipId: String(v.clipId || ''), from: String(v.from) },
      apns: {
        payload: { aps: { sound: 'default', 'content-available': 1 } },
        headers: { 'apns-priority': '10' },
      },
    });
  },
);

// 声が届いた → 受け取る人のiPhoneアプリで、画面を消していてもそのまま声を流す（Push to Talk 通知）。
// 受け取りをオフにしている人と、寝ている時間の人には流さない（上の notifyVoice の通知だけ）
if (APPLE_READY) exports.notifyVoiceTalk = onDocumentCreated(
  { document: 'groups/{groupId}/voices/{voiceId}', region: REGION, secrets: [APNS_KEY, APNS_KEY_ID, APNS_TEAM_ID] },
  async (event) => {
    const v = event.data && event.data.data();
    if (!v || !v.to || v.to === v.from) return;
    const db = getFirestore();
    const { groupId, voiceId } = event.params;
    const [user, toMember, fromMember] = await Promise.all([
      db.doc(`users/${v.to}`).get(),
      db.doc(`groups/${groupId}/members/${v.to}`).get(),
      db.doc(`groups/${groupId}/members/${v.from}`).get(),
    ]);
    if (!playsAloud(user, toMember, groupId, v.from)) return;
    // アプリ側は "v:" で始まるものを「声を送る」の声として読み込む
    const status = await sendApns(user.get('pttToken'), `${BUNDLE_ID}.voip-ptt`, 'pushtotalk', {
      activeSpeaker: fromMember.get('name') || 'メンバー',
      groupId,
      talkId: `v:${voiceId}`,
    });
    if (status === 410 || status === 400) await db.doc(`users/${v.to}`).update({ pttToken: null });
  },
);

// 届いた声を、受け取る人のiPhoneでそのまま流すか
function playsAloud(user, member, groupId, from) {
  if (!user.get('pttToken') || user.get('pttGroupId') !== groupId || hasBlocked(user, from)) return false;
  // 声の合図に対応した版のアプリだけ（古い版に送ると、話し中の表示だけが残る）
  if (!user.get('pttVoices') || (user.get('muteVoices') || []).includes(groupId)) return false;
  const woke = member.get('wokeAt');
  const offset = user.get('utcOffset');
  return !isQuiet(member.get('plannedMinute'), woke ? woke.toMillis() : null, Number.isInteger(offset) ? offset : 540, Date.now());
}

// チャットに書き込みがあった → ほかのメンバーに通知
exports.notifyMessage = onDocumentCreated(
  { document: 'groups/{groupId}/messages/{messageId}', region: REGION },
  async (event) => {
    const m = event.data && event.data.data();
    if (!m || !m.from || (m.kind !== 'text' && m.kind !== 'voice')) return;
    const db = getFirestore();
    const { groupId } = event.params;
    const [group, fromMember] = await Promise.all([
      db.doc(`groups/${groupId}`).get(),
      db.doc(`groups/${groupId}/members/${m.from}`).get(),
    ]);
    const name = fromMember.get('name') || 'メンバー';
    const groupName = group.get('name') || 'グループ';
    const body = m.kind === 'voice' ? '声のメッセージ' : String(m.text || '').slice(0, 100);
    const others = (group.get('memberIds') || []).filter((uid) => uid !== m.from);
    await webPush(db, m.from, others, { title: `${name}（${groupName}）`, body, tag: `chat-${groupId}` }, groupId);
    await Promise.all(others.map(async (uid) => {
      const user = await db.doc(`users/${uid}`).get();
      const token = user.get('fcmToken');
      if (!token || hasBlocked(user, m.from)) return;
      await sendSafely(db, uid, {
        token,
        notification: { title: `${name}（${groupName}）`, body },
        data: { kind: 'message', groupId },
        apns: { payload: { aps: { sound: 'default' } }, headers: { 'apns-priority': '10' } },
      });
    }));
  },
);

// グループが削除された → 中身（チャット・録音・記録など）と招待コードを消し、メンバーの一覧からも外す
exports.cleanupGroup = onDocumentDeleted(
  { document: 'groups/{groupId}', region: REGION, timeoutSeconds: 300, memory: '512MiB' },
  async (event) => {
    const g = event.data && event.data.data();
    if (!g) return;
    const db = getFirestore();
    const { groupId } = event.params;
    await db.recursiveDelete(db.doc(`groups/${groupId}`));
    if (g.inviteCode) {
      const invite = db.doc(`inviteCodes/${g.inviteCode}`);
      if ((await invite.get()).get('groupId') === groupId) await invite.delete();
    }
    await Promise.all((g.memberIds || []).map((uid) => db.runTransaction(async (tx) => {
      const ref = db.doc(`users/${uid}`);
      const u = await tx.get(ref);
      if (!u.exists) return;
      const others = (u.get('groupIds') || []).filter((id) => id !== groupId);
      const update = {
        groupIds: FieldValue.arrayRemove(groupId),
        muteVoices: FieldValue.arrayRemove(groupId),
        muteTalks: FieldValue.arrayRemove(groupId),
      };
      if (u.get('groupId') === groupId) update.groupId = others.length ? others[others.length - 1] : FieldValue.delete();
      if (u.get('alarmGroupId') === groupId) update.alarmGroupId = others.length ? '' : FieldValue.delete();
      tx.update(ref, update);
    })));
  },
);

// グループを抜けた → その人のアイコンと、送った声・受け取った声を消す（本人のアプリからは、もう消せないため）。
// チャットと、ライブラリに保存した録音と、グループの目覚まし音は残す
exports.cleanupMember = onDocumentDeleted(
  { document: 'groups/{groupId}/members/{uid}', region: REGION },
  async (event) => {
    const db = getFirestore();
    const { groupId, uid } = event.params;
    const gref = db.doc(`groups/${groupId}`);
    const group = await gref.get();
    // グループごと消えたときは cleanupGroup が消す。すぐ入り直した人の声は消さない
    if (!group.exists || (group.get('memberIds') || []).includes(uid)) return;
    const [voicesTo, voicesFrom, directTo, directFrom, talks, clips] = await Promise.all([
      gref.collection('voices').where('to', '==', uid).select().get(),
      gref.collection('voices').where('from', '==', uid).select().get(),
      gref.collection('direct').where('to', '==', uid).select().get(),
      gref.collection('direct').where('from', '==', uid).select().get(),
      gref.collection('talks').where('from', '==', uid).select().get(),
      gref.collection('clips').where('ownerId', '==', uid).select('title').get(),
    ]);
    const sent = clips.docs.filter((d) => d.id !== group.get('groupClipId') && String(d.get('title') || '').endsWith('さんへの録音'));
    const docs = [voicesTo, voicesFrom, directTo, directFrom, talks].flatMap((s) => s.docs).concat(sent);
    await Promise.all([gref.collection('icons').doc(uid).delete(), ...docs.map((d) => d.ref.delete())]);
  },
);

// アカウントの削除の申し込み → その人のデータを全部消し、最後にログインの登録も消す。
// 途中で失敗したら自動でやり直すので、何度動いても同じ結果になるように書く
exports.deleteAccount = onDocumentCreated(
  { document: 'deletionRequests/{uid}', region: REGION, timeoutSeconds: 540, memory: '512MiB', retry: true },
  async (event) => {
    const db = getFirestore();
    const { uid } = event.params;
    // 消している間に、ほかの端末から新しく書き込まれないように、先にログインを止める
    await ignoreMissingUser(getAuth().updateUser(uid, { disabled: true }));
    await ignoreMissingUser(getAuth().revokeRefreshTokens(uid));

    const user = await db.doc(`users/${uid}`).get();
    const joined = await db.collection('groups').where('memberIds', 'array-contains', uid).select().get();
    // 前に抜けたグループにも、チャットや録音が残っている
    const leftGroups = [user.get('leftGroupIds') || []].flat().filter((id) => /^[\w-]+$/.test(id));
    const groupIds = new Set([...joined.docs.map((d) => d.id), ...leftGroups]);
    for (const groupId of groupIds) await eraseFromGroup(db, groupId, uid);

    const rooms = ['h4', 'h5', 'h6', 'h7', 'h8'];
    await eraseAll(db, rooms.map((room) => db.collection(`worldRooms/${room}/posts`).where('uid', '==', uid)));
    await eraseAll(db, [db.collection('feedback').where('from', '==', uid)]);
    // この人が送った通報は、通報された側への対応のために残し、だれが送ったかだけ消す
    for (const name of ['reports', 'worldReports']) {
      const sent = await db.collection(name).where('by', '==', uid).select().get();
      await Promise.all(sent.docs.map((d) => d.ref.update({ by: null })));
    }
    // この人をブロックしていた人の一覧からも外す
    const blockers = await db.collection('users').where('blocked', 'array-contains', uid).select().get();
    await Promise.all(
      blockers.docs.map((d) =>
        d.ref.update(new FieldPath('blocked'), FieldValue.arrayRemove(uid), new FieldPath('blockedNames', uid), FieldValue.delete()),
      ),
    );
    await db.doc(`users/${uid}`).delete();
    await ignoreMissingUser(getAuth().deleteUser(uid));
    await db.doc(`deletionRequests/${uid}`).delete();
  },
);

// グループから外し、その人が書いたもの・録ったもの・記録を消す。最後の1人ならグループごと消す
async function eraseFromGroup(db, groupId, uid) {
  const gref = db.doc(`groups/${groupId}`);
  const alive = await db.runTransaction(async (tx) => {
    const group = await tx.get(gref);
    if (!group.exists) return false;
    const members = group.get('memberIds') || [];
    const rest = members.filter((id) => id !== uid);
    if (members.includes(uid) && rest.length === 0) {
      tx.delete(gref); // 中身は cleanupGroup が消す
      return false;
    }
    const member = await tx.get(gref.collection('members').doc(uid));
    const clipId = group.get('groupClipId');
    const clip = clipId && !clipId.startsWith('builtin:') ? await tx.get(gref.collection('clips').doc(clipId)) : null;
    const update = { memberIds: rest };
    if (clip && clip.get('ownerId') === uid) update.groupClipId = 'builtin:beep';
    if (member.exists && group.get('groupWakeBy') === member.get('name')) update.groupWakeBy = '';
    tx.update(gref, update);
    return true;
  });
  if (!alive) return;
  const by = (name, field) => gref.collection(name).where(field, '==', uid);
  await eraseAll(db, [
    by('messages', 'from'),
    by('clips', 'ownerId'),
    by('wakes', 'uid'),
    by('talks', 'from'),
    ...['voices', 'direct', 'calls', 'live'].flatMap((name) => [by(name, 'from'), by(name, 'to')]),
  ]);
  await gref.collection('icons').doc(uid).delete();
  await gref.collection('members').doc(uid).delete();
}

// 条件に合うものを、その下にあるもの（電話の接続情報など）ごと消す。録音の中身は読み込まない
async function eraseAll(db, queries) {
  for (const q of queries) {
    const snap = await q.select().get();
    for (let i = 0; i < snap.docs.length; i += 50) {
      await Promise.all(snap.docs.slice(i, i + 50).map((d) => db.recursiveDelete(d.ref)));
    }
  }
}

async function ignoreMissingUser(promise) {
  try {
    await promise;
  } catch (e) {
    if (!e || e.code !== 'auth/user-not-found') throw e;
  }
}

// トランシーバーで話した → 同じグループのメンバーのiPhoneで、そのまま声を流す（Push to Talk 通知）
if (APPLE_READY) exports.notifyTalk = onDocumentCreated(
  { document: 'groups/{groupId}/talks/{talkId}', region: REGION, secrets: [APNS_KEY, APNS_KEY_ID, APNS_TEAM_ID] },
  async (event) => {
    const t = event.data && event.data.data();
    if (!t || !t.from) return;
    const db = getFirestore();
    const { groupId, talkId } = event.params;
    const [group, fromMember] = await Promise.all([
      db.doc(`groups/${groupId}`).get(),
      db.doc(`groups/${groupId}/members/${t.from}`).get(),
    ]);
    const name = fromMember.get('name') || 'メンバー';
    const others = (group.get('memberIds') || []).filter((uid) => uid !== t.from);
    await Promise.all(others.map(async (uid) => {
      const user = await db.doc(`users/${uid}`).get();
      const token = user.get('pttToken');
      if (!token || user.get('pttGroupId') !== groupId || hasBlocked(user, t.from) || mutesTalks(user, groupId)) return;
      const status = await sendApns(token, `${BUNDLE_ID}.voip-ptt`, 'pushtotalk', { activeSpeaker: name, groupId, talkId });
      if (status === 410 || status === 400) await db.doc(`users/${uid}`).update({ pttToken: null });
    }));
  },
);

// 個人あてのトランシーバー → その人のiPhoneだけで、ロック中でもそのまま声を流す
if (APPLE_READY) exports.notifyDirectTalk = onDocumentCreated(
  { document: 'groups/{groupId}/direct/{talkId}', region: REGION, secrets: [APNS_KEY, APNS_KEY_ID, APNS_TEAM_ID] },
  async (event) => {
    const t = event.data && event.data.data();
    if (!t || !t.from || !t.to) return;
    const db = getFirestore();
    const { groupId, talkId } = event.params;
    const [fromMember, user] = await Promise.all([
      db.doc(`groups/${groupId}/members/${t.from}`).get(),
      db.doc(`users/${t.to}`).get(),
    ]);
    const name = fromMember.get('name') || 'メンバー';
    const token = user.get('pttToken');
    if (!token || user.get('pttGroupId') !== groupId || hasBlocked(user, t.from) || mutesTalks(user, groupId)) return;
    // アプリ側は "d:" で始まるものを個人あてとして読み込む
    const status = await sendApns(token, `${BUNDLE_ID}.voip-ptt`, 'pushtotalk', {
      activeSpeaker: `${name}（あなたにだけ）`,
      groupId,
      talkId: `d:${talkId}`,
    });
    if (status === 410 || status === 400) await db.doc(`users/${t.to}`).update({ pttToken: null });
  },
);

// ---- Web版（ホーム画面に追加したiPhoneを含む）への通知 ----
// Apple の鍵がなくても動くよう、iPhoneアプリ用の関数とは分けてある。

// トランシーバーで話した（録音で届いた）→ ほかのメンバーに通知
exports.notifyWebTalk = onDocumentCreated(
  { document: 'groups/{groupId}/talks/{talkId}', region: REGION },
  async (event) => {
    const t = event.data && event.data.data();
    if (!t || !t.from) return;
    const db = getFirestore();
    const { groupId } = event.params;
    const [group, fromMember] = await Promise.all([
      db.doc(`groups/${groupId}`).get(),
      db.doc(`groups/${groupId}/members/${t.from}`).get(),
    ]);
    const name = fromMember.get('name') || 'メンバー';
    const others = (group.get('memberIds') || []).filter((uid) => uid !== t.from);
    await webPush(db, t.from, others, { title: `${name}さんがトランシーバーで話しました`, body: 'アプリを開くと聞けます', tag: `talk-${groupId}` }, groupId);
  },
);

// 個人あてのトランシーバー → その人だけに通知
exports.notifyWebDirect = onDocumentCreated(
  { document: 'groups/{groupId}/direct/{talkId}', region: REGION },
  async (event) => {
    const t = event.data && event.data.data();
    if (!t || !t.from || !t.to) return;
    const db = getFirestore();
    const { groupId } = event.params;
    const fromMember = await db.doc(`groups/${groupId}/members/${t.from}`).get();
    const name = fromMember.get('name') || 'メンバー';
    await webPush(db, t.from, [t.to], { title: `${name}さんから、あなたにだけ声が届きました`, body: 'アプリを開くと聞けます', tag: `direct-${groupId}` }, groupId);
  },
);

// 電話がかかった → 受ける人に通知（Web版は通知を押すとアプリが開く）
exports.notifyWebCall = onDocumentCreated(
  { document: 'groups/{groupId}/calls/{callId}', region: REGION },
  async (event) => {
    const c = event.data && event.data.data();
    if (!c || c.status !== 'ringing' || !c.to) return;
    const db = getFirestore();
    const { groupId } = event.params;
    const fromMember = await db.doc(`groups/${groupId}/members/${c.from}`).get();
    const name = fromMember.get('name') || 'メンバー';
    await webPush(db, c.from, [c.to], { title: `${name}さんから電話です`, body: '通知を押してアプリを開くと出られます', tag: `call-${groupId}` }, groupId);
  },
);

// user（users/{uid} の中身）が from をブロックしているか。ブロックした人からの通知は送らない
function hasBlocked(user, from) {
  return (user.get('blocked') || []).includes(from);
}

// トランシーバーの声を受け取らない設定にしているか
function mutesTalks(user, groupId) {
  return (user.get('muteTalks') || []).includes(groupId);
}

// users/{uid}.webTokens（Web版の通知の届け先）に、from からの通知を送る。届かなくなった届け先は消す
async function webPush(db, from, uids, { title, body, tag }, groupId = '') {
  await Promise.all(uids.map(async (uid) => {
    const user = await db.doc(`users/${uid}`).get();
    if (hasBlocked(user, from)) return;
    const tokens = (user.get('webTokens') || []).filter((t) => typeof t === 'string');
    if (tokens.length === 0) return;
    const res = await getMessaging().sendEachForMulticast({
      tokens,
      webpush: {
        notification: { title, body, tag, icon: '/icons/Icon-192.png', renotify: true },
        fcmOptions: { link: groupId ? `/?g=${groupId}` : '/' }, // 押したら、そのグループを開く
        headers: { Urgency: 'high' },
      },
    });
    const dead = [];
    res.responses.forEach((r, i) => {
      const code = r.error && r.error.code;
      if (code === 'messaging/registration-token-not-registered' || code === 'messaging/invalid-registration-token' || code === 'messaging/invalid-argument') {
        dead.push(tokens[i]);
      }
    });
    console.log(`webPush ${tag}: sent ${res.successCount}/${tokens.length}, removed ${dead.length}`);
    if (dead.length) await db.doc(`users/${uid}`).update({ webTokens: FieldValue.arrayRemove(...dead) });
  }));
}

// 送れない通知用ID（アプリを消した端末など）は消しておく
async function sendSafely(db, uid, message) {
  try {
    await getMessaging().send(message);
  } catch (e) {
    const code = e && e.code;
    if (code === 'messaging/registration-token-not-registered' || code === 'messaging/invalid-registration-token') {
      await db.doc(`users/${uid}`).update({ fcmToken: null });
    } else {
      throw e;
    }
  }
}


// 電話がかかった → 受ける人のiPhoneを、ロック中でも普通の電話のように鳴らす（VoIP通知）
if (APPLE_READY) exports.ringCall = onDocumentCreated(
  { document: 'groups/{groupId}/calls/{callId}', region: REGION, secrets: [APNS_KEY, APNS_KEY_ID, APNS_TEAM_ID] },
  async (event) => {
    const c = event.data && event.data.data();
    if (!c || c.status !== 'ringing' || !c.to || !c.uuid) return;
    const db = getFirestore();
    const { groupId, callId } = event.params;
    const [toUser, fromMember] = await Promise.all([
      db.doc(`users/${c.to}`).get(),
      db.doc(`groups/${groupId}/members/${c.from}`).get(),
    ]);
    const voipToken = toUser.get('voipToken');
    if (!voipToken || hasBlocked(toUser, c.from)) return;
    const name = fromMember.get('name') || 'メンバー';
    const status = await sendApns(voipToken, `${BUNDLE_ID}.voip`, 'voip', { id: c.uuid, nameCaller: name, callId, groupId, from: c.from });
    if (status === 410 || status === 400) await db.doc(`users/${c.to}`).update({ voipToken: null });
  },
);

// APNs に通知（VoIP・Push to Talk）を送る。返り値は HTTP の状態コード
function sendApns(token, topic, pushType, payload) {
  const jwt = apnsJwt();
  return new Promise((resolve, reject) => {
    const client = http2.connect('https://api.push.apple.com');
    client.on('error', reject);
    const req = client.request({
      ':method': 'POST',
      ':path': `/3/device/${token}`,
      authorization: `bearer ${jwt}`,
      'apns-topic': topic,
      'apns-push-type': pushType,
      'apns-priority': '10',
      'apns-expiration': '0',
    });
    let status = 0;
    req.on('response', (h) => { status = h[':status']; });
    let reason = '';
    req.on('data', (d) => { reason += d; });
    req.on('end', () => {
      client.close();
      if (status !== 200) console.error(`APNs（${pushType}）に断られました`, status, reason);
      resolve(status);
    });
    req.on('error', (e) => { client.close(); reject(e); });
    req.end(JSON.stringify({ aps: {}, ...payload }));
  });
}

function apnsJwt() {
  const b64 = (o) => Buffer.from(JSON.stringify(o)).toString('base64url');
  const head = b64({ alg: 'ES256', kid: APNS_KEY_ID.value().trim() });
  const body = b64({ iss: APNS_TEAM_ID.value().trim(), iat: Math.floor(Date.now() / 1000) });
  const sig = crypto.sign('sha256', Buffer.from(`${head}.${body}`), { key: APNS_KEY.value(), dsaEncoding: 'ieee-p1363' });
  return `${head}.${body}.${sig.toString('base64url')}`;
}
