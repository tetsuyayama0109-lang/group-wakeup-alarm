import 'package:material_ui/material_ui.dart';

import '../calls/call_service.dart';
import '../state/app_state.dart';
import '../theme.dart';
import '../widgets/common.dart';

/// トランシーバーから電話に切り替える。会話していた相手なら、相手もそのまま電話に移る
/// （iPhoneアプリの相手には、iPhoneの着信画面が出る）。
Future<void> switchToCall(NavigatorState nav, AppState state, String memberId) async {
  if (state.talking) await state.endTalk(send: state.talkPartner != memberId);
  await nav.push(MaterialPageRoute<void>(builder: (_) => CallScreen(memberId: memberId)));
}

/// 電話（かける側・通話中）。
///
/// 本番では本物の音声通話をする。相手のiPhoneはロック中でも普通の電話のように鳴り、出たら話せる。
/// [startCall] が true ならこの画面を開いたときに電話をかける。false なら、出た電話の通話中画面。
class CallScreen extends StatefulWidget {
  const CallScreen({super.key, required this.memberId, this.startCall = true});

  final String memberId;
  final bool startCall;

  @override
  State<CallScreen> createState() => _CallScreenState();
}

class _CallScreenState extends State<CallScreen> {
  CallService? _calls;
  String? _error;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      final calls = AppScope.of(context).calls;
      if (calls == null) return;
      setState(() => _calls = calls);
      calls.phase.addListener(_onPhase);
      if (widget.startCall) {
        try {
          await calls.start(widget.memberId);
        } catch (_) {
          if (mounted) setState(() => _error = 'かけられませんでした。マイクの許可と通信を確かめてください');
        }
      }
    });
  }

  void _onPhase() {
    if (!mounted) return;
    setState(() {});
    if (_calls?.phase.value == CallPhase.ended) {
      Future<void>.delayed(const Duration(milliseconds: 900), () {
        if (mounted && Navigator.of(context).canPop()) Navigator.of(context).pop();
      });
    }
  }

  @override
  void dispose() {
    _calls?.phase.removeListener(_onPhase);
    super.dispose();
  }

  String get _status {
    if (_error != null) return _error!;
    return switch (_calls?.phase.value) {
      null => '呼び出し中…',
      CallPhase.idle || CallPhase.calling => 'つないでいます…',
      CallPhase.ringing => '呼び出し中…（相手のスマホが鳴っています）',
      CallPhase.connecting => 'つないでいます…',
      CallPhase.connected => '通話中',
      CallPhase.reconnecting => '電波が切れました。つなぎ直しています…',
      CallPhase.ended => '通話が終わりました',
    };
  }

  @override
  Widget build(BuildContext context) {
    final target = AppScope.of(context).member(widget.memberId);
    final calls = _calls;
    final connected = calls?.phase.value == CallPhase.connected;
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 72, 24, 40),
          child: Column(
            children: [
              Avatar(target.initial, icon: target.icon, size: 120, dim: !connected),
              const SizedBox(height: 14),
              Text(target.name, style: const TextStyle(fontSize: 30, fontWeight: FontWeight.w900)),
              const SizedBox(height: 6),
              Text(
                _status,
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: _error != null ? AppColors.late : AppColors.accent,
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 24),
              if (calls == null)
                const Text(
                  'デモでは実際には電話をかけません',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: AppColors.muted, fontSize: 13),
                )
              else if (!connected && calls.phase.value != CallPhase.reconnecting)
                const Text(
                  '相手が出たら話せます。1分出なければ終わります',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: AppColors.muted, fontSize: 13, height: 1.6),
                ),
              const Spacer(),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceAround,
                children: [
                  if (calls != null)
                    ValueListenableBuilder(
                      valueListenable: calls.muted,
                      builder: (context, muted, _) => RoundCallButton(
                        color: muted ? AppColors.late : AppColors.card,
                        icon: muted ? Icons.mic_off : Icons.mic,
                        label: muted ? 'ミュート中' : 'ミュート',
                        onTap: calls.toggleMute,
                      ),
                    ),
                  RoundCallButton(
                    color: AppColors.danger,
                    icon: Icons.call_end,
                    label: '終了',
                    onTap: () async {
                      await calls?.hangUp();
                      if (!context.mounted) return;
                      if (calls == null) showToast(context, '${target.name}さんへの通話を終了しました');
                      if (Navigator.of(context).canPop()) Navigator.of(context).pop();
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
