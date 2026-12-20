import 'package:material_ui/material_ui.dart';

import '../state/models.dart';
import '../theme.dart';

/// iPhoneの時計アプリのように、時と分をくるくる回して選ぶシート。
/// 決定すると、0時からの分（例: 7:30 → 450）を返す。
Future<int?> showWakeTimePicker(BuildContext context, int initialMinute, {String title = '起きる時刻'}) {
  return showModalBottomSheet<int>(
    context: context,
    backgroundColor: const Color(0xFF0F1E23),
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(22))),
    builder: (context) => _TimeWheelSheet(initialMinute: initialMinute, title: title),
  );
}

class _TimeWheelSheet extends StatefulWidget {
  const _TimeWheelSheet({required this.initialMinute, required this.title});

  final int initialMinute;
  final String title;

  @override
  State<_TimeWheelSheet> createState() => _TimeWheelSheetState();
}

class _TimeWheelSheetState extends State<_TimeWheelSheet> {
  late int hour = widget.initialMinute ~/ 60;
  late int minute = widget.initialMinute % 60;
  late final hourCtl = FixedExtentScrollController(initialItem: hour);
  late final minuteCtl = FixedExtentScrollController(initialItem: minute);

  @override
  void dispose() {
    hourCtl.dispose();
    minuteCtl.dispose();
    super.dispose();
  }

  Widget _wheel(FixedExtentScrollController ctl, int count, ValueChanged<int> onChanged, String key) {
    return SizedBox(
      width: 90,
      child: ListWheelScrollView.useDelegate(
        key: ValueKey(key),
        controller: ctl,
        itemExtent: 48,
        diameterRatio: 1.4,
        physics: const FixedExtentScrollPhysics(),
        onSelectedItemChanged: (i) => setState(() => onChanged(i)),
        childDelegate: ListWheelChildBuilderDelegate(
          childCount: count,
          builder: (context, i) => Center(
            child: Text(
              i.toString().padLeft(2, '0'),
              style: const TextStyle(
                fontFamily: numberFont,
                fontFamilyFallback: numberFallback,
                fontSize: 34,
                color: AppColors.text,
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final value = hour * 60 + minute;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(widget.title, style: const TextStyle(color: AppColors.muted, fontSize: 14)),
            const SizedBox(height: 8),
            SizedBox(
              height: 200,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  Container(
                    height: 50,
                    decoration: BoxDecoration(
                      color: AppColors.accent.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      _wheel(hourCtl, 24, (v) => hour = v, 'wheel-hour'),
                      const Text(':', style: TextStyle(fontSize: 34, color: AppColors.text)),
                      _wheel(minuteCtl, 60, (v) => minute = v, 'wheel-minute'),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: () => Navigator.of(context).pop(value),
                child: Text('${formatMinute(value)} に設定する'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
