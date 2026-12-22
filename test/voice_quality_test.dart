import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:group_wakeup/audio/voice_io.dart';
import 'package:group_wakeup/calls/voice_quality.dart';

void main() {
  test('トランシーバーの声の形式に、とぎれにくく、はっきりする希望を書き足す', () {
    const sdp = 'v=0\r\n'
        'm=audio 9 UDP/TLS/RTP/SAVPF 111 0\r\n'
        'a=rtpmap:111 opus/48000/2\r\n'
        'a=fmtp:111 minptime=10;useinbandfec=0\r\n'
        'a=rtpmap:0 PCMU/8000\r\n';
    final out = tuneOpus(sdp);
    final line = out.split('\r\n').firstWhere((l) => l.startsWith('a=fmtp:111'));
    expect(line, contains('minptime=10'));
    expect(line, contains('useinbandfec=1'));
    expect(line, isNot(contains('useinbandfec=0')));
    expect(line, contains('maxaveragebitrate=40000'));
    expect(line, contains('usedtx=0'));
    expect(out, contains('a=rtpmap:0 PCMU/8000'), reason: 'ほかの行はそのまま');
    expect(out.endsWith('\r\n'), isTrue);
  });

  test('希望の行がなければ、形式の行のすぐ下に足す。Opusがなければ何もしない', () {
    const sdp = 'v=0\na=rtpmap:109 OPUS/48000/2\na=sendrecv\n';
    final lines = tuneOpus(sdp).split('\n');
    final at = lines.indexOf('a=rtpmap:109 OPUS/48000/2');
    expect(lines[at + 1], startsWith('a=fmtp:109 useinbandfec=1'));
    const noOpus = 'v=0\na=rtpmap:0 PCMU/8000\n';
    expect(tuneOpus(noOpus), noOpus);
  });

  test('小さく録れた声は聞きやすい大きさまで上げ、大きい声・無音はそのまま', () {
    Uint8List pcm(List<int> v) => Int16List.fromList(v).buffer.asUint8List();
    List<int> read(Uint8List b) => Int16List.sublistView(Uint8List.fromList(b)).toList();

    expect(read(louderVoice(pcm([1000, -2000, 500]))), [4000, -8000, 2000], reason: '4倍まで');
    expect(read(louderVoice(pcm([10000, -14500]))), [20000, -29000]);
    final loud = pcm([30000, -20000]);
    expect(louderVoice(loud), same(loud));
    final quiet = pcm([100, -200]);
    expect(louderVoice(quiet), same(quiet), reason: 'ほぼ無音の雑音は大きくしない');
    expect(louderVoice(Uint8List(0)), isEmpty);
  });
}
