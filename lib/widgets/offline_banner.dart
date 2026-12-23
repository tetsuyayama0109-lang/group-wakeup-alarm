import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../platform/network.dart';
import '../theme.dart';

/// 通信が切れている間だけ、画面の上に知らせを出す。
class OfflineBanner extends StatefulWidget {
  const OfflineBanner({super.key, required this.child, this.changes, this.online});

  final Widget child;

  /// テスト用。ふだんは端末の状態を使う。
  final Stream<bool>? changes;
  final bool? online;

  @override
  State<OfflineBanner> createState() => _OfflineBannerState();
}

class _OfflineBannerState extends State<OfflineBanner> {
  late bool _online = widget.online ?? isOnline;
  StreamSubscription<bool>? _sub;

  @override
  void initState() {
    super.initState();
    _sub = (widget.changes ?? networkChanges).listen((on) => setState(() => _online = on));
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        // 出し入れしても下の画面を作り直さないよう、場所はいつも取っておく
        if (_online)
          const SizedBox.shrink()
        else
          Material(
            color: AppColors.card,
            child: SafeArea(
              bottom: false,
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                child: const Text(
                  '通信が切れています。つながると自動で戻ります',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: AppColors.late, fontSize: 13, fontWeight: FontWeight.w700),
                ),
              ),
            ),
          ),
        Expanded(child: widget.child),
      ],
    );
  }
}
