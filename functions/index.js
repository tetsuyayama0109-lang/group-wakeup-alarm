// サーバー側の処理（Firebase Cloud Functions）。
// 声が届いたら、受け取る人のiPhoneに通知を送る（ロック中でも届く）。
// 公開には Firebase の従量課金プラン（Blaze）と、Apple の通知用の鍵（APNs）の登録が必要。
const { onDocumentCreated, onDocumentDeleted } = require('firebase-functions/v2/firestore');
const { initializeApp } = require('firebase-admin/app');
const { getFirestore, FieldValue } = require('firebase-admin/firestore');
const { getAuth } = require('firebase-admin/auth');
const { getMessaging } = require('firebase-admin/messaging');
const { defineSecret } = require('firebase-functions/params');
const crypto = require('node:crypto');
const http2 = require('node:http2');

// Apple の通知用の鍵（APNs の .p8）。Apple Developer 登録後に `firebase functions:secrets:set` で入れる
// Apple の鍵が入るまでは、鍵が必要な関数（iPhoneアプリ用）は公開せず、鍵の宣言もしない
// （宣言があるだけで、公開ツールが鍵の保管場所を確認しに行って止まるため）。
// Apple Developer 登録後、公開の仕組みで APPLE_READY=1 を付けると公開される。
const APPLE_READY = process.env.APPLE_READY === '1';
const APNS_KEY = APPLE_READY ? defineSecret('APNS_KEY') : null;
const APNS_KEY_ID = APPLE_READY ? defineSecret('APNS_KEY_ID') : null;
const APNS_TEAM_ID = APPLE_READY ? defineSecret('APNS_TEAM_ID') : null;
const BUNDLE_ID = 'com.groupwakeup.groupWakeup';

initializeApp();
const REGION = 'asia-northeast1';

// 受け取る人が送った人をブロックしているかを確かめる
async function isBlocked(db, recipientUid, senderUid) {
  const user = await db.doc(`users/${recipientUid}`).get();
  const blocked = user.get('blocked') || [];
  return blocked.includes(senderUid);
}

// 声が届いた → 受け取る人に通知
exports.notifyVoice = onDocumentCreated(
  { document: 'groups/{groupId}/voices/{voiceId}', region: REGION },
  async (event) => {
    const v = event.data && event.data.data();
    if (!v || !v.to || v.to === v.from) return;
    const db = getFirestore();
    const { groupId } = event.params;
    if (await isBlocked(db, v.to, v.from)) return;
    const [toUser, fromMember] = await Promise.all([
      db.doc(`users/${v.to}`).get(),
      db.doc(`groups/${groupId}/members/${v.from}`).get(),
    ]);
    const name = fromMember.get('name') || 'メンバー';
    await webPush(db, [v.to], { title: `${name}さんから声が届きました`, body: 'アプリを開くと聞けます', tag: `voice-${groupId}` });
    const token = toUser.get('fcmToken');
    if (!token) return;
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
    const allOthers = (group.get('memberIds') || []).filter((uid) => uid !== m.from);
    const checks = await Promise.all(allOthers.map(async (uid) => ({ uid, blocked: await isBlocked(db, uid, m.from) })));
    const others = checks.filter((c) => !c.blocked).map((c) => c.uid);
    await webPush(db, others, { title: `${name}（${groupName}）`, body, tag: `chat-${groupId}` });
    await Promise.all(others.map(async (uid) => {
      const token = (await db.doc(`users/${uid}`).get()).get('fcmToken');
      if (!token) return;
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

// アカウント削除のリクエスト → すべてのグループから抜け、ユーザーの情報とせかいの朝クラブの投稿を消す
exports.cleanupAccount = onDocumentCreated(
  { document: 'accountDeletions/{uid}', region: REGION, timeoutSeconds: 300, memory: '512MiB', retry: true },
  async (event) => {
    const { uid } = event.params;
    const db = getFirestore();
    const delRef = db.doc(`accountDeletions/${uid}`);
    // 再試行で二重実行されても安全なように、リクエストがまだあるか確かめる
    if (!(await delRef.get()).exists) return;
    const userRef = db.doc(`users/${uid}`);
    const user = await userRef.get();
    const groupIds = user.exists ? (user.get('groupIds') || []) : [];
    const currentGroupId = user.exists ? user.get('groupId') : null;
    if (currentGroupId && !groupIds.includes(currentGroupId)) groupIds.push(currentGroupId);
    // グループごとに抜ける（cleanupMember が声とアイコンを片づける）
    for (const gid of groupIds) {
      const gref = db.doc(`groups/${gid}`);
      const memRef = db.doc(`groups/${gid}/members/${uid}`);
      await db.runTransaction(async (tx) => {
        const [g, mem] = await Promise.all([tx.get(gref), tx.get(memRef)]);
        if (!g.exists) return;
        const ids = (g.get('memberIds') || []).filter((id) => id !== uid);
        if (ids.length === 0) {
          tx.delete(gref);
        } else {
          tx.update(gref, { memberIds: ids });
        }
        if (mem.exists) tx.delete(memRef);
      });
    }
    // せかいの朝クラブの投稿を消す
    for (const h of ['h4', 'h5', 'h6', 'h7', 'h8']) {
      const posts = await db.collection(`worldRooms/${h}/posts`).where('uid', '==', uid).select().get();
      await Promise.all(posts.docs.map((d) => d.ref.delete()));
    }
    // ユーザー情報を消す
    if (user.exists) await userRef.delete();
    // ログイン情報を消す（クライアント側で requires-recent-login になっても、ここで確実に消す）
    try { await getAuth().deleteUser(uid); } catch (_) {}
    // 片づけのリクエストを最後に消す（ここまで成功しないと消えないので、途中で失敗しても再試行で最後まで終わる）
    await delRef.delete();
  },
);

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
      if (await isBlocked(db, uid, t.from)) return;
      const user = await db.doc(`users/${uid}`).get();
      const token = user.get('pttToken');
      if (!token || user.get('pttGroupId') !== groupId) return;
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
    if (await isBlocked(db, t.to, t.from)) return;
    const [fromMember, user] = await Promise.all([
      db.doc(`groups/${groupId}/members/${t.from}`).get(),
      db.doc(`users/${t.to}`).get(),
    ]);
    const name = fromMember.get('name') || 'メンバー';
    const token = user.get('pttToken');
    if (!token || user.get('pttGroupId') !== groupId) return;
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
    const allOthers = (group.get('memberIds') || []).filter((uid) => uid !== t.from);
    const checks = await Promise.all(allOthers.map(async (uid) => ({ uid, blocked: await isBlocked(db, uid, t.from) })));
    const others = checks.filter((c) => !c.blocked).map((c) => c.uid);
    await webPush(db, others, { title: `${name}さんがトランシーバーで話しました`, body: 'アプリを開くと聞けます', tag: `talk-${groupId}` });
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
    if (await isBlocked(db, t.to, t.from)) return;
    const fromMember = await db.doc(`groups/${groupId}/members/${t.from}`).get();
    const name = fromMember.get('name') || 'メンバー';
    await webPush(db, [t.to], { title: `${name}さんから、あなたにだけ声が届きました`, body: 'アプリを開くと聞けます', tag: `direct-${groupId}` });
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
    if (await isBlocked(db, c.to, c.from)) return;
    const fromMember = await db.doc(`groups/${groupId}/members/${c.from}`).get();
    const name = fromMember.get('name') || 'メンバー';
    await webPush(db, [c.to], { title: `${name}さんから電話です`, body: '通知を押してアプリを開くと出られます', tag: `call-${groupId}` });
  },
);

// users/{uid}.webTokens（Web版の通知の届け先）に通知を送る。届かなくなった届け先は消す
async function webPush(db, uids, { title, body, tag }) {
  await Promise.all(uids.map(async (uid) => {
    const user = await db.doc(`users/${uid}`).get();
    const tokens = (user.get('webTokens') || []).filter((t) => typeof t === 'string');
    if (tokens.length === 0) return;
    const res = await getMessaging().sendEachForMulticast({
      tokens,
      webpush: {
        notification: { title, body, tag, icon: '/icons/Icon-192.png', renotify: true },
        fcmOptions: { link: '/' },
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
    if (await isBlocked(db, c.to, c.from)) return;
    const [toUser, fromMember] = await Promise.all([
      db.doc(`users/${c.to}`).get(),
      db.doc(`groups/${groupId}/members/${c.from}`).get(),
    ]);
    const voipToken = toUser.get('voipToken');
    if (!voipToken) return;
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
    req.on('data', () => {});
    req.on('end', () => { client.close(); resolve(status); });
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
