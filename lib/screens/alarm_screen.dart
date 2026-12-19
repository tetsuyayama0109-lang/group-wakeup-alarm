import 'package:material_ui/material_ui.dart';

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
  bool _played = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // 開いたら一度だけ声を鳴らす（ブラウザでも、画面を開いたタップの直後なので再生できる）。
    if (!_played) {
      _played = true;
      _state.playClip(_state.alarmVoice.clip);
    }
  }

  @override
  void dispose() {
    _state.voice.stopPlayback();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final alarm = state.alarmVoice;
    final sender = alarm.from;
    return Scaffold(
      backgroundColor: AppColors.alarmBg,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 48, 24, 24),
          child: Column(
            children: [
              Text(
                state.hasMe ? 'アラーム · ${formatMinute(state.me.plannedMinute)}' : 'アラーム',
                style: const TextStyle(color: AppColors.alarmMuted, fontSize: 15),
              ),
              Text(
                formatMinute(state.nowMinute),
                style: const TextStyle(fontSize: 88, fontWeight: FontWeight.w700, height: 1.1),
              ),
              const SizedBox(height: 32),
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(color: AppColors.alarmCard, borderRadius: BorderRadius.circular(20)),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Avatar(sender?.initial ?? '♪', highlight: true),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                sender == null ? 'グループの目覚まし音「${alarm.clip.title}」' : '${sender.name}さんの声が鳴っています',
                                style: const TextStyle(fontWeight: FontWeight.w700),
                              ),
                              Text(
                                alarm.clip.playable ? alarm.clip.lengthLabel : '${alarm.clip.lengthLabel} · 見本（音なし）',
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
                          tooltip: 'もう一度鳴らす',
                          onPressed: () => state.playClip(alarm.clip),
                          icon: const Icon(Icons.replay, color: AppColors.accent),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              Text(
                '個人あての声がないときは、グループの目覚まし音「${state.groupClip.title}」が鳴ります',
                textAlign: TextAlign.center,
                style: const TextStyle(color: AppColors.alarmMuted, fontSize: 12, height: 1.6),
              ),
              const Spacer(),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(44, 64),
                    textStyle: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900),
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
