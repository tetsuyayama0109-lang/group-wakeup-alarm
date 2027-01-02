import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../audio/buzz.dart';
import '../state/app_state.dart';
import '../state/models.dart';
import '../theme.dart';
import '../widgets/common.dart';

/// アラーム鳴動中。届いた声（なければグループの目覚まし音）が鳴る。
class AlarmScreen extends StatefulWidget {
  const AlarmScreen({super.key});

  @override
  State<AlarmScreen> createState() => _AlarmScreenState();
}

class _AlarmScreenState extends State<AlarmScreen> {
  late final AppState _state = AppScope.of(context);
  bool _started = false;

  /// 届いた声を流し終えたら、目覚まし音に戻すためのタイマー。
  Timer? _back;

  /// 鳴らせる状態が切れないように、ときどき起こすタイマー。
  Timer? _keep;
  Member? _heard;
  final _buzz = Buzz();

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_started) {
      _started = true;
      _state.alarmRinging = true;
      _state.addListener(_onState);
      _ring();
      _buzz.start();
      _keep = Timer.periodic(const Duration(seconds: 10), (_) => _state.voice.keepAlive());
    }
  }

  /// 「起きた！」か「あと5分」を押すまで、設定した目覚まし音を途切れずにくり返す。
  /// 途中で声が届いたら、その声を1回流してから目覚まし音に戻る。
  void _ring() {
    if (!mounted) return;
    _back?.cancel();
    final v = _state.takeRingVoice();
    if (v != null && _state.playClip(v.clip)) {
      _state.markVoiceHeard(v.voiceId);
      setState(() => _heard = v.from);
      _back = Timer(Duration(seconds: v.clip.seconds + 1), _ring);
      return;
    }
    _state.ringLoop();
  }

  /// 鳴っている最中に新しい声が届いたら、今の音を止めて、すぐその声を流す。
  void _onState() {
    if (!mounted || !_state.hasRingVoice) return;
    _state.voice.stopPlayback();
    _ring();
  }

  @override
  void dispose() {
    _state.alarmRinging = false;
    _state.takeRingVoice();
    _state.removeListener(_onState);
    _buzz.stop();
    _back?.cancel();
    _keep?.cancel();
    _state.voice.stopPlayback();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final alarm = state.alarmVoice;
    final sender = _heard;
    // 戻るボタン・戻るジェスチャーでは止まらない（「起きた！」か「あと5分」を押すまで鳴り続ける）
    return PopScope(
      canPop: false,
      child: _body(context, state, alarm, sender),
    );
  }

  Widget _body(BuildContext context, AppState state, ({VoiceClip clip, Member? from}) alarm, Member? sender) {
    return Scaffold(
      backgroundColor: AppColors.alarmBg,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 48, 24, 24),
          child: Column(
            children: [
              Text(
                state.hasMe ? 'アラーム · ${formatMinute(state.alarmMinute)}' : 'アラーム',
                style: const TextStyle(color: AppColors.alarmMuted, fontSize: 15),
              ),
              Text(
                formatMinute(state.nowMinute),
                style: const TextStyle(fontSize: 96, fontWeight: FontWeight.w900, letterSpacing: -3, height: 1.1),
              ),
              const SizedBox(height: 32),
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(color: AppColors.alarmCard, borderRadius: BorderRadius.circular(8)),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Avatar(sender?.initial ?? '♪', icon: sender?.icon),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                sender == null ? 'グループの目覚まし音「${alarm.clip.title}」' : '${sender.name}さんから声が届きました',
                                style: const TextStyle(fontWeight: FontWeight.w700),
                              ),
                              Text(
                                alarm.clip.playable ? alarm.clip.lengthLabel : '見本の音なので、電子音が鳴ります',
                                style: const TextStyle(color: AppColors.alarmMuted, fontSize: 12),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    Row(
                      children: [
                        const Expanded(child: Waveform(barWidth: 5, maxHeight: 40)),
                        IconButton(
                          tooltip: '最初から鳴らし直す',
                          onPressed: () {
                            state.voice.unlock();
                            _ring();
                          },
                          icon: const Icon(Icons.replay, color: AppColors.accent),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              Text(
                '「起きた！」か「あと5分」を押すまで鳴り続けます',
                textAlign: TextAlign.center,
                style: const TextStyle(color: AppColors.alarmMuted, fontSize: 12, height: 1.6),
              ),
              const Spacer(),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(44, 64),
                    textStyle: const TextStyle(fontFamily: 'NotoSansJP', fontSize: 20, fontWeight: FontWeight.w900),
                  ),
                  onPressed: () {
                    state.wakeUp();
                    showToast(context, 'おはよう！みんなに「起きた」と通知しました');
                    Navigator.of(context).pop();
                  },
                  child: const Text('起きた！'),
                ),
              ),
              const SizedBox(height: 8),
              TextButton(
                style: TextButton.styleFrom(foregroundColor: AppColors.alarmMuted, minimumSize: const Size(44, 52)),
                onPressed: () {
                  state.snooze();
                  showToast(context, '5分後にもう一度鳴ります。みんなに通知しました');
                  Navigator.of(context).pop();
                },
                child: const Text('あと5分（みんなに通知されます）'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
