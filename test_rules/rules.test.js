// Firestoreセキュリティルールのテスト。`npm test` でエミュレータを立てて実行する。
import { readFileSync } from 'node:fs';
import { after, before, beforeEach, test } from 'node:test';
import { assertFails, assertSucceeds, initializeTestEnvironment } from '@firebase/rules-unit-testing';
import { arrayRemove, arrayUnion, deleteDoc, doc, getDoc, increment, serverTimestamp, setDoc, updateDoc, writeBatch, addDoc, collection, getDocs, Bytes, query, where } from 'firebase/firestore';

let env;
before(async () => {
  env = await initializeTestEnvironment({
    projectId: 'demo-group-wakeup',
    firestore: { rules: readFileSync(new URL('../firestore.rules', import.meta.url), 'utf8') },
  });
});
after(() => env.cleanup());
beforeEach(() => env.clearFirestore());

const db = (uid) => env.authenticatedContext(uid).firestore();
const member = (name) => ({ name, plannedMinute: 420, wokeAt: null, voicesReceived: 0 });

// アプリと同じ手順でグループを作る
async function createGroup(uid, gid = 'g1', code = 'ABC234') {
  const d = db(uid);
  const b = writeBatch(d);
  b.set(doc(d, 'groups', gid), { name: '朝活', inviteCode: code, memberIds: [uid], createdAt: serverTimestamp() });
  b.set(doc(d, 'inviteCodes', code), { groupId: gid });
  b.set(doc(d, `groups/${gid}/members/${uid}`), member('A'));
  b.set(doc(d, 'users', uid), { name: 'A', groupId: gid });
  await assertSucceeds(b.commit());
}

// アプリと同じ手順で参加する
async function join(uid, gid = 'g1', code = 'ABC234') {
  const d = db(uid);
  await assertSucceeds(getDoc(doc(d, 'inviteCodes', code)));
  await assertSucceeds(updateDoc(doc(d, 'groups', gid), { memberIds: arrayUnion(uid) }));
  const b = writeBatch(d);
  b.set(doc(d, `groups/${gid}/members/${uid}`), member('B'));
  b.set(doc(d, 'users', uid), { name: 'B', groupId: gid });
  await assertSucceeds(b.commit());
}

test('グループを作って、招待コードで参加できる', async () => {
  await createGroup('alice');
  await join('bob');
  await assertSucceeds(getDoc(doc(db('bob'), 'groups', 'g1')));
});

test('ログインしていない人は何も読めない', async () => {
  await createGroup('alice');
  const anon = env.unauthenticatedContext().firestore();
  await assertFails(getDoc(doc(anon, 'groups', 'g1')));
  await assertFails(getDoc(doc(anon, 'inviteCodes', 'ABC234')));
});

test('メンバー以外はグループの中身を読めず、招待コードの一覧も取れない', async () => {
  await createGroup('alice');
  await assertFails(getDoc(doc(db('eve'), 'groups', 'g1')));
  await assertFails(getDocs(collection(db('eve'), 'groups/g1/messages')));
  await assertFails(getDocs(collection(db('eve'), 'inviteCodes')));
});

test('参加するとき、自分以外の人を足したりグループ名を変えたりできない', async () => {
  await createGroup('alice');
  await assertFails(updateDoc(doc(db('eve'), 'groups', 'g1'), { memberIds: arrayUnion('eve', 'mallory') }));
  await assertFails(updateDoc(doc(db('eve'), 'groups', 'g1'), { memberIds: ['eve'] }));
  await assertFails(updateDoc(doc(db('eve'), 'groups', 'g1'), { name: '乗っ取り' }));
});

test('起きた時刻は自分の分だけ変えられる。他人には声の数を1つ増やすことだけできる', async () => {
  await createGroup('alice');
  await join('bob');
  await assertSucceeds(updateDoc(doc(db('bob'), 'groups/g1/members/bob'), { wokeAt: new Date() }));
  await assertFails(updateDoc(doc(db('bob'), 'groups/g1/members/alice'), { wokeAt: new Date() }));
  await assertSucceeds(updateDoc(doc(db('bob'), 'groups/g1/members/alice'), { voicesReceived: increment(1) }));
  await assertFails(updateDoc(doc(db('bob'), 'groups/g1/members/alice'), { voicesReceived: increment(5) }));
});

test('チャットはメンバーが自分の名前でだけ送れて、消せない', async () => {
  await createGroup('alice');
  await join('bob');
  const msg = (from) => ({ kind: 'text', text: 'おはよう', from, createdAt: serverTimestamp() });
  const ref = await assertSucceeds(addDoc(collection(db('bob'), 'groups/g1/messages'), msg('bob')));
  await assertFails(addDoc(collection(db('bob'), 'groups/g1/messages'), msg('alice')));
  await assertFails(addDoc(collection(db('eve'), 'groups/g1/messages'), msg('eve')));
  await assertFails(setDoc(doc(db('bob'), ref.path), { ...msg('bob'), text: '改ざん' }));
});

test('チャットの声のメッセージは録音をつけて送れる（文字のメッセージや大きすぎる録音はだめ）', async () => {
  await createGroup('alice');
  await join('bob');
  const voice = (audio, kind = 'voice') => ({ kind, text: '0:03', from: 'bob', audio, createdAt: serverTimestamp() });
  const col = collection(db('bob'), 'groups/g1/messages');
  await assertSucceeds(addDoc(col, voice(Bytes.fromUint8Array(new Uint8Array(1000)))));
  await assertFails(addDoc(col, voice(Bytes.fromUint8Array(new Uint8Array(1000)), 'text')));
  await assertFails(addDoc(col, voice(Bytes.fromUint8Array(new Uint8Array(1000001)))));
  await assertFails(addDoc(col, voice('録音ではない文字')));
});

test('ご意見は自分の名前でだけ送れて、だれも読めない', async () => {
  const fb = (from, text = 'アラームが小さい') => ({ from, text, platform: 'web', createdAt: serverTimestamp() });
  const ref = await assertSucceeds(addDoc(collection(db('bob'), 'feedback'), fb('bob')));
  await assertFails(addDoc(collection(db('bob'), 'feedback'), fb('alice')));
  await assertFails(addDoc(collection(db('bob'), 'feedback'), fb('bob', '')));
  await assertFails(addDoc(collection(db('bob'), 'feedback'), fb('bob', 'あ'.repeat(1001))));
  await assertFails(addDoc(collection(env.unauthenticatedContext().firestore(), 'feedback'), fb('bob')));
  await assertFails(getDoc(doc(db('bob'), ref.path)));
});

test('つなぐための設定はログインした人が読めるだけで、書けない', async () => {
  await env.withSecurityRulesDisabled((c) => setDoc(doc(c.firestore(), 'config/ice'), { servers: [] }));
  await assertSucceeds(getDoc(doc(db('bob'), 'config/ice')));
  await assertFails(getDoc(doc(env.unauthenticatedContext().firestore(), 'config/ice')));
  await assertFails(setDoc(doc(db('bob'), 'config/ice'), { servers: [] }));
  await assertFails(getDoc(doc(db('bob'), 'config/other')));
});

test('他人のユーザー情報は読めない', async () => {
  await createGroup('alice');
  await assertFails(getDoc(doc(db('bob'), 'users', 'alice')));
});

const clip = (uid, size = 1000, extra = {}) => ({
  title: 'おはよう', seconds: 3, ownerId: uid, audio: Bytes.fromUint8Array(new Uint8Array(size)),
  createdAt: serverTimestamp(), ...extra,
});

test('録音はメンバーが自分の名前で保存でき、大きすぎるものや他人名義は保存できない', async () => {
  await createGroup('alice');
  await join('bob');
  await assertSucceeds(setDoc(doc(db('bob'), 'groups/g1/clips/c1'), clip('bob')));
  await assertSucceeds(getDoc(doc(db('alice'), 'groups/g1/clips/c1')));
  await assertFails(setDoc(doc(db('bob'), 'groups/g1/clips/c2'), clip('alice')));
  await assertFails(setDoc(doc(db('bob'), 'groups/g1/clips/c3'), clip('bob', 1000001)));
  await assertFails(setDoc(doc(db('eve'), 'groups/g1/clips/c4'), clip('eve')));
  await assertFails(getDoc(doc(db('eve'), 'groups/g1/clips/c1')));
});

test('声はグループの録音をメンバーに送れる。目覚まし音はグループの録音だけ選べる', async () => {
  await createGroup('alice');
  await join('bob');
  await assertSucceeds(setDoc(doc(db('bob'), 'groups/g1/clips/c1'), clip('bob')));
  const voice = (from, to, clipId) => ({ from, to, clipId, createdAt: serverTimestamp() });
  await assertSucceeds(addDoc(collection(db('bob'), 'groups/g1/voices'), voice('bob', 'alice', 'c1')));
  await assertFails(addDoc(collection(db('bob'), 'groups/g1/voices'), voice('alice', 'alice', 'c1')));
  await assertFails(addDoc(collection(db('bob'), 'groups/g1/voices'), voice('bob', 'eve', 'c1')));
  await assertFails(addDoc(collection(db('bob'), 'groups/g1/voices'), voice('bob', 'alice', 'nope')));
  // 片づけ：送った人か受け取った人だけが消せる
  await assertSucceeds(setDoc(doc(db('bob'), 'groups/g1/voices/v9'), voice('bob', 'alice', 'c1')));
  await assertSucceeds(setDoc(doc(db('bob'), 'groups/g1/voices/v8'), voice('bob', 'alice', 'c1')));
  await join('carol');
  await assertFails(deleteDoc(doc(db('carol'), 'groups/g1/voices/v9')));
  // 「聞いた」は受け取った人だけが、その時刻だけを書ける
  await assertFails(updateDoc(doc(db('bob'), 'groups/g1/voices/v9'), { heardAt: serverTimestamp() }));
  await assertFails(updateDoc(doc(db('carol'), 'groups/g1/voices/v9'), { heardAt: serverTimestamp() }));
  await assertFails(updateDoc(doc(db('alice'), 'groups/g1/voices/v9'), { heardAt: serverTimestamp(), clipId: 'c2' }));
  await assertSucceeds(updateDoc(doc(db('alice'), 'groups/g1/voices/v9'), { heardAt: serverTimestamp() }));
  await assertSucceeds(deleteDoc(doc(db('alice'), 'groups/g1/voices/v9')));
  await assertSucceeds(deleteDoc(doc(db('bob'), 'groups/g1/voices/v8')));
  await assertSucceeds(updateDoc(doc(db('alice'), 'groups', 'g1'), { groupClipId: 'c1' }));
  await assertFails(updateDoc(doc(db('alice'), 'groups', 'g1'), { groupClipId: 'nope' }));
  await assertSucceeds(setDoc(doc(db('bob'), 'groups/g1/clips/c2'), clip('bob')));
  await assertFails(updateDoc(doc(db('eve'), 'groups', 'g1'), { groupClipId: 'c2' }));
  // みんなの起きる時刻
  await assertSucceeds(updateDoc(doc(db('alice'), 'groups', 'g1'), { groupWakeMinute: 390, groupWakeBy: 'アリス', groupWakeAt: serverTimestamp() }));
  await assertFails(updateDoc(doc(db('alice'), 'groups', 'g1'), { groupWakeMinute: 2000, groupWakeBy: 'アリス', groupWakeAt: serverTimestamp() }));
  await assertFails(updateDoc(doc(db('eve'), 'groups', 'g1'), { groupWakeMinute: 390, groupWakeBy: 'イブ', groupWakeAt: serverTimestamp() }));
});

test('起きた記録は自分の分を1日1件だけ残せて、あとから変えられない', async () => {
  await createGroup('alice');
  await join('bob');
  const wake = (uid, day, minute = 400) => ({ uid, day, minute, planned: 420, createdAt: serverTimestamp() });
  await assertSucceeds(setDoc(doc(db('alice'), 'groups/g1/wakes/alice_2026-12-20'), wake('alice', '2026-12-20')));
  await assertSucceeds(getDocs(collection(db('bob'), 'groups/g1/wakes')));
  await assertFails(setDoc(doc(db('alice'), 'groups/g1/wakes/alice_2026-12-20'), wake('alice', '2026-12-20', 300)));
  await assertFails(setDoc(doc(db('alice'), 'groups/g1/wakes/bob_2026-12-20'), wake('bob', '2026-12-20')));
  await assertFails(setDoc(doc(db('alice'), 'groups/g1/wakes/alice_2026-12-21'), wake('alice', '2026-12-20')));
  await assertFails(setDoc(doc(db('alice'), 'groups/g1/wakes/alice_x'), wake('alice', 'x')));
  await assertFails(getDocs(collection(db('eve'), 'groups/g1/wakes')));
});

test('せかいの朝クラブ：ログインした人はだれでも読めて、自分の名前で投稿でき、自分の投稿だけ消せる', async () => {
  const post = (uid, extra = {}) => ({ uid, name: 'A', text: 'おはよう', seconds: 0, createdAt: serverTimestamp(), ...extra });
  await assertSucceeds(setDoc(doc(db('alice'), 'worldRooms/h6/posts/p1'), post('alice')));
  await assertSucceeds(getDocs(collection(db('bob'), 'worldRooms/h6/posts')));
  await assertFails(getDocs(collection(env.unauthenticatedContext().firestore(), 'worldRooms/h6/posts')));
  await assertFails(setDoc(doc(db('alice'), 'worldRooms/h6/posts/p2'), post('bob')));
  await assertFails(setDoc(doc(db('alice'), 'worldRooms/h9/posts/p3'), post('alice')));
  await assertFails(setDoc(doc(db('alice'), 'worldRooms/h6/posts/p4'), post('alice', { text: 'あ'.repeat(301) })));
  await assertFails(setDoc(doc(db('alice'), 'worldRooms/h6/posts/p5'), post('alice', { text: '' })));
  await assertSucceeds(setDoc(doc(db('alice'), 'worldRooms/h6/posts/p6'), post('alice', { text: '', audio: Bytes.fromUint8Array(new Uint8Array(100)), seconds: 3 })));
  await assertFails(updateDoc(doc(db('alice'), 'worldRooms/h6/posts/p1'), { text: '書き換え' }));
  await assertFails(deleteDoc(doc(db('bob'), 'worldRooms/h6/posts/p1')));
  await assertSucceeds(deleteDoc(doc(db('alice'), 'worldRooms/h6/posts/p1')));
});

test('通報は自分の名前で送れて、だれも読めない', async () => {
  const rep = (by) => ({ hour: 6, postId: 'p1', postUid: 'alice', by, createdAt: serverTimestamp() });
  await assertSucceeds(addDoc(collection(db('bob'), 'worldReports'), rep('bob')));
  await assertFails(addDoc(collection(db('bob'), 'worldReports'), rep('alice')));
  await assertFails(getDocs(collection(db('bob'), 'worldReports')));
});

test('ブロックとルールへの同意は、自分のユーザー情報に保存できる', async () => {
  await assertSucceeds(setDoc(doc(db('bob'), 'users/bob'), { blocked: ['alice'], worldRulesAgreedAt: serverTimestamp() }, { merge: true }));
  await assertFails(setDoc(doc(db('bob'), 'users/alice'), { blocked: ['bob'] }, { merge: true }));
});

test('電話：メンバーにだけかけられ、かけた人と受けた人だけが状態を変えられる', async () => {
  await createGroup('alice');
  await join('bob');
  await createGroup('carol', 'g2', 'XYZ789');
  const call = (from, to) => ({ from, to, status: 'ringing', uuid: 'u', offer: { type: 'offer', sdp: 'x' }, createdAt: serverTimestamp() });
  await assertSucceeds(setDoc(doc(db('alice'), 'groups/g1/calls/c1'), call('alice', 'bob')));
  await assertFails(setDoc(doc(db('alice'), 'groups/g1/calls/c2'), call('bob', 'alice')));
  await assertFails(setDoc(doc(db('alice'), 'groups/g1/calls/c3'), call('alice', 'carol')));
  await assertFails(setDoc(doc(db('carol'), 'groups/g1/calls/c4'), call('carol', 'alice')));
  await assertFails(getDoc(doc(db('carol'), 'groups/g1/calls/c1')));
  await assertSucceeds(updateDoc(doc(db('bob'), 'groups/g1/calls/c1'), { status: 'answered', answer: { type: 'answer', sdp: 'y' } }));
  await assertFails(updateDoc(doc(db('bob'), 'groups/g1/calls/c1'), { to: 'alice' }));
  await assertSucceeds(addDoc(collection(db('bob'), 'groups/g1/calls/c1/calleeCandidates'), { candidate: 'c', from: 'bob' }));
  await assertFails(addDoc(collection(db('bob'), 'groups/g1/calls/c1/other'), { candidate: 'c', from: 'bob' }));
  await assertSucceeds(updateDoc(doc(db('alice'), 'groups/g1/calls/c1'), { status: 'ended' }));
});

test('グループの音には、録音か標準の音だけを選べる', async () => {
  await createGroup('alice');
  await assertSucceeds(updateDoc(doc(db('alice'), 'groups/g1'), { groupClipId: 'builtin:chime' }));
  await assertFails(updateDoc(doc(db('alice'), 'groups/g1'), { groupClipId: 'builtin:unknown' }));
  await assertFails(updateDoc(doc(db('alice'), 'groups/g1'), { groupClipId: 'nothing' }));
});

test('トランシーバー：メンバーだけが話せて聞ける', async () => {
  await createGroup('alice');
  await join('bob');
  const talk = (from, seconds = 2) => ({ from, seconds, audio: Bytes.fromUint8Array(new Uint8Array(100)), createdAt: serverTimestamp() });
  await assertSucceeds(setDoc(doc(db('alice'), 'groups/g1/talks/t1'), talk('alice')));
  await assertSucceeds(getDoc(doc(db('bob'), 'groups/g1/talks/t1')));
  await assertFails(getDoc(doc(db('eve'), 'groups/g1/talks/t1')));
  await assertFails(setDoc(doc(db('alice'), 'groups/g1/talks/t2'), talk('bob')));
  await assertFails(setDoc(doc(db('eve'), 'groups/g1/talks/t3'), talk('eve')));
  await assertFails(setDoc(doc(db('alice'), 'groups/g1/talks/t4'), talk('alice', 31)));
  await assertFails(updateDoc(doc(db('alice'), 'groups/g1/talks/t1'), { seconds: 3 }));
  // 片づけ：話した人だけが自分の録音を消せる
  await assertFails(deleteDoc(doc(db('bob'), 'groups/g1/talks/t1')));
  await assertSucceeds(deleteDoc(doc(db('alice'), 'groups/g1/talks/t1')));
});

test('個人あてのトランシーバー：送った人と受け取る人だけが聞ける', async () => {
  await createGroup('alice');
  await join('bob');
  await join('carol');
  const d = (from, to, seconds = 2) => ({ from, to, seconds, audio: Bytes.fromUint8Array(new Uint8Array(100)), createdAt: serverTimestamp() });
  await assertSucceeds(setDoc(doc(db('alice'), 'groups/g1/direct/d1'), d('alice', 'bob')));
  await assertSucceeds(getDoc(doc(db('bob'), 'groups/g1/direct/d1')));
  await assertSucceeds(getDoc(doc(db('alice'), 'groups/g1/direct/d1')));
  await assertFails(getDoc(doc(db('carol'), 'groups/g1/direct/d1')));
  await assertSucceeds(getDocs(query(collection(db('bob'), 'groups/g1/direct'), where('to', '==', 'bob'))));
  await assertSucceeds(getDocs(query(collection(db('alice'), 'groups/g1/direct'), where('from', '==', 'alice'))));
  await assertFails(getDocs(collection(db('carol'), 'groups/g1/direct')));
  await assertFails(setDoc(doc(db('alice'), 'groups/g1/direct/d2'), d('alice', 'eve')));
  await assertFails(setDoc(doc(db('alice'), 'groups/g1/direct/d3'), d('alice', 'alice')));
  await assertFails(setDoc(doc(db('alice'), 'groups/g1/direct/d4'), d('bob', 'carol')));
  await assertFails(setDoc(doc(db('alice'), 'groups/g1/direct/d5'), d('alice', 'bob', 31)));
  await assertFails(updateDoc(doc(db('alice'), 'groups/g1/direct/d1'), { seconds: 3 }));
  await assertFails(deleteDoc(doc(db('carol'), 'groups/g1/direct/d1')));
  await assertSucceeds(deleteDoc(doc(db('bob'), 'groups/g1/direct/d1')));
});

test('グループチャットの通報は自分の名前で送れて、だれも読めない', async () => {
  const rep = (by) => ({ groupId: 'g1', messageId: 'm1', messageFrom: 'alice', by, createdAt: serverTimestamp() });
  await assertSucceeds(addDoc(collection(db('bob'), 'chatReports'), rep('bob')));
  await assertFails(addDoc(collection(db('bob'), 'chatReports'), rep('alice')));
  await assertFails(getDocs(collection(db('bob'), 'chatReports')));
});

test('アカウント削除は自分だけができ、他人のは作れない', async () => {
  await assertSucceeds(setDoc(doc(db('alice'), 'accountDeletions/alice'), { createdAt: serverTimestamp() }));
  await assertFails(setDoc(doc(db('bob'), 'accountDeletions/alice'), { createdAt: serverTimestamp() }));
  await assertFails(getDoc(doc(db('alice'), 'accountDeletions/alice')));
  await assertFails(setDoc(doc(db('alice'), 'accountDeletions/alice'), { createdAt: serverTimestamp(), extra: 'x' }));
});

test('リアルタイムのトランシーバー：話す人と聞く人だけがつなげる', async () => {
  await createGroup('alice');
  await join('bob');
  await join('carol');
  const offer = (from, to) => ({ from, to, status: 'offer', offer: { type: 'offer', sdp: 'x' }, createdAt: serverTimestamp() });
  await assertSucceeds(setDoc(doc(db('alice'), 'groups/g1/live/l1'), offer('alice', 'bob')));
  await assertSucceeds(getDocs(query(collection(db('bob'), 'groups/g1/live'), where('to', '==', 'bob'))));
  await assertFails(getDoc(doc(db('carol'), 'groups/g1/live/l1')));
  await assertSucceeds(updateDoc(doc(db('bob'), 'groups/g1/live/l1'), { status: 'answered', answer: { type: 'answer', sdp: 'y' } }));
  await assertFails(updateDoc(doc(db('carol'), 'groups/g1/live/l1'), { status: 'ended' }));
  await assertSucceeds(updateDoc(doc(db('alice'), 'groups/g1/live/l1'), { status: 'ended' }));
  await assertFails(setDoc(doc(db('alice'), 'groups/g1/live/l2'), offer('bob', 'alice')));
  await assertFails(setDoc(doc(db('alice'), 'groups/g1/live/l3'), offer('alice', 'eve')));
  await assertSucceeds(addDoc(collection(db('alice'), 'groups/g1/live/l1/callerCandidates'), { from: 'alice', candidate: 'c' }));
  await assertFails(addDoc(collection(db('eve'), 'groups/g1/live/l1/callerCandidates'), { from: 'eve', candidate: 'c' }));
});

// アプリと同じ手順でグループを抜ける（rest は残る人の一覧）
function leave(uid, rest, gid = 'g1') {
  const d = db(uid);
  const b = writeBatch(d);
  b.set(doc(d, `groups/${gid}/messages/bye-${uid}`), { kind: 'system', text: '抜けました', from: uid, createdAt: serverTimestamp() });
  b.delete(doc(d, `groups/${gid}/members/${uid}`));
  b.update(doc(d, 'groups', gid), { memberIds: rest });
  return b.commit();
}

// アプリと同じ手順でグループを削除する
function deleteGroup(uid, gid = 'g1', code = 'ABC234') {
  const d = db(uid);
  const b = writeBatch(d);
  b.delete(doc(d, 'inviteCodes', code));
  b.delete(doc(d, 'groups', gid));
  return b.commit();
}

test('グループを抜けられる。ほかの人を外したり、順番を変えたりはできない', async () => {
  await createGroup('alice');
  await join('bob');
  await join('carol');
  await assertFails(updateDoc(doc(db('bob'), 'groups', 'g1'), { memberIds: arrayRemove('alice') }));
  await assertFails(leave('bob', ['carol', 'alice']));
  await assertFails(deleteDoc(doc(db('bob'), 'groups/g1/members/bob'))); // 抜けずに自分の情報だけは消せない
  await assertFails(deleteDoc(doc(db('bob'), 'groups/g1/members/alice')));
  await assertSucceeds(leave('bob', ['alice', 'carol']));
  await assertFails(getDoc(doc(db('bob'), 'groups', 'g1')));
  await assertSucceeds(getDoc(doc(db('alice'), 'groups', 'g1')));
  await join('bob'); // 招待コードがあれば、また入れる
});

test('グループを削除できるのは作った人だけ。抜けたら次に入った人', async () => {
  await createGroup('alice');
  await join('bob');
  await assertFails(deleteGroup('bob'));
  await assertFails(deleteGroup('eve'));
  await assertFails(deleteDoc(doc(db('alice'), 'inviteCodes', 'ABC234'))); // 招待コードだけは消せない
  await assertSucceeds(leave('alice', ['bob']));
  await assertFails(deleteGroup('alice'));
  await assertFails(leave('bob', [])); // 最後の1人は、抜けるかわりに削除する
  await assertSucceeds(deleteGroup('bob'));
  await assertFails(getDoc(doc(db('bob'), 'groups', 'g1')));
});

test('参加するとき、一覧の先頭に入って「作った人」になりすますことはできない', async () => {
  await createGroup('alice');
  await assertFails(updateDoc(doc(db('eve'), 'groups', 'g1'), { memberIds: ['eve', 'alice'] }));
});

test('アイコンは自分の分だけ変えられて、同じグループの人だけが見られる', async () => {
  await createGroup('alice');
  await join('bob');
  const icon = (uid, owner = uid) => doc(db(uid), `groups/g1/icons/${owner}`);
  await assertSucceeds(setDoc(icon('alice'), { symbol: 'sun', color: 2 }));
  await assertSucceeds(setDoc(icon('alice'), { photo: Bytes.fromUint8Array(new Uint8Array(60000)) }));
  await assertSucceeds(getDoc(icon('bob', 'alice')));
  await assertSucceeds(getDocs(collection(db('bob'), 'groups/g1/icons')));
  await assertFails(getDoc(icon('eve', 'alice')));
  await assertFails(setDoc(icon('eve'), { symbol: 'sun', color: 2 }));
  await assertFails(setDoc(icon('bob', 'alice'), { symbol: 'sun', color: 2 }));
  await assertFails(deleteDoc(icon('bob', 'alice')));
  // 大きすぎる写真や、決まった形でないものは置けない
  await assertFails(setDoc(icon('alice'), { photo: Bytes.fromUint8Array(new Uint8Array(60001)) }));
  await assertFails(setDoc(icon('alice'), { photo: 'https://example.com/a.jpg' }));
  await assertFails(setDoc(icon('alice'), { symbol: 'sun', color: 8 }));
  await assertFails(setDoc(icon('alice'), { symbol: 'sun', color: 2, memo: 'x' }));
  await assertFails(setDoc(icon('alice'), {}));
  await assertSucceeds(deleteDoc(icon('alice')));
});

test('ブロックした人からは、声・個人あてのトランシーバー・電話が届かない。解除すれば届く', async () => {
  await createGroup('alice');
  await join('bob');
  await join('carol');
  const at = () => ({ createdAt: serverTimestamp() });
  const audio = Bytes.fromUint8Array(new Uint8Array(100));
  await assertSucceeds(setDoc(doc(db('bob'), 'groups/g1/clips/c1'), clip('bob')));
  const sends = (from, to) => [
    ['voices', { from, to, clipId: 'c1', ...at() }],
    ['direct', { from, to, seconds: 2, audio, ...at() }],
    ['calls', { from, to, status: 'ringing', uuid: 'u', offer: { type: 'offer', sdp: 'x' }, ...at() }],
    ['live', { from, to, status: 'offer', offer: { type: 'offer', sdp: 'x' }, ...at() }],
  ];
  const sendAll = async (check, from, to) => {
    for (const [name, data] of sends(from, to)) await check(addDoc(collection(db(from), `groups/g1/${name}`), data));
  };
  await sendAll(assertSucceeds, 'bob', 'alice');
  await assertSucceeds(updateDoc(doc(db('alice'), 'users/alice'), { blocked: arrayUnion('bob') }));
  await sendAll(assertFails, 'bob', 'alice');
  await sendAll(assertSucceeds, 'bob', 'carol'); // ブロックしていない人には届く
  await sendAll(assertSucceeds, 'carol', 'alice');
  await assertFails(updateDoc(doc(db('bob'), 'users/alice'), { blocked: [] })); // 自分で解除はできない
  await assertSucceeds(updateDoc(doc(db('alice'), 'users/alice'), { blocked: arrayRemove('bob') }));
  await sendAll(assertSucceeds, 'bob', 'alice');
});

test('グループの中の通報は、同じグループの人が自分の名前で送れて、だれも読めない', async () => {
  await createGroup('alice');
  await join('bob');
  const rep = (by, extra = {}) => ({ groupId: 'g1', targetUid: 'alice', reason: 'harassment', by, createdAt: serverTimestamp(), ...extra });
  const send = (uid, data) => addDoc(collection(db(uid), 'reports'), data);
  await assertSucceeds(send('bob', rep('bob')));
  await assertSucceeds(send('bob', rep('bob', { messageId: 'm1' })));
  await assertFails(send('bob', rep('carol')));
  await assertFails(send('eve', rep('eve')));
  await assertFails(send('alice', rep('alice'))); // 自分は通報できない
  await assertFails(send('bob', rep('bob', { reason: '自由な文' })));
  await assertFails(send('bob', rep('bob', { memo: 'x' })));
  await assertFails(getDocs(collection(db('bob'), 'reports')));
});

test('アカウントの削除は、自分の分だけ申し込める', async () => {
  const req = { createdAt: serverTimestamp() };
  await assertFails(setDoc(doc(db('bob'), 'deletionRequests/alice'), req));
  await assertFails(setDoc(doc(env.unauthenticatedContext().firestore(), 'deletionRequests/alice'), req));
  await assertFails(setDoc(doc(db('alice'), 'deletionRequests/alice'), { ...req, uid: 'bob' }));
  await assertSucceeds(setDoc(doc(db('alice'), 'deletionRequests/alice'), req));
  await assertFails(getDoc(doc(db('bob'), 'deletionRequests/alice')));
});
