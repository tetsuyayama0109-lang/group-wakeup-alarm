import 'dart:async';
import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';

import '../platform/web_audio.dart';

/// 通話の段階。
enum CallPhase { idle, calling, ringing, connecting, connected, ended }

/// 進行中の通話。
class CallInfo {
  const CallInfo({required this.id, required this.peerId, required this.outgoing, this.uuid = ''});
  final String id;
  final String peerId;
  final bool outgoing;

  /// iPhoneの着信画面（CallKit）で使う通話ID。
  final String uuid;
}

/// CallKit が使う形の通話ID（UUID v4）。
String newCallUuid() {
  final r = Random.secure();
  final b = List<int>.generate(16, (_) => r.nextInt(256));
  b[6] = (b[6] & 0x0f) | 0x40;
  b[8] = (b[8] & 0x3f) | 0x80;
  final h = b.map((x) => x.toRadixString(16).padLeft(2, '0')).join();
  return '${h.substring(0, 8)}-${h.substring(8, 12)}-${h.substring(12, 16)}-${h.substring(16, 20)}-${h.substring(20)}';
}

/// 本物の音声通話（WebRTC）。呼び出しと接続の情報は Firestore の groups/{g}/calls に置く。
///
/// かける：[start] → 相手の端末が鳴る（iPhoneはロック中でも着信画面、Web版は開いている画面）
/// 受ける：[incoming] に入る → [answer] または [decline]
class CallService {
  CallService(this._db, this.uid, this.groupId) {
    _incomingSub = _calls
        .where('to', isEqualTo: uid)
        .where('status', isEqualTo: 'ringing')
        .snapshots()
        .listen(_onIncoming, onError: (Object _) {});
  }

  final FirebaseFirestore _db;
  final String uid;
  final String groupId;

  /// 自分あての呼び出し（まだ出ていないもの）。
  final incoming = ValueNotifier<CallInfo?>(null);

  /// 自分がいま参加している通話。
  final current = ValueNotifier<CallInfo?>(null);
  final phase = ValueNotifier<CallPhase>(CallPhase.idle);
  final muted = ValueNotifier<bool>(false);

  /// 相手の声を鳴らすためのもの（画面には出さない）。
  final remoteRenderer = RTCVideoRenderer();
  Object? _webAudio;
  bool _rendererReady = false;

  RTCPeerConnection? _pc;
  MediaStream? _local;
  StreamSubscription<dynamic>? _incomingSub;
  StreamSubscription<dynamic>? _callSub;
  StreamSubscription<dynamic>? _candSub;
  Timer? _noAnswer;

  CollectionReference<Map<String, dynamic>> get _calls => _db.collection('groups').doc(groupId).collection('calls');

  static const _config = {
    'iceServers': [
      {
        'urls': ['stun:stun.l.google.com:19302', 'stun:stun1.l.google.com:19302'],
      },
    ],
  };

  void _onIncoming(QuerySnapshot<Map<String, dynamic>> snap) {
    final now = DateTime.now();
    for (final d in snap.docs) {
      final at = (d.data()['createdAt'] as Timestamp?)?.toDate() ?? now;
      // 1分より前の呼び出しは、もう鳴らさない
      if (now.difference(at) > const Duration(minutes: 1)) continue;
      if (current.value?.id == d.id) continue;
      incoming.value = CallInfo(
        id: d.id,
        peerId: d['from'] as String,
        outgoing: false,
        uuid: d.data()['uuid'] as String? ?? '',
      );
      return;
    }
    incoming.value = null;
  }

  Future<void> _ensureRenderer() async {
    if (_rendererReady) return;
    await remoteRenderer.initialize();
    _rendererReady = true;
  }

  Future<RTCPeerConnection> _open(String callId, {required bool caller}) async {
    await _ensureRenderer();
    beginWebRecording();
    _local = await navigator.mediaDevices.getUserMedia({'audio': true, 'video': false});
    final pc = await createPeerConnection(_config);
    _pc = pc;
    for (final t in _local!.getAudioTracks()) {
      await pc.addTrack(t, _local!);
    }
    pc.onTrack = (e) {
      if (e.streams.isEmpty) return;
      if (kIsWeb) {
        // ブラウザでは自前で流す（iPhoneのSafariの自動再生の制限に対応するため）
        _webAudio ??= playRemoteStream(e.streams.first);
      } else {
        remoteRenderer.srcObject = e.streams.first;
      }
    };
    pc.onConnectionState = (s) {
      if (s == RTCPeerConnectionState.RTCPeerConnectionStateConnected) {
        phase.value = CallPhase.connected;
      } else if (s == RTCPeerConnectionState.RTCPeerConnectionStateFailed ||
          s == RTCPeerConnectionState.RTCPeerConnectionStateDisconnected) {
        hangUp();
      }
    };
    final doc = _calls.doc(callId);
    final mine = doc.collection(caller ? 'callerCandidates' : 'calleeCandidates');
    pc.onIceCandidate = (c) {
      if (c.candidate == null) return;
      mine.add({'candidate': c.candidate, 'sdpMid': c.sdpMid, 'sdpMLineIndex': c.sdpMLineIndex, 'from': uid});
    };
    _candSub = doc.collection(caller ? 'calleeCandidates' : 'callerCandidates').snapshots().listen((s) {
      for (final ch in s.docChanges) {
        if (ch.type != DocumentChangeType.added) continue;
        final d = ch.doc.data()!;
        pc.addCandidate(RTCIceCandidate(d['candidate'] as String?, d['sdpMid'] as String?, d['sdpMLineIndex'] as int?));
      }
    });
    return pc;
  }

  /// 電話をかける。相手が1分出なければ終わる。
  Future<void> start(String toUid) async {
    if (current.value != null) return;
    final doc = _calls.doc();
    final uuid = newCallUuid();
    current.value = CallInfo(id: doc.id, peerId: toUid, outgoing: true, uuid: uuid);
    phase.value = CallPhase.calling;
    try {
      final pc = await _open(doc.id, caller: true);
      final offer = await pc.createOffer({'offerToReceiveAudio': true});
      await pc.setLocalDescription(offer);
      await doc.set({
        'from': uid,
        'to': toUid,
        'status': 'ringing',
        'uuid': uuid,
        'offer': {'type': offer.type, 'sdp': offer.sdp},
        'createdAt': FieldValue.serverTimestamp(),
      });
      phase.value = CallPhase.ringing;
      _callSub = doc.snapshots().listen((s) async {
        final d = s.data();
        if (d == null) return;
        final answer = d['answer'] as Map<String, dynamic>?;
        if (answer != null && (await pc.getRemoteDescription()) == null) {
          _noAnswer?.cancel();
          phase.value = CallPhase.connecting;
          await pc.setRemoteDescription(RTCSessionDescription(answer['sdp'] as String?, answer['type'] as String?));
        }
        if (d['status'] == 'ended' || d['status'] == 'declined') await _close();
      });
      _noAnswer = Timer(const Duration(minutes: 1), () => hangUp(status: 'missed'));
    } catch (_) {
      await hangUp();
      rethrow;
    }
  }

  /// かかってきた電話に出る。
  Future<void> answer(String callId) async {
    final doc = _calls.doc(callId);
    final snap = await doc.get();
    final d = snap.data();
    if (d == null || d['status'] != 'ringing') return;
    incoming.value = null;
    current.value = CallInfo(
      id: callId,
      peerId: d['from'] as String,
      outgoing: false,
      uuid: d['uuid'] as String? ?? '',
    );
    phase.value = CallPhase.connecting;
    final pc = await _open(callId, caller: false);
    final offer = d['offer'] as Map<String, dynamic>;
    await pc.setRemoteDescription(RTCSessionDescription(offer['sdp'] as String?, offer['type'] as String?));
    final answer = await pc.createAnswer({'offerToReceiveAudio': true});
    await pc.setLocalDescription(answer);
    await doc.update({
      'status': 'answered',
      'answer': {'type': answer.type, 'sdp': answer.sdp},
    });
    _callSub = doc.snapshots().listen((s) {
      if (s.data()?['status'] == 'ended') _close();
    });
  }

  /// かかってきた電話を断る。
  Future<void> decline(String callId) async {
    if (incoming.value?.id == callId) incoming.value = null;
    await _calls.doc(callId).update({'status': 'declined'}).catchError((Object _) {});
  }

  /// 通話を終える（相手にも伝わる）。
  Future<void> hangUp({String status = 'ended'}) async {
    final c = current.value;
    if (c != null) await _calls.doc(c.id).update({'status': status}).catchError((Object _) {});
    await _close();
  }

  void toggleMute() {
    muted.value = !muted.value;
    for (final t in _local?.getAudioTracks() ?? const <MediaStreamTrack>[]) {
      t.enabled = !muted.value;
    }
  }

  Future<void> _close() async {
    _noAnswer?.cancel();
    await _callSub?.cancel();
    await _candSub?.cancel();
    _callSub = null;
    _candSub = null;
    for (final t in _local?.getTracks() ?? const <MediaStreamTrack>[]) {
      await t.stop();
    }
    await _local?.dispose();
    _local = null;
    endWebRecording();
    await _pc?.close();
    _pc = null;
    stopRemoteStream(_webAudio);
    _webAudio = null;
    if (_rendererReady) remoteRenderer.srcObject = null;
    muted.value = false;
    if (current.value != null) phase.value = CallPhase.ended;
    current.value = null;
  }

  Future<void> dispose() async {
    await _incomingSub?.cancel();
    await _close();
    if (_rendererReady) await remoteRenderer.dispose();
  }
}
