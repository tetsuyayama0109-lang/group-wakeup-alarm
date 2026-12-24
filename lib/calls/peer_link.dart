import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';

import 'reconnect.dart';
import 'voice_quality.dart';

/// 電話・トランシーバーの1本のつながり。つなぐための情報をやりとりし、回線が変わったらつなぎ直す。
///
/// 最初の説明書き（offer / answer）は、呼び出しの記録そのものに置く（呼び出し側の担当）。
/// つなぎ直すときの説明書きは、[callerCandidates / calleeCandidates] に回数（no）を付けて足していく。
class PeerLink {
  PeerLink({
    required this.pc,
    required this.uid,
    required this.peerId,
    required this.caller,
    required this.twoWay,
    required DocumentReference<Map<String, dynamic>> doc,
    required void Function() onLost,
    required void Function() onGiveUp,
  }) : _mine = doc.collection(caller ? 'callerCandidates' : 'calleeCandidates'),
       _theirs = doc.collection(caller ? 'calleeCandidates' : 'callerCandidates') {
    _guard = ReconnectGuard(onLost: onLost, onRetry: _retry, onGiveUp: onGiveUp);
    pc.onIceCandidate = (c) {
      if (c.candidate == null || _closed) return;
      _post({'candidate': c.candidate, 'sdpMid': c.sdpMid, 'sdpMLineIndex': c.sdpMLineIndex, 'no': _no});
    };
  }

  final RTCPeerConnection pc;
  final String uid;
  final String peerId;

  /// 呼び出した側か。つなぎ直しは、いつもこちらから始める（両方から始めてぶつからないように）。
  final bool caller;

  /// お互いに話すか（電話）。トランシーバーは片方向。
  final bool twoWay;

  final CollectionReference<Map<String, dynamic>> _mine;
  final CollectionReference<Map<String, dynamic>> _theirs;
  late final ReconnectGuard _guard;
  final _inbox = CandidateInbox<RTCIceCandidate>();
  StreamSubscription<dynamic>? _sub;

  /// 何回目のつなぎ直しか（最初は0）。
  int _no = 0;
  bool _closed = false;

  /// 説明書きは1つずつ順番に処理する。
  Future<void> _work = Future.value();

  /// 相手からの情報を受け取り始める。呼び出しの記録を作ったあとに呼ぶ。
  void listen() {
    _sub = _theirs.snapshots().listen((snap) {
      for (final ch in snap.docChanges) {
        if (ch.type != DocumentChangeType.added) continue;
        final d = ch.doc.data()!;
        // グループのほかの人が書いたものは使わない（書いた人の名前はサーバーの決まりで保証される）
        if (d['from'] != peerId) continue;
        final no = (d['no'] as num?)?.toInt() ?? 0;
        final sdp = d['sdp'] as String?;
        if (sdp != null) {
          _queue(() => _onDescription(no, d['type'] as String?, sdp));
        } else {
          final c = RTCIceCandidate(d['candidate'] as String?, d['sdpMid'] as String?, d['sdpMLineIndex'] as int?);
          if (_inbox.add(no, c)) _use(c);
        }
      }
    }, onError: (Object _) {});
  }

  /// 最初の説明書きを受け取り終えた。
  void ready() => _inbox.open(0).forEach(_use);

  /// つながり具合が変わった。
  void onState(RTCPeerConnectionState s) {
    if (_closed) return;
    if (s == RTCPeerConnectionState.RTCPeerConnectionStateConnected) {
      _guard.connected();
    } else if (s == RTCPeerConnectionState.RTCPeerConnectionStateDisconnected ||
        s == RTCPeerConnectionState.RTCPeerConnectionStateFailed) {
      _guard.lost();
    }
  }

  void _retry() {
    if (!caller) return; // 受けた側は、相手からのつなぎ直しを待つ
    _queue(() async {
      _no++;
      await pc.restartIce();
      final offer = clearDescription(await pc.createOffer({'offerToReceiveAudio': twoWay}));
      await pc.setLocalDescription(offer);
      _post({'type': offer.type, 'sdp': offer.sdp, 'no': _no});
    });
  }

  Future<void> _onDescription(int no, String? type, String sdp) async {
    if (caller) {
      // 前の回への返事が遅れて届いたら使わない
      if (type != 'answer' || no != _no) return;
      await pc.setRemoteDescription(RTCSessionDescription(sdp, type));
      _inbox.open(no).forEach(_use);
    } else {
      if (type != 'offer' || no <= _no) return;
      _no = no;
      await pc.setRemoteDescription(RTCSessionDescription(sdp, type));
      _inbox.open(no).forEach(_use);
      final answer = clearDescription(await pc.createAnswer({'offerToReceiveAudio': true}));
      await pc.setLocalDescription(answer);
      _post({'type': answer.type, 'sdp': answer.sdp, 'no': no});
    }
  }

  void _queue(Future<void> Function() job) {
    _work = _work.then((_) async {
      if (!_closed) await job();
    }).catchError((Object _) {}); // 失敗しても、次のつなぎ直しに任せる
  }

  void _use(RTCIceCandidate c) {
    if (!_closed) pc.addCandidate(c).catchError((Object _) {});
  }

  /// 書き込みの返事は待たない（回線が切れている間は返ってこない。戻ったら自動で送られる）。
  void _post(Map<String, dynamic> d) => _mine.add({...d, 'from': uid}).then((_) {}, onError: (Object _) {});

  Future<void> close() async {
    _closed = true;
    _guard.dispose();
    await _sub?.cancel();
    await pc.close();
  }
}

/// 声の音質の希望を書き足した説明書きにする。
RTCSessionDescription clearDescription(RTCSessionDescription d) =>
    RTCSessionDescription(d.sdp == null ? null : tuneOpus(d.sdp!), d.type);
