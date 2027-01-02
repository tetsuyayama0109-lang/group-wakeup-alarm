import 'package:material_ui/material_ui.dart';

import '../audio/buzz.dart';
import '../calls/call_service.dart';
import '../state/app_state.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'call_screen.dart';

/// 電話で起こされる側（アプリを開いているとき）。着信音が鳴り、ふるえる。出ると話せて、「起きた」になる。
/// iPhoneアプリでは、かわりにiPhoneの標準の着信画面が出る。
class IncomingCallScreen extends StatefulWidget {
  const IncomingCallScreen({super.key, required this.callerId, this.callId});

  final String callerId;

  /// 本物の呼び出しのID。デモでは null。
  final String? callId;

  @override
  State<IncomingCallScreen> createState() => _IncomingCallScreenState();
}

class _IncomingCallScreenState extends State<IncomingCallScreen> {
  static const _muted = AppColors.alarmMuted;

  final _buzz = Buzz();
  AppState? _state;
  CallService? _calls;

  /// 応答か拒否を押した（このあと着信が消えるのは自分の操作なので、画面はこちらで閉じる）。
  bool _done = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_state != null) return;
    final state = _state = AppScope.of(context);
    state.callRinging = true;
    _buzz.start();
    if (widget.callId != null) _calls = state.calls?..incoming.addListener(_onIncoming);
  }

  /// 相手が切った・1分たった：着信音を止めて閉じる。
  void _onIncoming() {
    if (_done || !mounted || _calls?.incoming.value?.id == widget.callId) return;
    _stop();
    showToast(context, '${_state!.memberName(widget.callerId)}さんからの電話が切れました');
    final route = ModalRoute.of(context);
    if (route != null) Navigator.of(context).removeRoute(route);
  }

  void _stop() {
    _done = true;
    _buzz.stop();
    _state?.callRinging = false;
  }

  @override
  void dispose() {
    _calls?.incoming.removeListener(_onIncoming);
    _stop();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final callerId = widget.callerId;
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
                      _stop();
                      final id = widget.callId;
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
                      _stop();
                      state.wakeUp();
                      final id = widget.callId;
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
