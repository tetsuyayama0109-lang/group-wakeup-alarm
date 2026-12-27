import 'package:material_ui/material_ui.dart';

import '../theme.dart';

/// 利用規約とプライバシーポリシー。
class TermsScreen extends StatelessWidget {
  const TermsScreen({super.key});

  /// 公開前に、運営者の名前と問い合わせ先をここに入れる。
  static const contact = '（公開前に設定します）';

  static const _sections = <(String, List<String>)>[
    (
      '利用規約',
      [
        'WAKE（このアプリ）は、仲間どうしで起こし合うための目覚ましアプリです。',
        'いやな思いをしたときは、チャットやメンバーの「…」から、通報やブロックができます。',
        'ほかの人を傷つける投稿、個人情報の投稿、性的な内容、宣伝や勧誘、なりすましは禁止です。',
        '運営者は、ルールに反する投稿を削除したり、くり返す人の利用を止めたりすることがあります。',
        'Web版のアラームは、画面を開いたままにしているあいだだけ鳴ります。寝過ごしによる損害について、運営者は責任を負いません。大事な予定の日は、ほかの目覚ましも使ってください。',
        '内容は、必要に応じて変えることがあります。大きく変えるときは、アプリの中でお知らせします。',
      ],
    ),
    (
      'プライバシーポリシー',
      [
        '集める情報：表示名、アイコンに選んだ写真や絵、起きる時刻と起きた時刻、グループのチャット、録音した声、せかいの朝クラブへの投稿、ブロックや通報の記録、ログイン用の番号（名前やメールアドレスは不要です）。',
        '使い道：アプリの機能（起床状況の共有、声のアラーム、ランキングなど）と、ルール違反への対応のためだけに使います。広告には使わず、ほかの会社に売ることはありません。',
        '保存場所：Google の Firebase（東京のデータセンター）に保存します。',
        'だれが見られるか：グループの情報と声とアイコンは、同じグループのメンバーだけが見られます。せかいの朝クラブの投稿は、このアプリを使うだれでも見られます。',
        '消したいとき：グループの一覧のいちばん下の「アカウントを削除する」から、あなたのデータをすべて消せます。せかいの朝クラブの自分の投稿は、1つずつでも消せます。あなたが送った通報の内容は、だれが送ったかを消したうえで、対応のために残ります。',
      ],
    ),
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('利用規約とプライバシーポリシー', style: TextStyle(fontSize: 17))),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 32),
        children: [
          for (final (title, items) in _sections) ...[
            const SizedBox(height: 16),
            Text(title, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
            const SizedBox(height: 8),
            for (final t in items)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Text(t, style: const TextStyle(fontSize: 14, height: 1.7)),
              ),
          ],
          const SizedBox(height: 8),
          const Text('問い合わせ先：$contact', style: TextStyle(color: AppColors.muted, fontSize: 13)),
        ],
      ),
    );
  }
}
