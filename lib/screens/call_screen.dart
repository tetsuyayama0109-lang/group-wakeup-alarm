import 'package:material_ui/material_ui.dart';

import '../state/app_state.dart';
import '../theme.dart';
import '../widgets/common.dart';

/// 電話で起こす（かける側）。相手が出る前から自分の声が相手に流れる。
class CallScreen extends StatelessWidget {
  const CallScreen({super.key, required this.memberId});

  final String memberId;

  @override
  Widget build(BuildContext context) {
    final target = AppScope.of(context).member(memberId);
    return Scaffold(
      backgroundColor: const Color(0xFF0A0F1E),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 72, 24, 40),
          child: Column(
            children: [
              Avatar(target.initial, size: 120),
              const SizedBox(height: 14),
              Text(target.name, style: const TextStyle(fontSize: 30, fontWeight: FontWeight.w900)),
              const SizedBox(height: 6),
              const Text(
                '呼び出し中…',
                style: TextStyle(color: AppColors.accent, fontSize: 16, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 24),
              const AppCard(
                padding: EdgeInsets.all(16),
                child: Column(
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.circle, size: 10, color: AppColors.danger),
                        SizedBox(width: 8),
                        Text('あなたの声が流れています', style: TextStyle(fontWeight: FontWeight.w700)),
                      ],
                    ),
                    SizedBox(height: 10),
                    Waveform(color: AppColors.green),
                    SizedBox(height: 10),
                    Text(
                      '相手が電話に出る前から、着信中の相手のスマホであなたの声がそのまま聞こえます',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: AppColors.muted, fontSize: 12, height: 1.6),
                    ),
                  ],
                ),
              ),
              const Spacer(),
              RoundCallButton(
                color: AppColors.danger,
                icon: Icons.call_end,
                label: '終了',
                onTap: () {
                  showToast(context, '${target.name}さんへの通話を終了しました');
                  Navigator.of(context).pop();
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 通話画面の丸ボタン。
class RoundCallButton extends StatelessWidget {
  const RoundCallButton({super.key, required this.color, required this.icon, required this.label, required this.onTap});

  final Color color;
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        IconButton(
          tooltip: label,
          onPressed: onTap,
          icon: Icon(icon, size: 32, color: Colors.white),
          style: IconButton.styleFrom(backgroundColor: color, minimumSize: const Size(76, 76)),
        ),
        const SizedBox(height: 8),
        Text(label, style: const TextStyle(color: AppColors.muted, fontSize: 13)),
      ],
    );
  }
}
