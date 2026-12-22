import 'package:material_ui/material_ui.dart';

import '../theme.dart';
import 'common.dart';

/// 「ご意見・こまったこと」を作った人に送るシートを開く。
/// [send] は送れたら null、送れなければ画面に出す一言を返す。
Future<void> showFeedbackSheet(BuildContext context, {required Future<String?> Function(String text) send}) =>
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.sheet,
      builder: (_) => _FeedbackSheet(send: send),
    );

/// 「ご意見・こまったことを送る」ボタン。
class FeedbackButton extends StatelessWidget {
  const FeedbackButton({super.key, required this.send});

  final Future<String?> Function(String text) send;

  @override
  Widget build(BuildContext context) => TextButton.icon(
    onPressed: () => showFeedbackSheet(context, send: send),
    icon: const Icon(Icons.chat_bubble_outline, size: 18),
    label: const Text('ご意見・こまったことを送る', style: TextStyle(fontFamily: 'NotoSansJP')),
  );
}

class _FeedbackSheet extends StatefulWidget {
  const _FeedbackSheet({required this.send});

  final Future<String?> Function(String text) send;

  @override
  State<_FeedbackSheet> createState() => _FeedbackSheetState();
}

class _FeedbackSheetState extends State<_FeedbackSheet> {
  final _text = TextEditingController();
  bool _sending = false;
  String? _error;

  static const maxLength = 1000;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final t = _text.text.trim();
    if (t.isEmpty || _sending) return;
    setState(() => _sending = true);
    final err = await widget.send(t);
    if (!mounted) return;
    if (err != null) {
      // 下の画面のお知らせはこのシートに隠れるので、シートの中に出す
      setState(() {
        _sending = false;
        _error = err;
      });
      return;
    }
    Navigator.of(context).pop();
    showToast(context, 'ありがとうございます！ 送りました');
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      // キーボードに隠れないように
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text('ご意見・こまったこと', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
              const SizedBox(height: 4),
              const Text(
                '使ってみて感じたこと、うまく動かなかったこと、ほしい機能など、なんでも教えてください。作った人だけが読みます。',
                style: TextStyle(color: AppColors.muted, fontSize: 13, height: 1.5),
              ),
              const SizedBox(height: 14),
              ListenableBuilder(
                listenable: _text,
                builder: (context, _) => TextField(
                  controller: _text,
                  autofocus: true,
                  minLines: 4,
                  maxLines: 8,
                  maxLength: maxLength,
                  decoration: const InputDecoration(hintText: '例：アラームの音が小さかった'),
                ),
              ),
              if (_error != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Text(_error!, style: const TextStyle(color: AppColors.danger, fontSize: 13)),
                ),
              const SizedBox(height: 8),
              ListenableBuilder(
                listenable: _text,
                builder: (context, _) => FilledButton(
                  onPressed: _text.text.trim().isEmpty || _sending ? null : _submit,
                  child: Text(_sending ? '送っています…' : '送る'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
