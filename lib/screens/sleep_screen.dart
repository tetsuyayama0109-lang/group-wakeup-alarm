import 'dart:async';
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../audio/voice_io.dart';
import '../state/app_state.dart';
import '../state/models.dart';
import '../theme.dart';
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

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) => _check());
    WidgetsBinding.instance.addPostFrameCallback((_) {
      // ブラウザは、タップの直後でないと音を出させてくれない。開いたタップのうちに無音を一度鳴らしておく。
      _state.voice.play(wavFromPcm16(Uint8List(200)));
      _check();
    });
  }

  Future<void> _check() async {
    if (!mounted) return;
    setState(() {});
    if (_ringing || !_state.alarmDue) return;
    _ringing = true;
    await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const AlarmScreen()));
    _ringing = false;
    if (mounted && _state.alarmStoppedToday) Navigator.of(context).pop();
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final at = state.snoozeUntil ?? (state.hasMe ? state.me.plannedMinute : 0);
    return Scaffold(
      backgroundColor: const Color(0xFF03080A),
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
                  fontWeight: FontWeight.w300,
                  fontSize: 96,
                  letterSpacing: -4,
                  color: Color(0xFF7FA8A3),
                ),
              ),
              const SizedBox(height: 8),
              Text(
                state.alarmOn ? '${formatMinute(at)} に鳴ります' : 'アラームはオフです',
                style: const TextStyle(color: AppColors.accent, fontSize: 18, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 16),
              const Text(
                'この画面を開いたまま、充電しながら置いておいてください。\n画面を消したりアプリを閉じたりすると、Web版では鳴りません。',
                textAlign: TextAlign.center,
                style: TextStyle(color: AppColors.muted, fontSize: 13, height: 1.7),
              ),
              const Spacer(),
              OutlinedButton(onPressed: () => Navigator.of(context).pop(), child: const Text('おやすみモードを終わる')),
            ],
          ),
        ),
      ),
    );
  }
}
