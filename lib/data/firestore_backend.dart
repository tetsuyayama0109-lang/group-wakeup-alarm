import 'dart:async';
import 'dart:math';
import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart' show defaultTargetPlatform, kIsWeb;

import '../state/models.dart';
import 'group_backend.dart';

/// Firestoreのデータの形:
///   users/{uid}                      { name, groupId }
///   inviteCodes/{code}               { groupId }
///   reports/{id}                     { groupId, targetUid, messageId?, reason, by, createdAt }  通報
///   deletionRequests/{uid}           { createdAt }  アカウント削除の申し込み
///   groups/{groupId}                 { name, inviteCode, memberIds[], createdAt }
///   groups/{groupId}/members/{uid}   { name, plannedMinute, wokeAt, voicesReceived }
///   groups/{groupId}/messages/{id}   { kind, text, from, createdAt }
///   groups/{groupId}/clips/{id}      { title, seconds, ownerId, audio(WAV), createdAt }
///   groups/{groupId}/voices/{id}     { to, from, clipId, createdAt }
///   groups/{groupId}/wakes/{uid_day} { uid, day, minute, planned, createdAt }  1日1件の起きた記録
///   groups/{groupId}.groupClipId     グループの目覚まし音
class FirestoreBackend implements GroupBackend {
  FirestoreBackend._(this._db, this.uid, this.groupId, this.groupName, this.inviteCode);

  final FirebaseFirestore _db;
  @override
  final String uid;
  @override
  final String groupId;
  @override
  final String groupName;
  @override
  final String inviteCode;

  DocumentReference<Map<String, dynamic>> get _group => _db.collection('groups').doc(groupId);

  /// 匿名でログインし、すでにグループに入っていればそのバックエンドを返す。
  static Future<({String uid, FirestoreBackend? backend, bool hasData})> restore() async {
    final auth = FirebaseAuth.instance;
    final user = auth.currentUser ?? (await auth.signInAnonymously()).user!;
    final db = FirebaseFirestore.instance;
    final data = (await db.collection('users').doc(user.uid).get()).data() ?? const <String, dynamic>{};
    // 最後に開いていたグループから。ほかの人が削除していたら、残っているグループを探す
    for (final id in _groupIdsOf(data)) {
      try {
        final group = await db.collection('groups').doc(id).get();
        if (!group.exists) continue;
        return (
          uid: user.uid,
          hasData: true,
          backend: FirestoreBackend._(db, user.uid, id, group['name'] as String, group['inviteCode'] as String),
        );
      } on FirebaseException catch (e) {
        if (e.code != 'permission-denied' && e.code != 'not-found') rethrow;
      }
    }
    return (uid: user.uid, backend: null, hasData: data.isNotEmpty || !user.isAnonymous);
  }

  /// 入っているグループのID。最後に開いていたものが先頭。
  static Set<String> _groupIdsOf(Map<String, dynamic> user) => {
    ?user['groupId'] as String?,
    ...((user['groupIds'] as List?) ?? const []).whereType<String>(),
  };

  /// 入っているグループの一覧（名前つき）。以前の1グループだけの記録にも対応する。
  static Future<List<({String id, String name})>> myGroups(String uid) async {
    final db = FirebaseFirestore.instance;
    final user = (await db.collection('users').doc(uid).get()).data() ?? const {};
    final ids = <String>{...((user['groupIds'] as List?)?.cast<String>() ?? const []), ?user['groupId'] as String?};
    final list = <({String id, String name})>[];
    for (final id in ids) {
      try {
        final g = await db.collection('groups').doc(id).get();
        if (g.exists) list.add((id: id, name: g['name'] as String));
      } catch (_) {
        // 抜けたグループなどは飛ばす
      }
    }
    return list;
  }

  /// 入っているグループに切り替える（次に開いたときも、このグループから始まる）。
  static Future<FirestoreBackend> open(String uid, String groupId) async {
    final db = FirebaseFirestore.instance;
    final g = await db.collection('groups').doc(groupId).get();
    await db.collection('users').doc(uid).set({
      'groupId': groupId,
      'groupIds': FieldValue.arrayUnion([groupId]),
    }, SetOptions(merge: true));
    return FirestoreBackend._(db, uid, groupId, g['name'] as String, g['inviteCode'] as String);
  }

  /// 新しいグループを作って入る。
  static Future<FirestoreBackend> createGroup({
    required String uid,
    required String groupName,
    required String myName,
    required int plannedMinute,
  }) async {
    final db = FirebaseFirestore.instance;
    final group = db.collection('groups').doc();
    final code = await _freeInviteCode(db);
    final batch = db.batch()
      ..set(group, {
        'name': groupName,
        'inviteCode': code,
        'memberIds': [uid],
        'createdAt': FieldValue.serverTimestamp(),
      })
      ..set(db.collection('inviteCodes').doc(code), {'groupId': group.id})
      ..set(group.collection('members').doc(uid), _memberData(myName, plannedMinute))
      ..set(db.collection('users').doc(uid), {
        'name': myName,
        'groupId': group.id,
        'groupIds': FieldValue.arrayUnion([group.id]),
      }, SetOptions(merge: true));
    await batch.commit();
    _shareIcon(db, uid, group.id).ignore();
    return FirestoreBackend._(db, uid, group.id, groupName, code);
  }

  /// 招待コードでグループに入る。コードが無ければ null。
  static Future<FirestoreBackend?> joinGroup({
    required String uid,
    required String code,
    required String myName,
    required int plannedMinute,
  }) async {
    final db = FirebaseFirestore.instance;
    final normalized = code.trim().toUpperCase();
    final invite = await db.collection('inviteCodes').doc(normalized).get();
    final groupId = invite.data()?['groupId'] as String?;
    if (groupId == null) return null;
    final group = db.collection('groups').doc(groupId);
    // 先にメンバー一覧へ自分を足す。ルールで「自分だけを足す」更新だけ許している。
    await group.update({
      'memberIds': FieldValue.arrayUnion([uid]),
    });
    final batch = db.batch()
      ..set(group.collection('members').doc(uid), _memberData(myName, plannedMinute))
      ..set(db.collection('users').doc(uid), {
        'name': myName,
        'groupId': groupId,
        'groupIds': FieldValue.arrayUnion([groupId]),
      }, SetOptions(merge: true));
    await batch.commit();
    _shareIcon(db, uid, groupId).ignore();
    final snap = await group.get();
    return FirestoreBackend._(db, uid, groupId, snap['name'] as String, normalized);
  }

  static DocumentReference<Map<String, dynamic>> _iconRef(FirebaseFirestore db, String groupId, String uid) =>
      db.collection('groups').doc(groupId).collection('icons').doc(uid);

  /// 前に決めたアイコンを、新しく入ったグループでも使う。
  static Future<void> _shareIcon(FirebaseFirestore db, String uid, String groupId) async {
    final icon = (await db.collection('users').doc(uid).get()).data()?['icon'];
    if (icon is Map<String, dynamic>) await _iconRef(db, groupId, uid).set(icon);
  }

  static MemberIcon? _iconFrom(Map<String, dynamic> d) {
    final photo = d['photo'];
    final symbol = d['symbol'];
    final color = d['color'];
    if (photo is Blob) return MemberIcon(photo: photo.bytes);
    return symbol is String ? MemberIcon(symbol: symbol, color: color is int ? color : 0) : null;
  }

  // 写真は groups/{id}/members とは別に置く（起きた時刻が変わるたびに、写真まで読み直さないように）
  @override
  Stream<Map<String, MemberIcon>> icons() => _group.collection('icons').snapshots().map((s) {
    final icons = <String, MemberIcon>{};
    for (final d in s.docs) {
      final icon = _iconFrom(d.data());
      if (icon != null) icons[d.id] = icon;
    }
    return icons;
  });

  @override
  Future<void> setIcon(MemberIcon? icon) async {
    final photo = icon?.photo;
    final data = icon == null
        ? null
        : photo != null
        ? <String, dynamic>{'photo': Blob(photo)}
        : <String, dynamic>{'symbol': icon.symbol, 'color': icon.color};
    final userRef = _db.collection('users').doc(uid);
    final here = _iconRef(_db, groupId, uid);
    final batch = _db.batch()..set(userRef, {'icon': data ?? FieldValue.delete()}, SetOptions(merge: true));
    data == null ? batch.delete(here) : batch.set(here, data);
    await batch.commit();
    // ほかのグループにも。もう無いグループがまざっていても、残りは続ける
    final others = _groupIdsOf((await userRef.get()).data() ?? const {})..remove(groupId);
    await Future.wait([
      for (final id in others)
        () async {
          final ref = _iconRef(_db, id, uid);
          try {
            await (data == null ? ref.delete() : ref.set(data));
          } on FirebaseException catch (e) {
            if (e.code != 'permission-denied' && e.code != 'not-found') rethrow;
          }
        }(),
    ]);
  }

  static Map<String, dynamic> _memberData(String name, int plannedMinute) => {
    'name': name,
    'plannedMinute': plannedMinute,
    'wokeAt': null,
    'voicesReceived': 0,
  };

  static Future<String> _freeInviteCode(FirebaseFirestore db) async {
    const chars = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789'; // 見間違えやすい O/0/I/1 は使わない
    final rand = Random.secure();
    for (var i = 0; i < 10; i++) {
      final code = List.generate(6, (_) => chars[rand.nextInt(chars.length)]).join();
      final doc = await db.collection('inviteCodes').doc(code).get();
      if (!doc.exists) return code;
    }
    throw StateError('招待コードを作れませんでした');
  }

  @override
  Stream<List<RemoteMember>> members() => _group
      .collection('members')
      .snapshots()
      .map(
        (snap) => [
          for (final d in snap.docs)
            RemoteMember(
              id: d.id,
              name: d['name'] as String,
              plannedMinute: d['plannedMinute'] as int,
              wokeAt: (d.data()['wokeAt'] as Timestamp?)?.toDate(),
              voicesReceived: (d.data()['voicesReceived'] as int?) ?? 0,
              groupWakeSeen: (d.data()['groupWakeSeen'] as int?) ?? 0,
            ),
        ],
      );

  @override
  Stream<List<ChatMessage>> messages() => _group
      .collection('messages')
      .orderBy('createdAt')
      .limitToLast(200)
      .snapshots()
      .map(
        (snap) => [
          for (final d in snap.docs)
            () {
              final at = (d.data()['createdAt'] as Timestamp?)?.toDate() ?? DateTime.now();
              return ChatMessage(
                id: d.id,
                kind: ChatKind.values.byName(d['kind'] as String),
                text: d['text'] as String,
                from: d.data()['from'] as String?,
                audio: (d.data()['audio'] as Blob?)?.bytes,
                minute: at.hour * 60 + at.minute,
              );
            }(),
        ],
      );

  @override
  Future<void> markAwake(DateTime at) =>
      _group.collection('members').doc(uid).update({'wokeAt': Timestamp.fromDate(at)});

  @override
  Future<void> logWake(DateTime at, int plannedMinute) async {
    final day = dayKey(at);
    final ref = _group.collection('wakes').doc('${uid}_$day');
    // 1日1件だけ記録する。同じ日に2回目の「起きた！」を押しても、最初の記録を残す
    if ((await ref.get()).exists) return;
    await ref.set({
      'uid': uid,
      'day': day,
      'minute': at.hour * 60 + at.minute,
      'planned': plannedMinute,
      'createdAt': FieldValue.serverTimestamp(),
    });
  }

  @override
  Stream<List<WakeLog>> wakeLogs() {
    final from = dayKey(DateTime.now().subtract(const Duration(days: 62)));
    return _group
        .collection('wakes')
        .where('day', isGreaterThanOrEqualTo: from)
        .snapshots()
        .map(
          (s) => [
            for (final d in s.docs)
              WakeLog(
                uid: d.data()['uid'] as String? ?? '',
                day: d.data()['day'] as String? ?? '',
                minute: (d.data()['minute'] as num?)?.toInt() ?? 0,
                planned: (d.data()['planned'] as num?)?.toInt() ?? 0,
              ),
          ],
        );
  }

  CollectionReference<Map<String, dynamic>> _room(int hour) =>
      _db.collection('worldRooms').doc('h$hour').collection('posts');

  @override
  Stream<List<WorldPost>> worldPosts(int hour) => _room(hour)
      .orderBy('createdAt')
      .limitToLast(100)
      .snapshots()
      .map(
        (s) => [
          for (final d in s.docs)
            WorldPost(
              id: d.id,
              uid: d.data()['uid'] as String? ?? '',
              name: d.data()['name'] as String? ?? '',
              hour: hour,
              at: (d.data()['createdAt'] as Timestamp?)?.toDate() ?? DateTime.now(),
              text: d.data()['text'] as String? ?? '',
              audio: (d.data()['audio'] as Blob?)?.bytes,
              seconds: (d.data()['seconds'] as num?)?.toInt() ?? 0,
            ),
        ],
      );

  @override
  Future<void> postWorld(int hour, String name, {String text = '', Uint8List? audio, int seconds = 0}) => _room(hour)
      .add({
        'uid': uid,
        'name': name,
        'text': text,
        if (audio != null) 'audio': Blob(audio),
        'seconds': seconds,
        'createdAt': FieldValue.serverTimestamp(),
      });

  @override
  Future<void> deleteWorldPost(int hour, String postId) => _room(hour).doc(postId).delete();

  @override
  Future<void> reportWorldPost(int hour, String postId, String postUid) => _db.collection('worldReports').add({
    'hour': hour,
    'postId': postId,
    'postUid': postUid,
    'by': uid,
    'createdAt': FieldValue.serverTimestamp(),
  });

  @override
  Future<void> reportMember(String targetUid, ReportReason reason, {String? messageId}) =>
      _db.collection('reports').add({
        'groupId': groupId,
        'targetUid': targetUid,
        'messageId': ?messageId,
        'reason': reason.name,
        'by': uid,
        'createdAt': FieldValue.serverTimestamp(),
      });

  @override
  Stream<Map<String, String>> blockedUsers() =>
      _db.collection('users').doc(uid).snapshots().map((d) => _blockedFrom(d.data()));

  static Map<String, String> _blockedFrom(Map<String, dynamic>? user) {
    final names = user?['blockedNames'];
    return {
      for (final id in ((user?['blocked'] as List?) ?? const []).whereType<String>())
        id: (names is Map ? names[id] as String? : null) ?? '',
    };
  }

  @override
  Future<void> blockUser(String other, String name) => _db.collection('users').doc(uid).set({
    'blocked': FieldValue.arrayUnion([other]),
    'blockedNames': {other: name},
  }, SetOptions(merge: true));

  @override
  Future<void> unblockUser(String other) => unblockFor(uid, other);

  /// グループの一覧で使う：ブロックした人を読む・解除する。
  static Future<Map<String, String>> blockedFor(String uid) async =>
      _blockedFrom((await FirebaseFirestore.instance.collection('users').doc(uid).get()).data());

  static Future<void> unblockFor(String uid, String other) =>
      FirebaseFirestore.instance.collection('users').doc(uid).set({
        'blocked': FieldValue.arrayRemove([other]),
        'blockedNames': {other: FieldValue.delete()},
      }, SetOptions(merge: true));

  /// アカウントの削除を申し込んで、この端末からログアウトする。データはサーバーの deleteAccount がすべて消す。
  /// 通信が切れているときに申し込みがあとから届かないよう、すぐ失敗するまとめ書きを使う。
  static Future<void> deleteAccount(String uid) async {
    final db = FirebaseFirestore.instance;
    await db.runTransaction((tx) async {
      tx.set(db.collection('deletionRequests').doc(uid), {'createdAt': FieldValue.serverTimestamp()});
    });
    await FirebaseAuth.instance.signOut();
  }

  @override
  Stream<bool> worldRulesAgreed() =>
      _db.collection('users').doc(uid).snapshots().map((d) => d.data()?['worldRulesAgreedAt'] != null);

  @override
  Future<void> agreeWorldRules() => _db.collection('users').doc(uid).set({
    'worldRulesAgreedAt': FieldValue.serverTimestamp(),
  }, SetOptions(merge: true));

  @override
  Stream<MySettings> mySettings() => _db.collection('users').doc(uid).snapshots().map((d) => settingsFrom(d.data()));

  static MySettings settingsFrom(Map<String, dynamic>? data) {
    Set<String> ids(Object? v) => {...((v as List?) ?? const []).whereType<String>()};
    final alarm = data?['alarmGroupId'];
    return MySettings(
      mutedVoices: ids(data?['muteVoices']),
      mutedTalks: ids(data?['muteTalks']),
      alarmGroupId: alarm is String && alarm.isNotEmpty ? alarm : null,
    );
  }

  @override
  Future<void> setPlayVoices(bool on) => _db.collection('users').doc(uid).set({
    'muteVoices': on ? FieldValue.arrayRemove([groupId]) : FieldValue.arrayUnion([groupId]),
  }, SetOptions(merge: true));

  @override
  Future<void> setPlayTalks(bool on) => _db.collection('users').doc(uid).set({
    'muteTalks': on ? FieldValue.arrayRemove([groupId]) : FieldValue.arrayUnion([groupId]),
  }, SetOptions(merge: true));

  @override
  Future<void> setAlarmGroup(String? id) => setAlarmGroupFor(uid, id);

  /// アラームをオンにするグループを決める（null ならどれもオフ。オフは空の文字で残す）。
  static Future<void> setAlarmGroupFor(String uid, String? id) => FirebaseFirestore.instance
      .collection('users')
      .doc(uid)
      .set({'alarmGroupId': id ?? ''}, SetOptions(merge: true));

  @override
  Stream<String?> groupOwner() => _group.snapshots().transform(
    StreamTransformer<DocumentSnapshot<Map<String, dynamic>>, String?>.fromHandlers(
      handleData: (d, sink) {
        final ids = (d.data()?['memberIds'] as List?)?.whereType<String>().toList();
        if (ids != null && ids.contains(uid)) {
          sink.add(ids.first);
        } else if (!d.metadata.isFromCache) {
          sink.add(null);
        }
      },
      handleError: (e, _, sink) {
        // 削除されたグループは「読めない」と返ってくる。別のアカウントに入り直したときの失敗は数えない
        final gone = e is FirebaseException && e.code == 'permission-denied';
        if (gone && FirebaseAuth.instance.currentUser?.uid == uid) sink.add(null);
      },
    ),
  );

  @override
  Future<void> leaveGroup(String myName) => _exit(myName: myName, deleteAll: false);

  @override
  Future<void> deleteGroup() => _exit(deleteAll: true);

  /// グループから出る。途中で失敗したら何も変わらないよう、まとめて書き込む（通信が切れていれば失敗する）。
  /// 残ったチャットや録音などは、サーバーの cleanupGroup / cleanupMember が片づける。
  Future<void> _exit({String myName = 'メンバー', required bool deleteAll}) => _db.runTransaction((tx) async {
    final userRef = _db.collection('users').doc(uid);
    final group = await tx.get(_group);
    final user = (await tx.get(userRef)).data() ?? const <String, dynamic>{};
    final rest = [
      for (final id in ((group.data()?['memberIds'] as List?) ?? const []).whereType<String>())
        if (id != uid) id,
    ];
    if (deleteAll || rest.isEmpty) {
      tx.delete(_db.collection('inviteCodes').doc(inviteCode));
      tx.delete(_group);
    } else {
      tx.set(_group.collection('messages').doc(), {
        'kind': ChatKind.system.name,
        'text': '$myNameさんがグループを抜けました',
        'from': uid,
        'createdAt': FieldValue.serverTimestamp(),
      });
      tx.delete(_group.collection('members').doc(uid));
      tx.update(_group, {'memberIds': rest});
    }
    final others = _groupIdsOf(user)..remove(groupId);
    tx.set(userRef, {
      'groupIds': FieldValue.arrayRemove([groupId]),
      // 抜けたグループに残るチャットや録音も、アカウントを削除したときに消せるように覚えておく
      if (!deleteAll && rest.isNotEmpty) 'leftGroupIds': FieldValue.arrayUnion([groupId]),
      'muteVoices': FieldValue.arrayRemove([groupId]),
      'muteTalks': FieldValue.arrayRemove([groupId]),
      if (user['groupId'] == groupId) 'groupId': others.isEmpty ? FieldValue.delete() : others.last,
      // ほかのグループがあれば「オフ」。なければ決めていない状態に戻す（次に入るグループでオンになる）
      if (user['alarmGroupId'] == groupId) 'alarmGroupId': others.isEmpty ? FieldValue.delete() : '',
    }, SetOptions(merge: true));
  });

  /// アラームをまだ一度も決めていなければ、このグループをオンにする（はじめてのグループ・前からの人）。
  static Future<void> ensureAlarmGroup(String uid, String groupId) async {
    final ref = FirebaseFirestore.instance.collection('users').doc(uid);
    final d = await ref.get();
    if (d.data()?.containsKey('alarmGroupId') ?? false) return;
    await ref.set({'alarmGroupId': groupId}, SetOptions(merge: true));
  }

  /// グループ一覧に出す、入っているグループのようすと、自分の設定。
  static Future<({List<GroupSummary> groups, MySettings settings})> groupSummaries(String uid) async {
    final db = FirebaseFirestore.instance;
    final user = (await db.collection('users').doc(uid).get()).data() ?? const <String, dynamic>{};
    // 入った順（groupIds の順）。並びが開くたびに変わらないように
    final ids = <String>{...((user['groupIds'] as List?)?.cast<String>() ?? const []), ?user['groupId'] as String?};
    final now = DateTime.now();
    Future<GroupSummary?> one(String id) async {
      try {
        final g = await db.collection('groups').doc(id).get();
        if (!g.exists) return null;
        final members = await g.reference.collection('members').get();
        var woke = 0;
        int? mine;
        for (final m in members.docs) {
          final at = (m.data()['wokeAt'] as Timestamp?)?.toDate();
          if (wokeThisMorning(at, now, m.data()['plannedMinute'] as int? ?? 420)) woke++;
          if (m.id == uid) mine = m.data()['plannedMinute'] as int?;
        }
        return GroupSummary(
          id: id,
          name: g['name'] as String? ?? 'グループ',
          memberCount: ((g.data()?['memberIds'] as List?) ?? const []).length,
          wokeToday: woke,
          myMinute: mine,
        );
      } on FirebaseException catch (e) {
        // 抜けたグループなどは飛ばす。通信のせいで読めないときは、一覧から消さずに失敗として伝える
        if (e.code == 'permission-denied' || e.code == 'not-found') return null;
        rethrow;
      } catch (_) {
        return null; // 形の合わない古い記録も飛ばす
      }
    }

    final groups = [for (final s in await Future.wait(ids.map(one))) ?s];
    return (groups: groups, settings: settingsFrom(user));
  }

  @override
  Future<void> addMessage(ChatKind kind, String text, {Uint8List? audio}) => _group.collection('messages').add({
    'kind': kind.name,
    'text': text,
    'from': uid,
    'audio': ?(audio == null ? null : Blob(audio)),
    'createdAt': FieldValue.serverTimestamp(),
  });

  @override
  Future<void> addVoiceTo(String memberId) =>
      _group.collection('members').doc(memberId).update({'voicesReceived': FieldValue.increment(1)});

  @override
  Future<void> sendFeedback(String text) => sendFeedbackFor(uid, text, groupId: groupId);

  /// 「ご意見・こまったこと」を feedback に残す。作った人だけが Firebase の画面で読む。
  static Future<void> sendFeedbackFor(String uid, String text, {String? groupId}) =>
      FirebaseFirestore.instance.collection('feedback').add({
        'from': uid,
        'text': text,
        'groupId': ?groupId,
        'platform': kIsWeb ? 'web' : defaultTargetPlatform.name,
        'createdAt': FieldValue.serverTimestamp(),
      });

  @override
  Stream<List<VoiceClip>> clips() => _group
      .collection('clips')
      .orderBy('createdAt')
      .snapshots()
      .map(
        (snap) => [
          for (final d in snap.docs)
            VoiceClip(
              id: d.id,
              title: d['title'] as String,
              seconds: d['seconds'] as int,
              by: '',
              audio: (d.data()['audio'] as Blob?)?.bytes,
              ownerId: d['ownerId'] as String,
              remote: true,
            ),
        ],
      );

  @override
  Stream<String?> groupClipId() => _group.snapshots().map((d) => d.data()?['groupClipId'] as String?);

  @override
  Stream<List<RemoteVoice>> voicesToMe() => _voices('to');

  @override
  Stream<List<RemoteVoice>> voicesFromMe() => _voices('from');

  /// 自分あて（to）か、自分が送った（from）今日の声。新しい順。
  Stream<List<RemoteVoice>> _voices(String field) =>
      _group.collection('voices').where(field, isEqualTo: uid).snapshots().map((snap) {
        final now = DateTime.now();
        final today = DateTime(now.year, now.month, now.day);
        final list = [
          for (final d in snap.docs)
            RemoteVoice(
              id: d.id,
              from: d['from'] as String,
              to: d['to'] as String,
              clipId: d['clipId'] as String,
              at: (d.data()['createdAt'] as Timestamp?)?.toDate() ?? now,
              heardAt: (d.data()['heardAt'] as Timestamp?)?.toDate(),
            ),
        ]..removeWhere((v) => v.at.isBefore(today));
        return list..sort((a, b) => b.at.compareTo(a.at));
      });

  @override
  Future<void> markVoiceHeard(String voiceId) =>
      _group.collection('voices').doc(voiceId).update({'heardAt': FieldValue.serverTimestamp()});

  @override
  Future<String> addClip(String title, int seconds, Uint8List audio) async {
    final doc = await _group.collection('clips').add({
      'title': title,
      'seconds': seconds,
      'ownerId': uid,
      'audio': Blob(audio),
      'createdAt': FieldValue.serverTimestamp(),
    });
    return doc.id;
  }

  @override
  Future<void> sendVoice(String memberId, String clipId) async {
    await _group.collection('voices').add({
      'to': memberId,
      'from': uid,
      'clipId': clipId,
      'createdAt': FieldValue.serverTimestamp(),
    });
    await addVoiceTo(memberId);
  }

  @override
  Future<void> cleanupOld(Duration keep) async {
    final cutoff = DateTime.now().subtract(keep);
    final group = await _group.get();
    final groupClip = group.data()?['groupClipId'] as String?;
    // 「宛先が自分」と「日時が古い」を同時に条件にすると、Firestoreに専用の索引が要る。
    // 索引なしで動くよう、宛先だけで取り出して、古さはここで見る。
    Future<void> purge(
      Query<Map<String, dynamic>> q, {
      bool Function(QueryDocumentSnapshot<Map<String, dynamic>>)? keepIf,
    }) async {
      final snap = await q.get();
      for (final d in snap.docs) {
        final at = (d.data()['createdAt'] as Timestamp?)?.toDate();
        if (at == null || !at.isBefore(cutoff)) continue;
        if (keepIf != null && keepIf(d)) continue;
        try {
          await d.reference.delete();
        } catch (_) {}
      }
    }

    // 声を送った記録（自分あて・自分から）
    await purge(_group.collection('voices').where('to', isEqualTo: uid));
    await purge(_group.collection('voices').where('from', isEqualTo: uid));
    // 個人あてのトランシーバー（自分あて・自分から）
    await purge(_group.collection('direct').where('to', isEqualTo: uid));
    await purge(_group.collection('direct').where('from', isEqualTo: uid));
    // グループのトランシーバー（自分が話した分）
    await purge(_group.collection('talks').where('from', isEqualTo: uid));
    // 「〇〇さんへの録音」：声を送るために作った録音。ライブラリで自分で作った録音と、グループの目覚まし音は残す
    await purge(
      _group.collection('clips').where('ownerId', isEqualTo: uid),
      keepIf: (d) => d.id == groupClip || !(d.data()['title'] as String? ?? '').endsWith('さんへの録音'),
    );
  }

  @override
  Future<void> setGroupClip(String clipId) => _group.update({'groupClipId': clipId});

  @override
  Stream<List<Talk>> talks() => _group
      .collection('talks')
      .where('createdAt', isGreaterThan: Timestamp.fromDate(DateTime.now().subtract(const Duration(hours: 1))))
      .orderBy('createdAt')
      .limitToLast(20)
      .snapshots()
      .map((snap) => [for (final d in snap.docs) ?_talkFrom(d.id, d.data())]);

  static Talk? _talkFrom(String id, Map<String, dynamic>? d) {
    final at = d?['createdAt'];
    if (d == null || at is! Timestamp) return null;
    return Talk(
      id: id,
      from: d['from'] as String,
      seconds: (d['seconds'] as int?) ?? 0,
      at: at.toDate(),
      audio: (d['audio'] as Blob?)?.bytes,
      to: d['to'] as String?,
    );
  }

  @override
  Future<void> sendTalk(Uint8List audio, int seconds) => _group.collection('talks').add({
    'from': uid,
    'seconds': seconds,
    'audio': Blob(audio),
    'createdAt': FieldValue.serverTimestamp(),
  });

  @override
  Stream<List<Talk>> directTalks() {
    // 「自分あて」と「自分から」の2つを読み、合わせて返す（並べ替え用の索引がいらない形）
    final c = _group.collection('direct');
    List<Talk>? toMe;
    List<Talk>? fromMe;
    late final StreamController<List<Talk>> out;
    final subs = <StreamSubscription<QuerySnapshot<Map<String, dynamic>>>>[];
    void emit() {
      // 両方が一度届くまでは出さない（開いた直後に古い声を「新しく届いた」と間違えないため）
      final a = toMe, b = fromMe;
      if (a == null || b == null) return;
      final since = DateTime.now().subtract(const Duration(hours: 1));
      final all = [...a, ...b].where((t) => t.at.isAfter(since)).toList()..sort((a, b) => a.at.compareTo(b.at));
      out.add(all);
    }

    out = StreamController<List<Talk>>(
      onListen: () {
        subs.add(
          c.where('to', isEqualTo: uid).snapshots().listen((s) {
            final list = [for (final d in s.docs) ?_talkFrom(d.id, d.data())];
            toMe = list;
            emit();
            // 1時間より前に届いた声は、受け取った人が消しておく
            final old = DateTime.now().subtract(const Duration(hours: 1));
            for (final t in list) {
              if (t.at.isBefore(old)) c.doc(t.id).delete().ignore();
            }
          }, onError: out.addError),
        );
        subs.add(
          c.where('from', isEqualTo: uid).snapshots().listen((s) {
            fromMe = [for (final d in s.docs) ?_talkFrom(d.id, d.data())];
            emit();
          }, onError: out.addError),
        );
      },
      onCancel: () async {
        for (final s in subs) {
          await s.cancel();
        }
      },
    );
    return out.stream;
  }

  @override
  Future<void> sendDirectTalk(String to, Uint8List audio, int seconds) => _group.collection('direct').add({
    'from': uid,
    'to': to,
    'seconds': seconds,
    'audio': Blob(audio),
    'createdAt': FieldValue.serverTimestamp(),
  });

  @override
  Future<Talk?> directTalk(String id) async {
    final d = await _group.collection('direct').doc(id).get();
    return _talkFrom(d.id, d.data());
  }

  @override
  Future<Talk?> talk(String id) async {
    final d = await _group.collection('talks').doc(id).get();
    return _talkFrom(d.id, d.data());
  }

  @override
  Future<Talk?> voiceTalk(String id) async {
    final v = (await _group.collection('voices').doc(id).get()).data();
    if (v == null) return null;
    final c = (await _group.collection('clips').doc(v['clipId'] as String).get()).data();
    final audio = c?['audio'];
    if (c == null || audio is! Blob) return null;
    return Talk(
      id: id,
      from: v['from'] as String,
      to: uid,
      seconds: (c['seconds'] as int?) ?? 0,
      at: (v['createdAt'] as Timestamp?)?.toDate() ?? DateTime.now(),
      audio: audio.bytes,
    );
  }

  /// pttVoices は「声を送る」の声も流せる版の目印、utcOffset は寝ている時間を決めるための時計のずれ（分）。
  @override
  Future<void> savePttToken(String token) => _db.collection('users').doc(uid).set({
    'pttToken': token,
    'pttGroupId': groupId,
    'pttVoices': true,
    'utcOffset': DateTime.now().timeZoneOffset.inMinutes,
  }, SetOptions(merge: true));

  @override
  Stream<GroupWake?> groupWake() => _group.snapshots().map((d) {
    final data = d.data();
    final m = data?['groupWakeMinute'];
    final at = data?['groupWakeAt'];
    if (m is! int || at is! Timestamp) return null;
    return GroupWake(minute: m, byName: (data?['groupWakeBy'] as String?) ?? '', version: at.millisecondsSinceEpoch);
  });

  @override
  Future<void> setGroupWake(int minute, String byName) =>
      _group.update({'groupWakeMinute': minute, 'groupWakeBy': byName, 'groupWakeAt': FieldValue.serverTimestamp()});

  @override
  Future<void> applyGroupWake(int minute, int version) =>
      _group.collection('members').doc(uid).update({'plannedMinute': minute, 'groupWakeSeen': version});

  @override
  Future<void> setPlannedMinute(int minute) => _group.collection('members').doc(uid).update({'plannedMinute': minute});
}
