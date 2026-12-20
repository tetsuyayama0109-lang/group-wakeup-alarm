// 動作確認のために作ったテスト用グループを、本番から片づける。
// 使い方: node scripts/cleanup-test-groups.mjs 招待コード1,招待コード2
// Firebase の秘密鍵（GOOGLE_APPLICATION_CREDENTIALS）で動く。
//
// 消すもの: グループとその中身（メンバー・声・録音・チャット・トランシーバーなど全部）、招待コード、
// そのグループにしか入っていないメンバーの利用者情報とログイン（匿名）。
// ほかのグループにも入っている人は、そのグループの記録だけ外して、本人は残す。
import { initializeApp, applicationDefault } from 'firebase-admin/app';
import { getFirestore, FieldValue } from 'firebase-admin/firestore';
import { getAuth } from 'firebase-admin/auth';

// 本物のグループ。ここに書いた招待コードは、どんなことがあっても消さない。
const PROTECTED = new Set(['4S35J7']);

const codes = (process.argv[2] ?? '')
  .split(',')
  .map((c) => c.trim().toUpperCase())
  .filter(Boolean);
if (codes.length === 0) {
  console.error('消す招待コードを指定してください');
  process.exit(1);
}
for (const c of codes) {
  if (PROTECTED.has(c)) {
    console.error(`${c} は本物のグループなので消しません`);
    process.exit(1);
  }
}

initializeApp({ credential: applicationDefault(), projectId: 'group-wakeup' });
const db = getFirestore();
const auth = getAuth();

for (const code of codes) {
  const inv = await db.doc(`inviteCodes/${code}`).get();
  if (!inv.exists) {
    console.log(`${code}: 見つかりません（もう消えています）`);
    continue;
  }
  const gid = inv.get('groupId');
  const gref = db.doc(`groups/${gid}`);
  const g = await gref.get();
  const memberIds = g.exists ? (g.get('memberIds') ?? []) : [];
  if (g.exists && PROTECTED.has(g.get('inviteCode'))) {
    console.error(`${code}: 本物のグループにつながっているので消しません`);
    process.exit(1);
  }
  const members = await gref.collection('members').get();
  console.log(`${code}: 「${g.get('name')}」 メンバー ${memberIds.length}人`);
  for (const m of members.docs) console.log(`  - ${m.get('name')}`);

  // グループと中身を全部消す
  await db.recursiveDelete(gref);
  await inv.ref.delete();

  // メンバーの後片づけ
  let removedUsers = 0;
  for (const uid of memberIds) {
    const uref = db.doc(`users/${uid}`);
    const u = await uref.get();
    const others = (u.exists ? (u.get('groupIds') ?? []) : []).filter((x) => x !== gid);
    if (others.length === 0) {
      if (u.exists) await uref.delete();
      try {
        await auth.deleteUser(uid);
      } catch (_) {}
      removedUsers++;
    } else {
      const update = { groupIds: FieldValue.arrayRemove(gid) };
      if (u.get('groupId') === gid) update.groupId = others[0];
      await uref.update(update);
    }
  }
  console.log(`${code}: 消しました（利用者 ${removedUsers}人も削除）`);
}
