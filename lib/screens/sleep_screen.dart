import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../platform/wake_lock.dart';
import '../state/app_state.dart';
import '../state/models.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'alarm_screen.dart';

/// おやすみモード：この画面を開いたまま置いておくと、起きる時刻にアラームが鳴る。
class SleepScreen extends StatefulWidget {
  const SleepScreen({super.key});

  @override
  State<SleepScreen> createState() => _SleepScreenState();
}

class _SleepScreenState extends State<SleepScreen> {
  late final AppState _state = AppScope.of(context);
  Timer? _timer;
  bool _ringing = false;

  /// 画面が消えないようにできたか。null はまだ確かめていない。
  bool? _screenKept;
  int _tick = 0;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) => _check());
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _state.armAlarm();
      _keepOn();
      _check();
    });
  }

  Future<void> _keepOn() async {
    final ok = await keepScreenOn();
    if (mounted && ok != _screenKept) setState(() => _screenKept = ok);
  }

  Future<void> _check() async {
    if (!mounted) return;
    // 画面を切り替えると「画面を消さない」が外れることがあるので、30秒ごとにかけ直す。
    if (++_tick % 30 == 0) _keepOn();
    // 音を鳴らせる状態が切れないように、20秒ごとに聞こえない音を流す
    if (_tick % 20 == 0) _state.voice.keepAlive();
    setState(() {});
    if (_ringing || !_state.alarmDue) return;
    _ringing = true;
    await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const AlarmScreen()));
    _ringing = false;
    if (mounted && _state.alarmStopped) Navigator.of(context).pop();
  }

  @override
  void dispose() {
    _timer?.cancel();
    releaseScreen();
    _state.disarmAlarm();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final at = state.snoozeUntil ?? state.alarmMinute;
    return Scaffold(
      backgroundColor: AppColors.alarmBg,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 24, 24, 24),
          child: Column(
            children: [
              const Spacer(),
              Text(
                formatMinute(state.now.hour * 60 + state.now.minute),
                style: const TextStyle(
                  fontFamily: numberFont,
                  fontWeight: FontWeight.w700,
                  fontSize: 96,
                  letterSpacing: -4,
                  color: Color(0xFF8A8A8A),
                ),
              ),
              const SizedBox(height: 8),
              Text(
                state.alarmOn ? '${_dayLabel(state)}${formatMinute(at)} に鳴ります' : 'アラームはオフです',
                style: const TextStyle(color: AppColors.accent, fontSize: 18, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 12),
              if (_screenKept != null)
                Text(
                  _screenKept! ? '画面は自動で消えません' : 'このブラウザでは画面が自動で消えることがあります',
                  style: TextStyle(
                    color: _screenKept! ? AppColors.accent : AppColors.late,
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              const Spacer(),
              const _Tips(),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 8)),
                      onPressed: () {
                        state.voice.unlock();
                        state.ringOnce();
                        showToast(context, '聞こえる音量か確かめてください');
                      },
                      icon: const Icon(Icons.volume_up_outlined, size: 18),
                      label: const Text('テストで鳴らす'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () {
                        state.voice.stopPlayback();
                        Navigator.of(context).pop();
                      },
                      child: const Text('終わる'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 確実に鳴らすためのコツ。
class _Tips extends StatelessWidget {
  const _Tips();

  static const _items = [
    (Icons.screen_lock_portrait_outlined, 'この画面を開いたまま置く。電源ボタンで画面を消すと鳴りません'),
    (Icons.battery_charging_full, '充電しながら置く'),
    (Icons.volume_up_outlined, '音量ボタンで、聞こえる音量まで上げておく'),
    (Icons.add_to_home_screen, 'Safariの共有ボタン →「ホーム画面に追加」から開くと安定します'),
  ];

  @override
  Widget build(BuildContext context) {
    return AppCard(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('確実に鳴らすために', style: TextStyle(fontWeight: FontWeight.w700)),
          const SizedBox(height: 6),
          for (final (icon, text) in _items)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(icon, size: 18, color: AppColors.accent),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(text, style: const TextStyle(color: AppColors.muted, fontSize: 13, height: 1.5)),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// 鳴るのが明日なら「明日 」を付ける。
String _dayLabel(AppState state) {
  final t = state.alarmTarget;
  if (t == null) return '';
  final n = state.now;
  return (t.year == n.year && t.month == n.month && t.day == n.day) ? '' : '明日 ';
}
