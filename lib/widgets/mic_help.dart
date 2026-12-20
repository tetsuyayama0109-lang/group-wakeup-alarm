import 'package:material_ui/material_ui.dart';

import '../theme.dart';

/// マイクが使えないときに、原因と直し方を出す。
Future<void> showMicHelp(BuildContext context) => showModalBottomSheet<void>(
  context: context,
  backgroundColor: AppColors.sheet,
  showDragHandle: true,
  isScrollControlled: true,
  builder: (sheet) => SafeArea(
    child: SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text('マイクが使えません', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
          const SizedBox(height: 6),
          const Text('次のどれかで直ることが多いです。', style: TextStyle(color: AppColors.muted, fontSize: 13)),
          const SizedBox(height: 14),
          for (final (title, body) in const [
            (
              '1. このページのマイクを「許可」にする（iPhone）',
              'Safariの住所欄の左にある「ぁあ」（または「□」のマーク）を押す →「Webサイトの設定」→「マイク」を「許可」にして、ページを再読み込みします。',
            ),
            ('2. Safari全体の設定を確かめる（iPhone）', '「設定」アプリ →「アプリ」→「Safari」→ 下の方の「マイク」を「確認」か「許可」にします。'),
            ('3. LINEなどのアプリの中で開いていないか', 'LINEやInstagramの中で開いたページでは、マイクが使えません。右下のメニューから「ブラウザで開く」を選んで、Safariで開き直してください。'),
            ('4. ほかのアプリがマイクを使っていないか', '電話中や、ほかのアプリで録音中だと使えません。終わってから、もう一度お試しください。'),
          ]) ...[
            Text(title, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
            const SizedBox(height: 4),
            Text(body, style: const TextStyle(color: AppColors.muted, fontSize: 13, height: 1.5)),
            const SizedBox(height: 12),
          ],
          FilledButton(onPressed: () => Navigator.of(sheet).pop(), child: const Text('わかった')),
        ],
      ),
    ),
  ),
);
