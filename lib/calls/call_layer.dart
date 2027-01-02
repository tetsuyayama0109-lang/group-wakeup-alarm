import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'package:material_ui/material_ui.dart';

import '../screens/call_screen.dart';
import '../screens/incoming_call_screen.dart';
import '../state/app_state.dart';
import 'call_service.dart';
import 'callkit.dart';

/// アプリ全体の上に置いて、かかってきた電話を出す。相手の声もここで鳴らす。
class CallLayer extends StatefulWidget {
  const CallLayer({super.key, required this.child});

  final Widget child;

  @override
  State<CallLayer> createState() => _CallLayerState();
}

class _CallLayerState extends State<CallLayer> {
  CallService? _calls;
  String? _shownIncoming;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final calls = AppScope.of(context).calls;
    if (identical(calls, _calls)) return;
    _calls?.incoming.removeListener(_onIncoming);
    _calls?.current.removeListener(_onCurrent);
    _calls = calls;
    calls?.incoming.addListener(_onIncoming);
    calls?.current.addListener(_onCurrent);
    // アプリを閉じている間に電話に出たときは、画面ができる前に通話が始まっている
    if (calls?.current.value != null) WidgetsBinding.instance.addPostFrameCallback((_) => _onCurrent());
  }

  @override
  void dispose() {
    _calls?.incoming.removeListener(_onIncoming);
    _calls?.current.removeListener(_onCurrent);
    super.dispose();
  }

  void _onIncoming() {
    // iPhoneアプリでは、iPhoneの標準の着信画面（CallKit）が出るので、ここでは出さない
    if (CallKitBridge.supported) return;
    final c = _calls?.incoming.value;
    if (c == null || c.id == _shownIncoming || !mounted) return;
    if (AppScope.of(context).isBlocked(c.peerId)) return;
    _shownIncoming = c.id;
    // トランシーバーで会話していた相手が電話に切り替えたら、そのまま電話に移る
    if (AppScope.of(context).canSwitchToCall(c.peerId)) {
      _switchToCall(c);
      return;
    }
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => IncomingCallScreen(callerId: c.peerId, callId: c.id),
      ),
    );
  }

  Future<void> _switchToCall(CallInfo c) async {
    final state = AppScope.of(context);
    final calls = _calls;
    final nav = Navigator.of(context);
    await state.endTalk(send: false);
    nav.push(MaterialPageRoute<void>(builder: (_) => CallScreen(memberId: c.peerId, startCall: false)));
    try {
      await calls?.answer(c.id);
    } catch (_) {
      await calls?.hangUp();
    }
  }

  void _onCurrent() {
    // iPhoneの着信画面で「応答」したら、アプリの通話中画面を出す
    final c = _calls?.current.value;
    if (!CallKitBridge.supported || c == null || c.outgoing || !mounted) return;
    final state = AppScope.of(context);
    state.wakeUp();
    // トランシーバーのマイクが入ったままにならないように
    if (state.talking) state.endTalk(send: false);
    Navigator.of(context)
        .push(MaterialPageRoute<void>(builder: (_) => CallScreen(memberId: c.peerId, startCall: false)));
  }

  @override
  Widget build(BuildContext context) {
    final calls = _calls;
    return Stack(
      children: [
        widget.child,
        // 相手の声を鳴らす（見えない大きさ）
        if (calls != null)
          Positioned(
            left: 0,
            top: 0,
            width: 1,
            height: 1,
            child: IgnorePointer(child: RTCVideoView(calls.remoteRenderer)),
          ),
      ],
    );
  }
}
