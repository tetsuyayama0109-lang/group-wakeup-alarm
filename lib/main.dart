import 'dart:async';

import 'audio/walkie.dart';

import 'auth/apple_auth.dart';
import 'auth/google_auth.dart';
import 'audio/native_alarm.dart';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_callkit_incoming/entities/entities.dart';
import 'package:flutter_callkit_incoming/flutter_callkit_incoming.dart';
import 'package:material_ui/material_ui.dart';

import 'calls/call_service.dart';
import 'calls/callkit.dart';
import 'calls/live_talk.dart';
import 'data/firestore_backend.dart';
import 'firebase_options.dart';
import 'platform/network.dart';
import 'push/push.dart';
import 'screens/group_list_screen.dart';
import 'screens/home_shell.dart';
import 'screens/onboarding_screen.dart';
import 'state/app_state.dart';
import 'theme.dart';
import 'widgets/safety.dart';
import 'widgets/offline_banner.dart';

/// `--dart-define=DEMO=true` で起動すると、Firebaseを使わず仮データで動く。
const _demo = bool.fromEnvironment('DEMO');

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Web版では、日本語フォントを読み終えてから画面を出す（読み込み中に文字が□になるのを防ぐ）。
  if (kIsWeb) await _loadFonts();
  if (_demo) {
    runApp(GroupWakeupApp(state: AppState()));
    return;
  }
  await Firebase.initializeApp(options: currentFirebaseOptions);
  runApp(const LiveApp());
}

Future<void> _loadFonts() async {
  try {
    await Future.wait([
      (FontLoader('NotoSansJP')..addFont(rootBundle.load('assets/fonts/NotoSansJP.ttf'))).load(),
    ]);
  } catch (_) {
    // 読めなくても起動は続ける
  }
}

/// 仮データでも本番でも使う、アプリの外枠。
class GroupWakeupApp extends StatelessWidget {
  const GroupWakeupApp({super.key, required this.state});

  final AppState state;

  @override
  Widget build(BuildContext context) {
    return AppScope(
      state: state,
      child: MaterialApp(
        title: 'WAKE',
        debugShowCheckedModeBanner: false,
        theme: buildTheme(),
        locale: const Locale('ja'),
        builder: (context, child) => OfflineBanner(child: child!),
        home: const HomeShell(),
      ),
    );
  }
}

/// Firebaseにログインし、グループに入っていればホーム、まだならはじめての画面を出す。
class LiveApp extends StatefulWidget {
  const LiveApp({super.key});

  @override
  State<LiveApp> createState() => _LiveAppState();
}

class _LiveAppState extends State<LiveApp> {
  String? _uid;
  AppState? _state;
  Object? _error;
  StreamSubscription<bool>? _network;
  StreamSubscription<CallEvent?>? _callEvents;

  @override
  void initState() {
    super.initState();
    // 通信が切れていて始められなかったときは、戻ったら自動でやり直す
    _network = networkChanges.listen((on) {
      if (on && _error != null) _restore();
    });
    GoogleAuth.accountChanged.addListener(_onAccountChanged);
    AppleAuth.accountChanged.addListener(_onAccountChanged);
    if (CallKitBridge.supported) _callEvents = CallKitBridge.events.listen(_onCallEvent);
    if (_walkie.supported) {
      _walkieSubs
        ..add(_walkie.talks.listen(_onWalkieTalk))
        ..add(_walkie.transmits.listen(_onWalkieTransmit));
    }
    _restore();
  }

  final _walkieSubs = <StreamSubscription<Object?>>[];

  /// 通知から開くグループ（Web版）。最初の1回だけ使う。
  String? _openFirst = kIsWeb ? Uri.base.queryParameters['g'] : null;

  /// グループを開いていない間（アプリを閉じていたときなど）に届いた声。グループを開いてから流す。
  Future<void> _onWalkieTalk(({String groupId, String talkId}) t) async {
    if (_state != null) return; // 開いているグループが受ける
    // 一覧を見ている最中は、勝手に画面を切り替えない
    if (WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed || !await _openFor(t.groupId)) {
      await _walkie.finished();
      return;
    }
    await _state?.playNativeTalk(t);
  }

  /// グループを開いていない間に、iPhoneの「話す」ボタンが押された。
  Future<void> _onWalkieTransmit(({bool on, String groupId}) t) async {
    if (_state != null || !t.on) return;
    if (!await _openFor(t.groupId)) {
      await _walkie.stopTransmitting();
      return;
    }
    if (_walkie.transmitting) await _state?.onTransmit(true);
  }

  Future<bool> _openFor(String groupId) async {
    final uid = _uid;
    if (uid == null || groupId.isEmpty) return false;
    try {
      final b = await FirestoreBackend.open(uid, groupId);
      if (!mounted) return false;
      if (_state == null) _enter(b);
      return true;
    } catch (_) {
      return false;
    }
  }

  /// 別のGoogleアカウントに入った：今の画面を閉じて、そのアカウントのグループから始め直す。
  void _onAccountChanged() {
    final close = _takeOpen();
    setState(() {
      _uid = null;
      _hasGroups = false;
      _addMode = null;
    });
    close();
    _restore();
  }

  Future<void> _restore() async {
    try {
      final r = await FirestoreBackend.restore();
      final b = r.backend;
      // 前からの人：アラームをまだ一度も決めていなければ、最後に開いていたグループをオンにする
      if (b != null) {
        await FirestoreBackend.ensureAlarmGroup(r.uid, b.groupId);
      } else {
        // 閉じている間にグループが削除されていたら、端末に残ったアラームを消す
        const NativeAlarm().cancel();
      }
      setState(() {
        _uid = r.uid;
        _error = null;
        _hasGroups = b != null;
        _hasData = r.hasData;
      });
      Push.register(r.uid);
      Push.refreshWeb(r.uid);
      if (CallKitBridge.supported) {
        final call = await CallKitBridge.accepted().catchError((Object _) => null);
        if (call != null) await _pickUp(call);
      }
      // 閉じている間に届いていた声を受け取る（ログインが済んでから）
      if (_state == null) await _walkie.flushPending();
      // 通知を押して開いたときは、そのグループをすぐ開く（電話の着信画面もすぐ出る）
      final first = _openFirst;
      _openFirst = null;
      if (first != null && _state == null) await _openFor(first);
    } catch (e) {
      setState(() => _error = e);
    }
  }

  /// グループに入っているか（入っていれば、最初にグループの一覧を出す）。
  bool _hasGroups = false;

  /// サーバーに何か残っているか（グループに入っていなくても、アカウントを削除できるようにする）。
  bool _hasData = false;

  /// アカウントを削除して、はじめての画面に戻る。
  Future<void> _deleteAccount() async {
    await FirestoreBackend.deleteAccount(_uid!);
    const NativeAlarm().cancel();
    if (!mounted) return;
    setState(() {
      _uid = null;
      _hasGroups = false;
      _hasData = false;
      _addMode = null;
      _notice = 'アカウントを削除しました。残っているデータは、数分のうちにサーバーから消えます';
    });
    await _restore();
  }

  /// 一覧から「グループを作る」「招待コードで入る」を開いた。
  int? _addMode;

  /// 着信画面で操作された。そのグループを開いていれば CallKitBridge が受けるので、ここでは開いていないときだけ受ける。
  Future<void> _onCallEvent(CallEvent? e) async {
    switch (e) {
      case CallEventActionCallAccept(:final callKitParams):
        await _pickUp(callKitParams);
      case CallEventActionCallDecline(:final callKitParams):
        final to = callTargetOf(callKitParams.extra);
        if (to == null || _state?.calls?.groupId == to.groupId) return;
        await FirebaseFirestore.instance
            .doc('groups/${to.groupId}/calls/${to.callId}')
            .update({'status': 'declined'})
            .catchError((Object _) {});
      default:
        break;
    }
  }

  /// 出ている途中の電話（同じ電話に2回出ない）。
  String? _pickingUp;

  /// 電話に出る：そのグループを開いてから、つなぐ。ログインがまだなら、終わったあと [_restore] から呼ばれる。
  Future<void> _pickUp(CallKitParams call) async {
    final to = callTargetOf(call.extra);
    final uid = _uid;
    if (to == null || uid == null || _pickingUp == to.callId || _state?.calls?.groupId == to.groupId) return;
    _pickingUp = to.callId;
    try {
      _enter(await FirestoreBackend.open(uid, to.groupId));
      await CallKitBridge.answer(_state!.calls!, to.callId, call.id);
    } catch (_) {
      await FlutterCallkitIncoming.endCall(call.id);
    }
  }

  CallKitBridge? _callKit;

  /// iPhoneのトランシーバー。アプリ全体で1つ。
  final _walkie = Walkie();

  /// 本番の状態を作る。本物の通話と、iPhoneの着信画面、一覧に戻る操作もここでつなぐ。
  AppState _live(FirestoreBackend b) {
    final state = AppState.live(b, walkie: _walkie);
    state.groups = GroupActions(
      showList: _showList,
      onClosed: (notice) {
        if (identical(_state, state)) _showList(notice);
      },
    );
    final calls = CallService(FirebaseFirestore.instance, b.uid, b.groupId);
    state.calls = calls;
    state.live = LiveTalk(FirebaseFirestore.instance, b.uid, b.groupId);
    _callKit = CallKitBridge(calls, (uid) => state.members.where((m) => m.id == uid).firstOrNull?.name ?? 'メンバー')
      ..start();
    return state;
  }

  /// グループを開く。前のグループの状態は閉じる。
  void _enter(FirestoreBackend b) {
    FirestoreBackend.ensureAlarmGroup(b.uid, b.groupId).catchError((Object _) {});
    final close = _takeOpen();
    setState(() {
      _state = _live(b);
      _notice = null;
      _hasGroups = true;
      _addMode = null;
    });
    close();
  }

  /// 一覧に戻ったときに出すお知らせ。
  String? _notice;

  /// ホームを閉じて、グループの一覧に戻る。
  void _showList([String? notice]) {
    final close = _takeOpen();
    setState(() => _notice = notice);
    close();
  }

  /// 開いているグループを画面から外し、あとで閉じる関数を返す（画面を作り直してから閉じる）。
  VoidCallback _takeOpen() {
    final old = _state;
    final oldCallKit = _callKit;
    _state = null;
    _callKit = null;
    return () {
      oldCallKit?.dispose();
      old?.calls?.dispose();
      old?.live?.dispose();
      old?.dispose();
    };
  }

  @override
  void dispose() {
    GoogleAuth.accountChanged.removeListener(_onAccountChanged);
    AppleAuth.accountChanged.removeListener(_onAccountChanged);
    _network?.cancel();
    _callEvents?.cancel();
    for (final s in _walkieSubs) {
      s.cancel();
    }
    _takeOpen()();
    super.dispose();
  }

  Future<void> _create({required String groupName, required String myName, required int plannedMinute}) async {
    _enter(
      await FirestoreBackend.createGroup(uid: _uid!, groupName: groupName, myName: myName, plannedMinute: plannedMinute),
    );
  }

  Future<bool> _join({required String code, required String myName, required int plannedMinute}) async {
    final b = await FirestoreBackend.joinGroup(uid: _uid!, code: code, myName: myName, plannedMinute: plannedMinute);
    if (b == null) return false;
    _enter(b);
    return true;
  }

  @override
  Widget build(BuildContext context) {
    final state = _state;
    // グループを開いたら、画面ごと作り直す（前のグループの画面を残さない）
    if (state != null) return GroupWakeupApp(key: ObjectKey(state), state: state);
    final uid = _uid;
    final add = _addMode;
    final Widget home;
    if (_error != null) {
      home = Scaffold(
        body: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('サーバーにつながりませんでした'),
              const SizedBox(height: 12),
              FilledButton(onPressed: _restore, child: const Text('もう一度試す')),
            ],
          ),
        ),
      );
    } else if (uid == null) {
      home = const Scaffold(body: Center(child: CircularProgressIndicator()));
    } else if (_hasGroups && add != null) {
      // 一覧から開いた「グループを作る」「招待コードで入る」
      home = PopScope(
        canPop: false,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) setState(() => _addMode = null);
        },
        child: Scaffold(
          appBar: AppBar(
            title: Text(add == 1 ? '招待コードで入る' : 'グループを作る'),
            leading: BackButton(onPressed: () => setState(() => _addMode = null)),
          ),
          body: OnboardingScreen(onCreate: _create, onJoin: _join, startWithJoin: add == 1),
        ),
      );
    } else if (_hasGroups) {
      home = GroupListScreen(
        notice: _notice,
        load: () => FirestoreBackend.groupSummaries(uid),
        onOpen: (id) async => _enter(await FirestoreBackend.open(uid, id)),
        onAlarm: (id) => FirestoreBackend.setAlarmGroupFor(uid, id),
        onCreate: () => setState(() {
          _addMode = 0;
          _notice = null;
        }),
        onJoin: () => setState(() {
          _addMode = 1;
          _notice = null;
        }),
        onBlocked: (context) => showBlockedSheet(
          context,
          load: () => FirestoreBackend.blockedFor(uid),
          unblock: (id) => FirestoreBackend.unblockFor(uid, id),
        ),
        onDeleteAccount: _deleteAccount,
        onFeedback: (text) async {
          try {
            await FirestoreBackend.sendFeedbackFor(uid, text);
            return null;
          } catch (_) {
            return '送れませんでした。通信を確かめて、もう一度お試しください';
          }
        },
      );
    } else {
      home = OnboardingScreen(
        onGoogle: GoogleAuth.signIn,
        onApple: AppleAuth.available ? AppleAuth.signIn : null,
        onDeleteAccount: _hasData ? _deleteAccount : null,
        notice: _notice,
        onCreate: _create,
        onJoin: _join,
      );
    }
    return MaterialApp(
      title: 'WAKE',
      debugShowCheckedModeBanner: false,
      theme: buildTheme(),
      locale: const Locale('ja'),
      builder: (context, child) => OfflineBanner(child: child!),
      home: home,
    );
  }
}
