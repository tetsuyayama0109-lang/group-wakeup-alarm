/// トランシーバー・電話の声をきれいにする設定。

/// マイク：こだま消し・雑音消し・音量の自動調整をオンにする。
const Map<String, dynamic> clearMicConstraints = {
  'audio': {
    'echoCancellation': true,
    'noiseSuppression': true,
    'autoGainControl': true,
    'channelCount': 1,
  },
  'video': false,
};

/// 声の形式（Opus）に、音質の希望を書き足す。
/// - useinbandfec=1：回線で少し欠けても、声がとぎれにくい
/// - maxaveragebitrate=40000：声がはっきり聞こえる量のデータで送ってもらう
/// - usedtx=0：話しはじめが欠けないように、静かなときも送り続ける
/// - stereo=0：声なのでモノラル
String tuneOpus(String sdp) {
  final nl = sdp.contains('\r\n') ? '\r\n' : '\n';
  final lines = sdp.split(nl);
  final rtpmap = RegExp(r'^a=rtpmap:(\d+) opus/48000', caseSensitive: false);
  final fmtp = RegExp(r'^a=fmtp:(\d+) ?(.*)$');
  final opus = lines.map((l) => rtpmap.firstMatch(l)?.group(1)).whereType<String>().toSet();
  if (opus.isEmpty) return sdp;

  final withFmtp = <String>{};
  final out = <String>[];
  for (final l in lines) {
    final m = fmtp.firstMatch(l);
    if (m != null && opus.contains(m.group(1))) {
      withFmtp.add(m.group(1)!);
      out.add('a=fmtp:${m.group(1)} ${_merge(m.group(2)!)}');
    } else {
      out.add(l);
    }
  }
  // 希望の行がなければ、形式の行のすぐ下に足す
  for (final pt in opus.difference(withFmtp)) {
    final at = out.indexWhere((l) => rtpmap.firstMatch(l)?.group(1) == pt);
    out.insert(at + 1, 'a=fmtp:$pt ${_merge('')}');
  }
  return out.join(nl);
}

const _want = {'useinbandfec': '1', 'usedtx': '0', 'stereo': '0', 'maxaveragebitrate': '40000'};

String _merge(String params) {
  final kv = <String, String>{};
  for (final p in params.split(';')) {
    final t = p.trim();
    if (t.isEmpty) continue;
    final i = t.indexOf('=');
    if (i < 0) {
      kv[t] = '';
    } else {
      kv[t.substring(0, i)] = t.substring(i + 1);
    }
  }
  kv.addAll(_want);
  return kv.entries.map((e) => e.value.isEmpty ? e.key : '${e.key}=${e.value}').join(';');
}
