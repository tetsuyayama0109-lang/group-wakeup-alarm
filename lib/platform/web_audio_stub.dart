import 'dart:typed_data';

/// 音を鳴らせるようにする（タップの中で呼ぶ）。ブラウザ以外では何もしない。
void unlockWebAudio({bool inTap = true}) {}

/// 鳴らせる状態なら鳴らして true。ブラウザ以外では false（ほかの方法で鳴らす）。
/// [loop] なら止めるまでくり返す（アラーム）。
bool playWebAudio(Uint8List wav, {bool loop = false}) => false;

/// 次のタップで音の仕組みを作り直す（ブラウザだけ）。
void markWebAudioStale() {}

void stopWebAudio() {}

/// 鳴らせる状態を保つために、聞こえない音を一瞬流す。
void keepWebAudioAlive() {}

/// 鳴らせる状態か。
bool get webAudioReady => false;

void beginWebRecording() {}

void endWebRecording() {}

/// 相手のリアルタイムの声を流す（ブラウザだけ）。ブラウザ以外では null を返し、何もしない。
Object? playRemoteStream(Object stream) => null;

/// [playRemoteStream] で流し始めた声を止める。
void stopRemoteStream(Object? handle) {}

/// [playRemoteStream] で流し始めた声が、実際に聞こえる経路で流れているか。
bool remoteAudible(Object? handle) => false;
