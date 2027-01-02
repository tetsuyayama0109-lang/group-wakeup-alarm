import 'package:material_ui/material_ui.dart';

import '../state/app_state.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'call_screen.dart';

/// 電話で起こされる側（アプリを開いているとき）。出ると話せて、「起きた」になる。
/// iPhoneアプリでは、かわりにiPhoneの標準の着信画面が出る。
class IncomingCallScreen extends StatelessWidget {
  const IncomingCallScreen({super.key, required this.callerId, this.callId});

  final String callerId;

  /// 本物の呼び出しのID。デモでは null。
  final String? callId;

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
              Text('WAKE · ${state.groupName}', style: const TextStyle(color: _muted, fontSize: 14)),
              const SizedBox(height: 12),
              Avatar(caller.initial, icon: caller.icon, size: 120),
              const SizedBox(height: 12),
              Text(caller.name, style: const TextStyle(fontSize: 30, fontWeight: FontWeight.w900)),
              const Text('着信中', style: TextStyle(color: _muted, fontSize: 15)),
              const SizedBox(height: 20),
              const Text(
                '出ると話せます。出ると「起きた」になります',
                textAlign: TextAlign.center,
                style: TextStyle(color: _muted, fontSize: 13),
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
                      final id = callId;
                      if (id != null) state.calls?.decline(id);
                      showToast(context, '着信を拒否しました');
                      Navigator.of(context).pop();
                    },
                  ),
                  RoundCallButton(
                    color: AppColors.accent,
                    icon: Icons.call,
                    label: '応答',
                    onTap: () async {
                      state.wakeUp();
                      final id = callId;
                      final calls = state.calls;
                      if (id == null || calls == null) {
                        showToast(context, '${caller.name}さんと通話しました。「起きた」になりました');
                        Navigator.of(context).pop();
                        return;
                      }
                      final nav = Navigator.of(context);
                      nav.pushReplacement(
                        MaterialPageRoute<void>(builder: (_) => CallScreen(memberId: callerId, startCall: false)),
                      );
                      if (state.talking) await state.endTalk();
                      await calls.answer(id);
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
