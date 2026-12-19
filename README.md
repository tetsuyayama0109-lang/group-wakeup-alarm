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

データは `lib/state/app_state.dart` の仮データで、録音・通知・通話はまだ実装していない。

## 構成

```
lib/
  main.dart            アプリの入口
  theme.dart           配色とテーマ
  state/               データの形（models.dart）と状態（app_state.dart）
  screens/             画面ごとのファイル
  widgets/common.dart  共通の部品
test/widget_test.dart  状態と画面のテスト
```

## 動かし方

```
flutter pub get
flutter test
flutter run
```

## 次にやること

1. Firebase（ログイン、グループとステータスの同期、音声ファイル保存、プッシュ通知）
2. 録音と再生（マイク権限）
3. Android：正確なアラーム（USE_EXACT_ALARM）と全画面通知で、届いた声をアラームとして鳴らす
4. iPhone：AlarmKit（iOS 26以上）で声を鳴らせるか実機検証
5. 通話：Android は自前の着信画面、iPhone は Push to Talk 方式を検証
