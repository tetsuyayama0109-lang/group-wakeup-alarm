import 'dart:async';

/// 電話・トランシーバーの回線が切れたときの「待つ・つなぎ直す・あきらめる」を決める。
///
/// Wi-Fi とモバイル通信が切りかわると、声の通り道がいったん切れる。すぐに終わりにせず、
/// 少し待っても戻らなければ [onRetry] でつなぎ直し、[giveUpAfter] たっても戻らなければ [onGiveUp]。
class ReconnectGuard {
  ReconnectGuard({
    required this.onLost,
    required this.onRetry,
    required this.onGiveUp,
    this.grace = const Duration(seconds: 2),
    this.retryEvery = const Duration(seconds: 7),
    this.giveUpAfter = const Duration(seconds: 30),
  });

  /// 一瞬のとぎれではなく、本当に切れていた。
  final void Function() onLost;
  final void Function() onRetry;
  final void Function() onGiveUp;
  final Duration grace;
  final Duration retryEvery;
  final Duration giveUpAfter;

  Timer? _grace;
  Timer? _retry;
  Timer? _giveUp;
  bool _done = false;

  /// 声の通り道が切れた。何度呼ばれても、最初の1回だけ数え始める。
  void lost() {
    if (_done || _giveUp != null) return;
    _giveUp = Timer(giveUpAfter, () {
      dispose();
      onGiveUp();
    });
    _grace = Timer(grace, () {
      onLost();
      if (_done) return;
      _retry = Timer.periodic(retryEvery, (_) => onRetry());
      onRetry();
    });
  }

  /// つながった（戻った）。
  void connected() => _stop();

  void _stop() {
    _grace?.cancel();
    _retry?.cancel();
    _giveUp?.cancel();
    _grace = _retry = _giveUp = null;
  }

  void dispose() {
    _done = true;
    _stop();
  }
}

/// 相手から届いた「つなぐための情報」を、使える順番になるまで預かる。
///
/// 情報は、相手の説明書き（offer / answer）を受け取る前に届くことがある。
/// そのまま使うと失敗して捨てられ、つながらない原因になるので、[open] されるまで取っておく。
class CandidateInbox<T> {
  int _open = -1;
  final _held = <(int, T)>[];

  /// 今すぐ使えるなら true。まだなら預かり、古い回のものなら捨てる。
  bool add(int round, T item) {
    if (round == _open) return true;
    if (round > _open) _held.add((round, item));
    return false;
  }

  /// [round] 回目の説明書きを受け取った。預かっていた分を返す。
  List<T> open(int round) {
    _open = round;
    final ready = [
      for (final (r, item) in _held)
        if (r == round) item,
    ];
    _held.removeWhere((h) => h.$1 <= round);
    return ready;
  }
}
