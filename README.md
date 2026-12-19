# グループ目覚まし（group_wakeup）

グループで起こし合う目覚ましアプリ。Flutter で iPhone / Android 両対応、まず Android で検証する。

## いまできること（仮データ）

- ホーム：メンバーの起床状況（起きた／まだ寝てる／アラーム前）
- 寝ている人に声を送る（新しく録音／ライブラリから）、電話で起こす
- 録音ライブラリ：グループの目覚まし音に設定、個人に送る
- アラーム画面、出る前から声が聞こえる着信画面（受け手側のデモ）
- 記録：早起きランキング、カレンダー
- せかいの朝クラブ：世界の同じ時間帯の人からの声（通報・ブロック付き）
- グループチャット

ログイン（匿名）、グループの作成と招待コードでの参加、起床ステータス、チャットはFirestoreで同期する。
録音ライブラリ、せかいの朝クラブ、過去の記録はまだ端末内の仮データ。録音・通知・通話の本物の処理は未実装。

## 構成

```
lib/
  main.dart            アプリの入口
  theme.dart           配色とテーマ
  state/               データの形（models.dart）と状態（app_state.dart）
  data/                サーバーとのやりとり（Firestore）
  screens/             画面ごとのファイル
  widgets/common.dart  共通の部品
test/                 状態・同期・画面のテスト
test_rules/           Firestoreルールのテスト
firestore.rules       Firestoreのセキュリティルール
```

## 動かし方

```
flutter pub get
flutter test                      # アプリのテスト
flutter run                       # Firebaseにつないで起動（Android）
flutter run --dart-define=DEMO=true   # Firebaseなし、仮データで起動
```

Firebaseの設定は `android/app/google-services.json`（プロジェクト group-wakeup）。

## Firestoreのセキュリティルール

`firestore.rules` を Firebase コンソールの「Firestore Database」→「ルール」に貼り付けて「公開」する。
ルールのテストはエミュレータで動かす（Node.js と Java 21 が必要）：

```
cd test_rules
npm install
npm test
```

## 次にやること

1. 録音と再生（マイク権限）、声ファイルの保存（Cloud Storage、Blazeプランが必要）
2. プッシュ通知（Cloud Messaging）
3. Android：正確なアラーム（USE_EXACT_ALARM）と全画面通知で、届いた声をアラームとして鳴らす
4. iPhone：AlarmKit（iOS 26以上）で声を鳴らせるか実機検証
5. 通話：Android は自前の着信画面、iPhone は Push to Talk 方式を検証
