import 'package:material_ui/material_ui.dart';

import '../state/app_state.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'call_screen.dart';

/// 電話で起こされる側。出る前からかけた人の声が聞こえる。
class IncomingCallScreen extends StatelessWidget {
  const IncomingCallScreen({super.key, required this.callerId});

  final String callerId;

  static const _muted = AppColors.alarmMuted;

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final caller = state.member(callerId);
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 56, 24, 40),
          child: Column(
            children: [
              Text('グループ目覚まし · ${state.groupName}', style: const TextStyle(color: _muted, fontSize: 14)),
              const SizedBox(height: 12),
              Avatar(caller.initial, size: 120, highlight: true),
              const SizedBox(height: 12),
              Text(caller.name, style: const TextStyle(fontSize: 30, fontWeight: FontWeight.w900)),
              const Text('着信中', style: TextStyle(color: _muted, fontSize: 15)),
              const SizedBox(height: 20),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(color: AppColors.card, borderRadius: BorderRadius.circular(20)),
                child: Column(
                  children: [
                    Text('${caller.name}の声が聞こえています', style: const TextStyle(fontWeight: FontWeight.w700)),
                    const SizedBox(height: 10),
                    const Waveform(color: AppColors.accent),
                    const SizedBox(height: 10),
                    const Text('出なくても声はスピーカーから流れます', style: TextStyle(color: _muted, fontSize: 12)),
                  ],
                ),
              ),
              const Spacer(),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceAround,
                children: [
                  RoundCallButton(
                    color: AppColors.danger,
                    icon: Icons.call_end,
                    label: '拒否',
                    onTap: () {
                      showToast(context, '着信を拒否しました。グループに通知されます');
                      Navigator.of(context).pop();
                    },
                  ),
                  RoundCallButton(
                    color: AppColors.accent,
                    icon: Icons.call,
                    label: '応答',
                    onTap: () {
                      state.wakeUp();
                      showToast(context, '${caller.name}さんと通話しました。「起きた」になりました');
                      Navigator.of(context).pop();
                    },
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
