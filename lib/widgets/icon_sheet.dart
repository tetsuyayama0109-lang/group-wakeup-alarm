import 'dart:typed_data';

import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../data/icon_photo.dart';
import '../state/app_state.dart';
import '../state/models.dart';
import '../theme.dart';
import 'common.dart';

/// 端末の写真から1枚選ぶ。やめたら null。
Future<Uint8List?> pickPhotoFromDevice() async {
  final file = await ImagePicker().pickImage(
    source: ImageSource.gallery,
    maxWidth: 1024,
    maxHeight: 1024,
    requestFullMetadata: false, // 撮った場所などの情報は受け取らない
  );
  return file?.readAsBytes();
}

/// 自分のアイコンを決めるシートを開く。
Future<void> showIconSheet(BuildContext context, {Future<Uint8List?> Function() pickPhoto = pickPhotoFromDevice}) {
  final state = AppScope.of(context);
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: AppColors.sheet,
    builder: (_) => _IconSheet(state: state, pickPhoto: pickPhoto),
  );
}

class _IconSheet extends StatefulWidget {
  const _IconSheet({required this.state, required this.pickPhoto});

  final AppState state;
  final Future<Uint8List?> Function() pickPhoto;

  @override
  State<_IconSheet> createState() => _IconSheetState();
}

class _IconSheetState extends State<_IconSheet> {
  late MemberIcon? _icon = widget.state.me.icon;
  late int _color = _icon?.color ?? 0;
  bool _loading = false;
  bool _saving = false;
  String? _error;

  Future<void> _photo() async {
    setState(() => _error = null);
    MemberIcon? picked;
    String? error;
    try {
      final bytes = await widget.pickPhoto();
      if (bytes == null || !mounted) return;
      // 選んでいる間は止めない（古いiPhoneは、選ばずに閉じても知らせてくれない）
      setState(() => _loading = true);
      picked = MemberIcon(photo: await squareJpeg(bytes));
    } catch (_) {
      error = 'この写真は使えませんでした。別の写真を選んでください';
    }
    if (!mounted) return;
    setState(() {
      _loading = false;
      _error = error;
      if (picked != null) _icon = picked;
    });
  }

  Future<void> _save() async {
    setState(() {
      _saving = true;
      _error = null;
    });
    final error = await widget.state.setMyIcon(_icon);
    if (!mounted) return;
    if (error != null) {
      setState(() {
        _saving = false;
        _error = error;
      });
      return;
    }
    Navigator.of(context).pop();
    showToast(context, 'アイコンを変えました');
  }

  @override
  Widget build(BuildContext context) {
    final icon = _icon;
    final busy = _loading || _saving;
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text('あなたのアイコン', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
            const SizedBox(height: 4),
            const Text('入っているグループのみんなに見えます', style: TextStyle(color: AppColors.muted, fontSize: 13)),
            const SizedBox(height: 16),
            Center(child: Avatar(widget.state.me.initial, icon: icon, size: 96)),
            const SizedBox(height: 16),
            OutlinedButton.icon(
              onPressed: busy ? null : _photo,
              icon: const Icon(Icons.photo_library_outlined, size: 20),
              label: Text(_loading ? '読み込んでいます…' : '写真を選ぶ'),
            ),
            const SizedBox(height: 16),
            const Text('絵から選ぶ', style: TextStyle(fontWeight: FontWeight.w700)),
            const SizedBox(height: 8),
            Wrap(
              alignment: WrapAlignment.center,
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final MapEntry(key: name, value: symbol) in iconSymbols.entries)
                  Semantics(
                    button: true,
                    selected: icon?.symbol == name,
                    label: symbol.label,
                    child: InkWell(
                      key: ValueKey('symbol-$name'),
                      customBorder: const CircleBorder(),
                      onTap: busy ? null : () => setState(() => _icon = MemberIcon(symbol: name, color: _color)),
                      child: CircleAvatar(
                        radius: 24,
                        backgroundColor: icon?.symbol == name ? coverColors[_color] : AppColors.avatar,
                        child: Icon(symbol.icon, color: AppColors.text, size: 24),
                      ),
                    ),
                  ),
              ],
            ),
            if (icon?.symbol != null) ...[
              const SizedBox(height: 16),
              const Text('色', style: TextStyle(fontWeight: FontWeight.w700)),
              const SizedBox(height: 8),
              Wrap(
                alignment: WrapAlignment.center,
                children: [
                  for (var i = 0; i < coverColors.length; i++)
                    Semantics(
                      button: true,
                      selected: i == _color,
                      label: '色${i + 1}',
                      child: InkWell(
                        key: ValueKey('color-$i'),
                        customBorder: const CircleBorder(),
                        onTap: busy
                            ? null
                            : () => setState(() {
                                _color = i;
                                _icon = MemberIcon(symbol: _icon?.symbol, color: i);
                              }),
                        child: Padding(
                          padding: const EdgeInsets.all(4),
                          child: Container(
                            width: 33,
                            height: 33,
                            decoration: BoxDecoration(
                              color: coverColors[i],
                              shape: BoxShape.circle,
                              border: i == _color ? Border.all(color: AppColors.text, width: 3) : null,
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ],
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Text(_error!, style: const TextStyle(color: AppColors.late, fontSize: 13)),
              ),
            const SizedBox(height: 16),
            FilledButton(onPressed: busy ? null : _save, child: Text(_saving ? '保存しています…' : 'これにする')),
            if (icon != null)
              TextButton(
                onPressed: busy ? null : () => setState(() => _icon = null),
                child: const Text('文字のアイコンに戻す', style: TextStyle(fontFamily: 'NotoSansJP')),
              ),
          ],
        ),
      ),
    );
  }
}
