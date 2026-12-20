import 'dart:typed_data';

/// 音を鳴らせるようにする（タップの中で呼ぶ）。ブラウザ以外では何もしない。
void unlockWebAudio() {}

/// 鳴らせる状態なら鳴らして true。ブラウザ以外では false（ほかの方法で鳴らす）。
bool playWebAudio(Uint8List wav) => false;

void stopWebAudio() {}

/// 鳴らせる状態を保つために、聞こえない音を一瞬流す。
void keepWebAudioAlive() {}

/// 鳴らせる状態か。
bool get webAudioReady => false;

void beginWebRecording() {}

void endWebRecording() {}
