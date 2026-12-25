// アカウントを削除したときに、データが残らず消えるかのテスト。`npm run test:functions` で実行する。
import assert from 'node:assert/strict';
import { createRequire } from 'node:module';
import { test } from 'node:test';

const require = createRequire(new URL('../functions/index.js', import.meta.url));
const { initializeApp } = require('firebase-admin/app');
const { getAuth } = require('firebase-admin/auth');
const { getFirestore } = require('firebase-admin/firestore');

initializeApp({ projectId: 'demo-group-wakeup' });
const db = getFirestore();
const auth = getAuth();

async function waitFor(check, what) {
  for (let i = 0; i < 100; i++) {
    if (await check()) return;
    await new Promise((r) => setTimeout(r, 200));
  }
  assert.fail(`時間切れ：${what}`);
}

const gone = async (path) => !(await db.doc(path).get()).exists;

/** すべてのデータの場所と中身（消し残しを探すため）。 */
async function dump(ref = db) {
  const out = [];
  for (const c of await ref.listCollections()) {
    for (const d of await c.listDocuments()) {
      const snap = await d.get();
      if (snap.exists) out.push([d.path, JSON.stringify(snap.data())]);
      out.push(...(await dump(d)));
    }
  }
  return out;
}

test('アカウントを削除すると、その人のデータは全部消え、ほかの人のデータは残る', async () => {
  await auth.createUser({ uid: 'alice' });
  await auth.createUser({ uid: 'bob' });
  const w = db.batch();
  const set = (path, data) => w.set(db.doc(path), data);
  set('users/alice', { name: 'ありす', groupId: 'g1', groupIds: ['g1', 'g2'], leftGroupIds: ['g3'] });
  set('users/bob', { name: 'ぼぶ', groupId: 'g1', groupIds: ['g1', 'g3'], blocked: ['alice', 'carol'], blockedNames: { alice: 'ありす', carol: 'きゃろる' } });
  // 2人のグループ・1人だけのグループ・前に抜けたグループ
  set('groups/g1', { name: '朝活', memberIds: ['alice', 'bob'], inviteCode: 'AAA222', groupClipId: 'ca', groupWakeBy: 'ありす' });
  set('groups/g2', { name: '1人', memberIds: ['alice'], inviteCode: 'BBB222' });
  set('groups/g3', { name: '前の', memberIds: ['bob'], inviteCode: 'CCC222', groupClipId: 'cb' });
  set('inviteCodes/AAA222', { groupId: 'g1' });
  set('inviteCodes/BBB222', { groupId: 'g2' });
  for (const [g, u] of [['g1', 'alice'], ['g1', 'bob'], ['g2', 'alice'], ['g3', 'bob']]) set(`groups/${g}/members/${u}`, { name: u === 'alice' ? 'ありす' : 'ぼぶ' });
  for (const g of ['g1', 'g2', 'g3']) {
    set(`groups/${g}/messages/ma`, { kind: 'text', text: 'やあ', from: 'alice' });
    set(`groups/${g}/clips/ca`, { title: '声', ownerId: 'alice' });
    set(`groups/${g}/wakes/alice_2026-12-25`, { uid: 'alice' });
  }
  set('groups/g1/icons/alice', { symbol: 'sun', color: 1 });
  set('groups/g1/talks/ta', { from: 'alice' });
  for (const c of ['voices', 'direct', 'calls', 'live']) {
    set(`groups/g1/${c}/ab`, { from: 'alice', to: 'bob' });
    set(`groups/g1/${c}/ba`, { from: 'bob', to: 'alice' });
  }
  set('groups/g1/calls/ab/callerCandidates/x', { from: 'alice' });
  set('worldRooms/h6/posts/pa', { uid: 'alice', text: 'おはよう' });
  set('feedback/fa', { from: 'alice', text: '意見' });
  set('reports/ra', { by: 'alice', targetUid: 'bob', reason: 'spam', groupId: 'g1' });
  // ほかの人の分
  set('groups/g1/messages/mb', { kind: 'text', text: 'おう', from: 'bob' });
  set('groups/g3/clips/cb', { title: '声', ownerId: 'bob' });
  set('worldRooms/h6/posts/pb', { uid: 'bob', text: 'おはよう' });
  await w.commit();

  await db.doc('deletionRequests/alice').set({ createdAt: new Date() });
  await waitFor(() => gone('deletionRequests/alice').then(async (g) => g && (await gone('inviteCodes/BBB222')) && (await gone('groups/g2/messages/ma'))), '削除が終わらない');

  await assert.rejects(auth.getUser('alice'), { code: 'auth/user-not-found' });
  const left = await dump();
  assert.deepEqual(left.filter(([p, d]) => /alice|ありす/.test(p + d)), []);
  assert.deepEqual(left.map(([p]) => p).sort(), [
    'groups/g1', 'groups/g1/members/bob', 'groups/g1/messages/mb',
    'groups/g3', 'groups/g3/clips/cb', 'groups/g3/members/bob',
    'inviteCodes/AAA222', 'reports/ra', 'users/bob', 'worldRooms/h6/posts/pb',
  ]);
  const g1 = await db.doc('groups/g1').get();
  assert.deepEqual(g1.get('memberIds'), ['bob']);
  assert.equal(g1.get('groupClipId'), 'builtin:beep');
  assert.equal((await db.doc('groups/g3').get()).get('groupClipId'), 'cb');
  const bob = await db.doc('users/bob').get();
  assert.deepEqual([bob.get('blocked'), bob.get('blockedNames')], [['carol'], { carol: 'きゃろる' }]);
  assert.ok(await auth.getUser('bob'));
});
