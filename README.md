# WAKE（グループで起こし合う目覚まし）

仲間と起こし合う目覚ましアプリ。Flutter で Web・iPhone・Android を1つのコードで作っている。

- 本番（Web版）：https://group-wakeup.web.app
- iPhone では Safari で開いて「ホーム画面に追加」すると、アプリのように使えて通知も届く。

## いまできること

- **グループ**：作る・招待コードで入る。複数のグループに入れて、開くと最初にグループの一覧が出る。
- **起きた！**：メンバーの起床状況（起きた／寝坊中／アラーム前）を共有。1回の朝は「起きる時刻の4時間前から」。
- **アラーム**：グループごとのスイッチ（オンにできるのは1つだけ）。「起きた！」か「あと5分」を押すまで鳴り続ける。
  - Android アプリは、画面が消えていてもアプリを閉じていても端末のアラームとして鳴る。
- **声を送る**：寝ている人に録音した声を送る。相手が聞いたかが、送った人のホームに出る。
- **トランシーバー**：押して話すと、グループのみんなに声が届く（リアルタイム、つながらないときは録音）。メンバーごとの電話もできる。
- **声の受け取り**：届いた声・トランシーバーを流すかどうかを、グループごとに切り替えられる。録音で届いた声は1人ずつ順番に流す。
- **チャット**：文字・本物の声・ひとことボタン。起きたことも自動で流れる。
- **ライブラリ**：録音をグループの目覚まし音にしたり、個人に送ったりする。
- **記録**：早起きランキング、カレンダー。
- **せかいの朝クラブ**：同じ時間帯に起きる世界の人とのオープンチャット（通報・ブロックあり）。
- **ご意見**：グループ一覧とホームの「ご意見・こまったことを送る」から、作った人に送れる。
- **ログイン**：匿名で始めて、Google とつなげられる。

## 構成

```
lib/
  main.dart            入口（--dart-define=DEMO=true でFirebaseなしの仮データ起動）
  state/               データの形と状態
  data/                Firestore とのやりとり
  screens/             画面
  widgets/             共通の部品
  audio/               録音・再生・アラーム・トランシーバー
  calls/               通話（WebRTC・CallKit）・つなぐ設定（ice_config.dart）
  platform/            Web専用の処理（通知・音・画面ロック防止）
  push/                プッシュ通知
android/  ios/         端末ごとの処理（Android のアラーム、iPhone の AlarmKit・トランシーバー）
functions/             Cloud Functions（通知）
scripts/               ルール反映・テスト用グループ片づけ
test/  test_rules/     アプリのテスト・Firestore ルールのテスト
firestore.rules        Firestore のセキュリティルール
```

## 動かし方

```
flutter pub get
flutter test                          # アプリのテスト
flutter run -d chrome                 # Web版を手元で
flutter run --dart-define=DEMO=true   # Firebaseなし・仮データ
cd test_rules && npm install && npm test   # ルールのテスト（Node.js と Java 21 が必要）
```

## 公開の仕組み

- プルリクエストを出すと、テストと、7日間使えるお試しURLが自動で作られる。iPhone・Android 向けにビルドできるかも確かめる。
- `main` に入ると、Web版の本番公開と `firestore.rules` の反映が自動で走る。

## 持ち主が Firebase の画面でできること

- **ご意見を読む**：Firebase コンソール →「Firestore Database」→ `feedback`。
- **トランシーバーの中継サーバー（TURN）を足す**：会社や学校の Wi-Fi など、直接つながらない回線のため。
  TURN サービスのアカウントを作り、Firestore に `config/ice` を作って次の形で入れる（アプリを作り直す必要はない）。
  鍵やパスワードは、このリポジトリには書かない。

  ```
  config/ice  { servers: [ { urls: ["turn:…"], username: "…", credential: "…" } ] }
  ```

## 次にやること

- 本物の iPhone アプリ（マナーモードでも鳴るアラーム、ロック中に届く声、本物の電話の着信）。Apple Developer 登録は最後。
- TURN サーバーを入れて、どの回線でもトランシーバーがつながるようにする。
