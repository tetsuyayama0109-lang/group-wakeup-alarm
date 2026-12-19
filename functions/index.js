// サーバー側の処理（Firebase Cloud Functions）。
// 声が届いたら、受け取る人のiPhoneに通知を送る（ロック中でも届く）。
// 公開には Firebase の従量課金プラン（Blaze）と、Apple の通知用の鍵（APNs）の登録が必要。
const { onDocumentCreated } = require('firebase-functions/v2/firestore');
const { initializeApp } = require('firebase-admin/app');
const { getFirestore } = require('firebase-admin/firestore');
const { getMessaging } = require('firebase-admin/messaging');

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
    const token = toUser.get('fcmToken');
    if (!token) return;
    const name = fromMember.get('name') || 'メンバー';
    await sendSafely(db, v.to, {
      token,
      notification: { title: `${name}さんから声が届きました`, body: 'アラームの時刻に、この声で起こします' },
      data: { kind: 'voice', groupId, clipId: String(v.clipId || ''), from: String(v.from) },
      apns: {
        payload: { aps: { sound: 'default', 'content-available': 1 } },
        headers: { 'apns-priority': '10' },
      },
    });
  },
);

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

