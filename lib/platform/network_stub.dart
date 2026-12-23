bool get isOnline => true;

/// つながったら true、切れたら false。
Stream<bool> get networkChanges => const Stream.empty();
