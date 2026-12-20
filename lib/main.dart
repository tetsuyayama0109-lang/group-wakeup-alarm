import 'audio/walkie.dart';

import 'auth/google_auth.dart';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'calls/call_service.dart';
import 'calls/callkit.dart';
import 'calls/live_talk.dart';
import 'data/firestore_backend.dart';
import 'firebase_options.dart';
import 'push/push.dart';
import 'screens/home_shell.dart';
import 'screens/onboarding_screen.dart';
import 'state/app_state.dart';
import 'theme.dart';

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
      (FontLoader('SpaceGrotesk')..addFont(rootBundle.load('assets/fonts/SpaceGrotesk.ttf'))).load(),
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
        builder: (context, child) => GlowBackground(child: child!),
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

  @override
  void initState() {
    super.initState();
    GoogleAuth.accountChanged.addListener(_onAccountChanged);
    _restore();
  }

  /// 別のGoogleアカウントに入った：今の画面を閉じて、そのアカウントのグループから始め直す。
  void _onAccountChanged() {
    final old = _state;
    final oldCallKit = _callKit;
    setState(() {
      _state = null;
      _uid = null;
    });
    oldCallKit?.dispose();
    old?.calls?.dispose();
    old?.live?.dispose();
    old?.dispose();
    _restore();
  }

  Future<void> _restore() async {
    try {
      final r = await FirestoreBackend.restore();
      setState(() {
        _uid = r.uid;
        _error = null;
        if (r.backend != null) _state = _live(r.backend!);
      });
      Push.register(r.uid);
      Push.refreshWeb(r.uid);
    } catch (e) {
      setState(() => _error = e);
    }
  }

  CallKitBridge? _callKit;

  /// iPhoneのトランシーバー。アプリ全体で1つ。
  final _walkie = Walkie();

  /// 本番の状態を作る。本物の通話と、iPhoneの着信画面、グループの切り替えもここでつなぐ。
  AppState _live(FirestoreBackend b) {
    final state = AppState.live(b, walkie: _walkie)..groups = _groupActions();
    final calls = CallService(FirebaseFirestore.instance, b.uid, b.groupId);
    state.calls = calls;
    state.live = LiveTalk(FirebaseFirestore.instance, b.uid, b.groupId);
    _callKit = CallKitBridge(calls, (uid) => state.members.where((m) => m.id == uid).firstOrNull?.name ?? 'メンバー')
      ..start();
    return state;
  }

  /// グループを切り替える・増やす。今の状態は閉じて、新しいグループの状態を作り直す。
  GroupActions _groupActions() => GroupActions(
    list: () => FirestoreBackend.myGroups(_uid!),
    switchTo: (id) async => _replace(await FirestoreBackend.open(_uid!, id)),
    create: ({required groupName, required myName, required plannedMinute}) async => _replace(
      await FirestoreBackend.createGroup(
        uid: _uid!,
        groupName: groupName,
        myName: myName,
        plannedMinute: plannedMinute,
      ),
    ),
    join: ({required code, required myName, required plannedMinute}) async {
      final b = await FirestoreBackend.joinGroup(uid: _uid!, code: code, myName: myName, plannedMinute: plannedMinute);
      if (b == null) return false;
      _replace(b);
      return true;
    },
  );

  void _replace(FirestoreBackend b) {
    final old = _state;
    final oldCallKit = _callKit;
    setState(() => _state = _live(b));
    oldCallKit?.dispose();
    old?.calls?.dispose();
    old?.live?.dispose();
    old?.dispose();
  }

  @override
  void dispose() {
    GoogleAuth.accountChanged.removeListener(_onAccountChanged);
    _callKit?.dispose();
    _state?.calls?.dispose();
    _state?.live?.dispose();
    _state?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = _state;
    // グループを切り替えたら、画面ごと作り直す（前のグループの画面を残さない）
    if (state != null) return GroupWakeupApp(key: ObjectKey(state), state: state);
    return MaterialApp(
      title: 'WAKE',
      debugShowCheckedModeBanner: false,
      theme: buildTheme(),
      locale: const Locale('ja'),
      builder: (context, child) => GlowBackground(child: child!),
      home: _error != null
          ? Scaffold(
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
            )
          : _uid == null
          ? const Scaffold(body: Center(child: CircularProgressIndicator()))
          : OnboardingScreen(
              onGoogle: GoogleAuth.signIn,
              onCreate: ({required groupName, required myName, required plannedMinute}) async {
                final b = await FirestoreBackend.createGroup(
                  uid: _uid!,
                  groupName: groupName,
                  myName: myName,
                  plannedMinute: plannedMinute,
                );
                setState(() => _state = _live(b));
              },
              onJoin: ({required code, required myName, required plannedMinute}) async {
                final b = await FirestoreBackend.joinGroup(
                  uid: _uid!,
                  code: code,
                  myName: myName,
                  plannedMinute: plannedMinute,
                );
                if (b == null) return false;
                setState(() => _state = _live(b));
                return true;
              },
            ),
    );
  }
}
