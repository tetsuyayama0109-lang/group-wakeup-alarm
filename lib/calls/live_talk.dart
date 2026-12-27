import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';

import '../platform/web_audio.dart';
import 'ice_config.dart';
import 'peer_link.dart';
import 'voice_quality.dart';

/// リアルタイムのトランシーバー。
///
/// 話し始めると、アプリを開いている相手の端末と自動でつながり、
/// 話した声がその場で相手のスピーカーから流れる（片方向。相手のマイクは使わない）。
/// 相手が開いていなければつながらないので、そのときは録音で届ける（呼び出し側で送る）。
/// 接続の情報は Firestore の groups/{g}/live に置く。
class LiveTalk {
  LiveTalk(this._db, this.uid, this.groupId, {this.isBlocked}) {
    _incomingSub = _live
        .where('to', isEqualTo: uid)
        .where('status', isEqualTo: 'offer')
        .snapshots()
        .listen(_onIncoming, onError: (Object _) {});
  }

  final FirebaseFirestore _db;
  final String uid;
  final String groupId;
  final bool Function(String uid)? isBlocked;

  /// いま、リアルタイムで声を聞かせてくれている人。
  final speaking = ValueNotifier<String?>(null);

  /// 自分が話しているとき、リアルタイムでつながった相手。
  final connected = ValueNotifier<Set<String>>(const {});

  CollectionReference<Map<String, dynamic>> get _live => _db.collection('groups').doc(groupId).collection('live');

  StreamSubscription<dynamic>? _incomingSub;

  // ---- 話す側 ----

  MediaStream? _mic;
  final _out = <String, _Session>{};

  /// 話し始める。[to] の人たちに、それぞれつなぎにいく。
  Future<void> start(List<String> to) async {
    await stop();
    try {
      beginWebRecording();
      _mic = await navigator.mediaDevices.getUserMedia(clearMicConstraints);
    } catch (_) {
      return; // マイクが使えなければ、録音だけで届ける
    }
    for (final peer in to) {
      unawaited(_call(peer).catchError((Object _) {}));
    }
  }

  Future<void> _call(String peer) async {
    final mic = _mic;
    if (mic == null) return;
    final doc = _live.doc();
    final pc = await createPeerConnection(await IceConfig.get());
    void drop() => connected.value = {...connected.value}..remove(peer);
    late final _Session s;
    s = _Session(
      doc,
      PeerLink(
        pc: pc,
        uid: uid,
        peerId: peer,
        caller: true,
        twoWay: false,
        doc: doc,
        onLost: drop,
        onGiveUp: () {
          if (_out[peer] == s) _out.remove(peer);
          drop();
          s.end();
        },
      ),
    );
    if (_mic != mic) {
      await s.close(); // つなぐ準備の間に話し終えた
      return;
    }
    _out[peer] = s;
    for (final t in mic.getAudioTracks()) {
      await pc.addTrack(t, mic);
    }
    pc.onConnectionState = (st) {
      if (_out[peer] != s) return;
      if (st == RTCPeerConnectionState.RTCPeerConnectionStateConnected) {
        connected.value = {...connected.value, peer};
      }
      s.link.onState(st);
    };
    final offer = clearDescription(await pc.createOffer({'offerToReceiveAudio': false}));
    await pc.setLocalDescription(offer);
    await doc.set({
      'from': uid,
      'to': peer,
      'status': 'offer',
      'offer': {'type': offer.type, 'sdp': offer.sdp},
      'createdAt': FieldValue.serverTimestamp(),
    });
    s.subs.add(
      doc.snapshots().listen((snap) async {
        final answer = snap.data()?['answer'] as Map<String, dynamic>?;
        if (answer != null && (await pc.getRemoteDescription()) == null) {
          await pc.setRemoteDescription(RTCSessionDescription(answer['sdp'] as String?, answer['type'] as String?));
          s.link.ready();
        }
      }, onError: (Object _) {}),
    );
    s.link.listen();
  }

  /// 話し終えた。リアルタイムでつながっていた人を返す。
  /// 片づけの返事は待たない（通信が切れていると返ってこず、マイクが入ったままになるため）。
  Future<Set<String>> stop() async {
    final heard = connected.value;
    final sessions = _out.values.toList();
    _out.clear();
    connected.value = const {};
    final mic = _mic;
    _mic = null;
    for (final t in mic?.getTracks() ?? const <MediaStreamTrack>[]) {
      await t.stop();
    }
    for (final s in sessions) {
      unawaited(s.end());
    }
    await mic?.dispose();
    return heard;
  }

  // ---- 聞く側 ----

  final _in = <String, _Session>{};
  final _renderers = <String, RTCVideoRenderer>{};
  final _webAudio = <String, Object?>{};
  final _heardAt = <String, DateTime>{};

  /// 途中で回線が切れて、一部が聞こえていないかもしれない声。
  final _broken = <String>{};

  /// [from] の声を、少し前までリアルタイムで聞いていたか（録音を二重に流さないため）。
  bool heardLiveRecently(String from, {Duration within = const Duration(seconds: 90)}) {
    final at = _heardAt[from];
    return at != null && DateTime.now().difference(at) < within;
  }

  /// トランシーバーの声を受け取るか（設定でオフにできる）。オフなら呼びかけに出ない。
  bool _listening = true;

  void setListening(bool on) {
    _listening = on;
    if (on) return;
    // オフにしたら、いま流れている声も止める
    for (final e in _in.entries.toList()) {
      final from = e.value.from;
      _endIncoming(e.key, from);
    }
  }

  /// [from] からいま流れている声を止める（ブロックしたとき）。
  void dropFrom(String from) {
    for (final e in _in.entries.where((e) => e.value.from == from).toList()) {
      _endIncoming(e.key, from);
    }
  }

  void _onIncoming(QuerySnapshot<Map<String, dynamic>> snap) {
    if (!_listening) return;
    final now = DateTime.now();
    for (final d in snap.docs) {
      if (_in.containsKey(d.id)) continue;
      final at = (d.data()['createdAt'] as Timestamp?)?.toDate() ?? now;
      if (now.difference(at) > const Duration(seconds: 20)) continue;
      final from = d.data()['from'] as String?;
      if (from != null && (isBlocked?.call(from) ?? false)) continue;
      unawaited(_answer(d).catchError((Object _) {}));
    }
  }

  Future<void> _answer(QueryDocumentSnapshot<Map<String, dynamic>> d) async {
    final from = d['from'] as String;
    final pc = await createPeerConnection(await IceConfig.get());
    final s = _Session(
      d.reference,
      PeerLink(
        pc: pc,
        uid: uid,
        peerId: from,
        caller: false,
        twoWay: false,
        doc: d.reference,
        onLost: () {
          // 聞こえなかったところがあるので、あとから届く録音も流す
          _broken.add(d.id);
          _heardAt.remove(from);
        },
        onGiveUp: () => _endIncoming(d.id, from),
      ),
      from: from,
    );
    _in[d.id] = s;
    // 聞くだけ（自分のマイクは使わない）
    await pc.addTransceiver(
      kind: RTCRtpMediaType.RTCRtpMediaTypeAudio,
      init: RTCRtpTransceiverInit(direction: TransceiverDirection.RecvOnly),
    );
    // ブラウザでは自前で流す（iPhoneのSafariの自動再生の制限に対応するため）
    RTCVideoRenderer? renderer;
    if (!kIsWeb) {
      renderer = RTCVideoRenderer();
      await renderer.initialize();
      _renderers[d.id] = renderer;
    }
    pc.onTrack = (e) {
      if (e.streams.isEmpty) return;
      if (kIsWeb) {
        if (!_webAudio.containsKey(d.id)) _webAudio[d.id] = playRemoteStream(e.streams.first);
      } else {
        renderer?.srcObject = e.streams.first;
      }
    };
    pc.onConnectionState = (st) {
      if (st == RTCPeerConnectionState.RTCPeerConnectionStateConnected) {
        speaking.value = from;
        _markHeard(d.id, from);
      } else if (st == RTCPeerConnectionState.RTCPeerConnectionStateClosed) {
        _endIncoming(d.id, from);
      }
      // 一瞬切れただけなら終わりにせず、つなぎ直す
      s.link.onState(st);
    };
    final offer = d['offer'] as Map<String, dynamic>;
    await pc.setRemoteDescription(RTCSessionDescription(offer['sdp'] as String?, offer['type'] as String?));
    s.link.ready();
    s.link.listen();
    final answer = clearDescription(await pc.createAnswer({'offerToReceiveAudio': true}));
    await pc.setLocalDescription(answer);
    await d.reference.update({
      'status': 'answered',
      'answer': {'type': answer.type, 'sdp': answer.sdp},
    });
    s.subs.add(
      d.reference.snapshots().listen((snap) {
        if (snap.data()?['status'] == 'ended') _endIncoming(d.id, from);
      }, onError: (Object _) {}),
    );
  }

  /// 実際に聞こえていたときだけ「リアルタイムで聞いた」と覚える。
  /// つながっても、音を鳴らせない状態（まだタップしていないiPhoneなど）なら聞こえていないので、
  /// あとから届く録音をちゃんと流す（以前は「つながった」だけで録音を流さず、声が消えていた）。
  void _markHeard(String id, String from) {
    if (_broken.contains(id)) return;
    if (kIsWeb && !remoteAudible(_webAudio[id])) return;
    _heardAt[from] = DateTime.now();
  }

  void _endIncoming(String id, String from) {
    final s = _in.remove(id);
    if (s == null) return;
    if (speaking.value == from) {
      _markHeard(id, from);
      speaking.value = null;
    }
    _broken.remove(id);
    s.close();
    stopRemoteStream(_webAudio.remove(id));
    final r = _renderers.remove(id);
    if (r != null) {
      r.srcObject = null;
      r.dispose();
    }
  }


  Future<void> dispose() async {
    await _incomingSub?.cancel();
    await stop();
    for (final e in _in.entries.toList()) {
      _endIncoming(e.key, '');
    }
  }
}

class _Session {
  _Session(this.doc, this.link, {this.from = ''});
  final DocumentReference<Map<String, dynamic>> doc;
  final PeerLink link;

  /// 聞く側のとき：話している人。
  final String from;
  final subs = <StreamSubscription<dynamic>>[];

  /// 話し終えたことを伝えてから閉じる。通信が切れていたら、2秒であきらめて閉じる（伝言は戻ったときに届く）。
  Future<void> end() async {
    await doc.update({'status': 'ended'}).timeout(const Duration(seconds: 2)).catchError((Object _) {});
    await close();
  }

  Future<void> close() async {
    for (final s in subs) {
      await s.cancel();
    }
    await link.close();
  }
}
