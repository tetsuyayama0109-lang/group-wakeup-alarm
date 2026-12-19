import 'package:material_ui/material_ui.dart';

import '../state/app_state.dart';
import '../state/models.dart';
import '../theme.dart';
import '../widgets/common.dart';

/// アラーム鳴動中。届いた声（なければグループの目覚まし音）が鳴る。
class AlarmScreen extends StatelessWidget {
  const AlarmScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    return Scaffold(
      backgroundColor: AppColors.alarmBg,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 48, 24, 24),
          child: Column(
            children: [
              Text(
                'アラーム · ${formatMinute(state.me.plannedMinute)}',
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
                child: const Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Avatar('ゆ', highlight: true),
                        SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('ゆうとさんの声が鳴っています', style: TextStyle(fontWeight: FontWeight.w700)),
                              Text('0:08', style: TextStyle(color: AppColors.alarmMuted, fontSize: 12)),
                            ],
                          ),
                        ),
                      ],
                    ),
                    SizedBox(height: 14),
                    Waveform(barWidth: 5, maxHeight: 40),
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
