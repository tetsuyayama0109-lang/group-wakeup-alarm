# CLAUDE.md — WAKE（グループで起こし合う目覚ましアプリ）

このファイルは、パソコンのClaude Codeでこのリポジトリを開いたときに最初に読む「引き継ぎメモ」です。
これまでの作業はクラウドのClaude Code（claude.ai のプロジェクト）で進めてきました。

> **このリポジトリは公開（public）です。** 鍵・パスワード・メールアドレス・個人情報は、コードにもこのファイルにも絶対に書かないこと。
> 秘密は GitHub の Secrets か Google Cloud の Secret Manager に置く。

## 持ち主について（作業の進め方）

- 持ち主は日本語で話す。返事も日本語で。プログラミングの専門家ではないので、操作をお願いするときは「どこを押す → 何を入れる」まで一歩ずつ丁寧に書く。
- 持ち主の機材：パソコンは **Windows**、試す電話は **iPhone**。
- **出来上がりの品質を強く求める。** 試していないものを「できました」と渡すと不満になる。報告の前に必ず本番URL（またはお試しURL）で自分で動かして確かめる。
- 本番に見本データ・偽データを出さない（空から始める）。
- 確認用に作ったテスト用グループ・メンバーは、確認が終わったら必ず片づける（下の「テスト用グループの片づけ」）。持ち主の本物のグループは消さない。
- 持ち主が「web」とだけ書いたら、本番URL（https://group-wakeup.web.app）を返す。

## アプリの構想

アプリ名は **WAKE**（表示名だけ。バンドルID・パッケージ名・URLは元のまま）。

- グループで起床状況を共有する（起きた／まだ寝てる／アラーム前）。グループ定員30人、複数グループに入れる。グループ共通の起床時刻あり。
- グループは抜けられる（だれでも）・削除できる（作った人＝`memberIds` の先頭だけ。抜けたら次に入った人）。残ったデータは Cloud Functions の `cleanupGroup` / `cleanupMember` が消す。
- 寝ている人に**声**を送る。アラーム時刻に鳴るのは自分で設定した目覚まし音で固定。鳴っている最中・スヌーズ中に届いた声は1回流してから目覚まし音に戻る。
- 録音ライブラリ：グループの標準目覚まし音に設定／個人に送る。
- **トランシーバー**（Push to Talk）：1回押すと流し続けるリアルタイム（WebRTC）、相手は「話し返す」で双方向。メンバーごとの「電話」ボタンは個人あてトランシーバー、シートから「通話にする」で普通の電話にもできる。
  - 「相手の操作なしに同時に話す」「出る前から声を流す」はiOSの決まりで不可、と持ち主に説明済み。
- 人のアイコン：ホームの自分の丸を押して、写真か絵（24種類×8色）を選ぶ。`groups/{id}/icons/{uid}`（同じグループの人だけ読める）と、次に入るグループ用に `users/{uid}.icon` に置く。写真は256pxのJPEG。せかいの朝クラブでは知らない人にも見えるので、アイコンは出さず名前の文字のまま。
- 記録：早起きランキング、カレンダー。
- **せかいの朝クラブ**：世界の同じ時間帯（5時台・6時台…）に起きる人の公開チャット（本物）。通報・ブロックあり。
- グループチャット（文字・声・ひとことボタン、起床イベントの自動投稿）。
- 届いた声・トランシーバー録音は24時間でアプリが自動削除。送った声は「ライブラリに保存する？」で選ぶ。
- ログイン：匿名で始めて、Googleとつなげられる。
- 通報・ブロック：チャットとホームのメンバーの「…」から。通報は `reports`（運営が Firebase の画面で読む）。ブロックは `users/{uid}.blocked`。声・個人あてトランシーバー・電話は `firestore.rules`、通知は `functions/` が止める。解除はグループの一覧の「ブロックした人」。
- アカウントの削除：グループの一覧のいちばん下。アプリは `deletionRequests/{uid}` を書くだけで、データとログインの登録は `functions/` の `deleteAccount` が消す。新しくデータを保存する場所を増やしたら、`deleteAccount` と `test_rules/functions.test.js` にも足す。
- デザイン：音楽アプリ風。黒い画面（#121212）に、枠のないリスト、丸いボタン、グループごとの色（名前で自動で決まる）。ホームの上はグループの色が黒へ溶ける。アクセントは緑 #35e06f。光・ぼかし・半透明のカードは使わない。Spotifyの緑・ロゴは使わない。かっこいい次世代感があって、わかりやすいこと。

## 技術構成

- **Flutter**（`lib/`）。iPhone・Android・Web を1つのコードで。Flutter 3.50.3（stable）。
- **Firebase** プロジェクト `group-wakeup`（Firestore は東京、Blaze プラン）。
  - 認証：匿名 + Google。
  - 声（30秒まで・WAV 16kHz、録音時にこだま・雑音消しと音量調整）は Cloud Storage を使わず **Firestore に Blob で保存**。
  - 通知：Cloud Functions（`functions/index.js`, Node 22）が Firestore の書き込みをきっかけに送る。Web の届け先は `users/{uid}.webTokens`。
  - セキュリティルール：`firestore.rules`（テストは `test_rules/`。PRで自動で動く `rules-test.yml`）。
- 主なフォルダ：
  ```
  lib/main.dart        入口（--dart-define=DEMO=true でFirebaseなしの仮データ起動）
  lib/state/           データの形と状態
  lib/data/            Firestoreとのやりとり
  lib/screens/         画面
  lib/audio/           録音・再生・アラーム・トランシーバー
  lib/calls/           通話（WebRTC・CallKit）
  lib/platform/        Web専用の処理（通知・音・画面ロック防止）
  lib/push/            プッシュ通知
  functions/           Cloud Functions（通知）
  scripts/             ルール反映・テスト用グループ片づけ
  test/  test_rules/   テスト
  ```

## 本番とお試し

- 本番Web版：**https://group-wakeup.web.app**
- iPhoneでは Safari で開いて「ホーム画面に追加」したWAKEから「通知をオンにする」で通知が届く。
- プルリクエストを出すと、7日間有効の**お試しURL**（`group-wakeup--pr…web.app`）が自動で作られ、PRにコメントされる。

## 公開の仕組み（GitHub Actions）

- `main` に入ると自動で：Web版のテスト・ビルド・本番公開（`deploy-web.yml`）と、`firestore.rules` の反映（`scripts/deploy-rules.mjs`）。
- `functions/` が `main` に入ると自動で：通知の関数を公開（`deploy-functions.yml`「通知の仕組みを公開」）。
- `ios-build.yml`：iPhone向けに署名なしでビルドできるかの確認（GitHubのMac）。
- 鍵は GitHub Secrets の `FIREBASE_SERVICE_ACCOUNT`（登録済み）。
- 作業の流れ：**mainに直接pushしない。ブランチを作ってプルリクエスト → お試しURLで確認 → マージ。** push・PR作成の前に持ち主に一言確認する。

### 持ち主との約束（PRとマージ）

- **PRは1日に1つ。マージは持ち主がその日の最後に1回だけ行う。**
  - その日の最初の作業で、最新の `main` から「その日の作業ブランチ」（例：`day/2026-12-21`）を作る。その日の変更はすべてこのブランチに積み重ねる。
  - **変更ができて確認が済んだら、Claudeのほうから「GitHubに送りますか？」と提案する。** 持ち主に言われるのを待たない。
    - その日1回目の送信：ブランチをpushして、その日のPRを作る（タイトル例：「12/21の変更」）。
    - 2回目以降：同じブランチにpushするだけ（同じPRに追加され、お試しURLも更新される）。PRの説明に、その日の変更の一覧を書き足していく。
- **一日の終わり**（持ち主が「今日は終わり」「マージする」などと言ったとき）に、その日のPRのリンク・その日の変更の一覧・お試しURLを案内し、お試しURLで確かめてからマージしてもらう。
  - マージすると本番の公開が自動で走る。公開が終わったら本番URLで動作を確かめる。
- マージが済んだら、手元を最新にするため `git checkout main` → `git pull` を行う（持ち主には「最新を取り込んで」と言ってもらえばClaudeが実行する）。次の日の作業は、また最新の `main` から新しい作業ブランチを作って始める。
- リポジトリを公開にしたのは、Actions の無料時間を使い切ったため（公開リポジトリは無料）。

## テスト用グループの片づけ

GitHub の「Actions」→「テスト用グループを片づける」→「Run workflow」で、消すグループの招待コード（カンマ区切り）を入れて実行する。
持ち主の本物のグループは `scripts/cleanup-test-groups.mjs` の `PROTECTED` で守られている。

## 手元での動かし方

```
flutter pub get
flutter test                          # アプリのテスト
flutter run -d chrome                 # Web版を手元で
flutter run --dart-define=DEMO=true   # Firebaseなし・仮データ
cd test_rules && npm install && npm test   # ルールのテスト（Node.js と Java 21 が必要）
npm run test:functions                # アカウント削除のテスト（test_rules の中で。先に functions で npm ci）
```

## つまずいた点（同じ失敗をしないために）

- PRを続けてマージすると公開が競合して古い版が勝った → ワークフローに `concurrency` を入れて解決済み。
- ルールの自動反映が `continue-on-error` で失敗を隠していた → Rules API を直接呼ぶ方式にして解決。ルールを変える機能は、本番で実際に保存できるか確かめる。
- ボタンの文字は `fontFamily` を指定しないとGoogleフォント待ちで「□」になる。Web版は `--no-web-resources-cdn` でビルドし、Noto Sans JP を同梱。
- Web版は、フォントを読み終えるまで画面が出ない。全部の字（圧縮しても約4.7MB）だと、遅い回線で開くまで数分かかった → 公開の直前に `scripts/subset-web-font.py` でよく使う字だけにする。無い字は Google のフォントから自動で読む。元のフォントはアプリ用にそのまま置いておく。
- iPhone Safari：音声セッションが `playback` だとマイクが使えない → 録音中だけ `play-and-record`。聞くだけのiPhoneは相手の声が小さい → 消音audio要素＋AudioContextで増幅。ホーム画面から開いたときに音が出ない問題も対策済み。
- Cloud Functions の初回公開は、権限（Eventarc）が行き渡るまで数分待って再実行が必要だった。
- Android の APK ビルドで Maven Central が 429 を返すことがある → 少し待って再試行。
- iPhoneアプリのトランシーバーは、端末の通知（Push to Talk）だけに任せると、通知が届かないとき開いていても声が流れない → 3秒待って来なければアプリが流す（`AppState._playTalk`）。同じ声を二重に流さないよう、先に流したほうが目印を付ける。
- 「声を送る」の声は、iPhoneアプリでは画面を消していても流れる（`notifyVoiceTalk`、合図は `v:` で始まる）。起きる時刻の8時間前から起きる時刻までは流さず通知だけ（`functions/quiet.js`）。
- トランシーバーは2人ともオンにすると会話になり（`AppState.talkPartner`）、電話に切り替えられる。会話していた相手のWeb版は着信画面なしでそのまま電話に移る（`canSwitchToCall`。自分のマイクがその人だけにオンのときに限る）。iPhoneアプリの相手には着信画面が出る。
- iPhoneアプリは、アプリの中身（Flutterのエンジン）を `AppDelegate` が起動時に用意し、画面は `SceneDelegate` があとから付ける。画面と一緒に作る標準の形だと、閉じている間の着信（VoIP）で部品がまだ無く、着信画面を出せないおそれがある。storyboard の画面は使っていない。
- iPhoneのロック画面の「話す」ボタン（Push to Talk）は、最後に届いた声が自分だけあてならその人、全員あてならグループに録音を送る（`AppState.onTransmit`）。届く相手の名前はiPhoneの画面に出す。
- Web版の通知は `/?g=グループID` で開き、そのグループにすぐ入る（電話の着信画面もすぐ出る）。Web版は、閉じている間に音を出したり電話に出たりはできない（ブラウザの決まり）。
- アラームと着信のバイブは `lib/audio/buzz.dart`。iPhoneのSafariはバイブに対応していない。
- Wi-Fi とモバイル通信が切りかわると、WebRTC の道が切れ、Firestore への書き込みの返事も返ってこない → 声の道は `lib/calls/peer_link.dart` が最大30秒つなぎ直す（説明書きは候補と同じ場所に `no` を付けて送る）。通話を終える・話し終えるなどの片づけでは、書き込みの返事を `await` で待たない。
- ルールの変更は `main` に入るまで本番に反映されない。お試しURLも本番のルールで動くので、ルールを足した機能（グループを抜けるなど）はマージ後に本番で確かめる。
- 直接つながらない回線用の TURN サーバーは未導入。アプリは Firestore の `config/ice` から読むようにしてあるので、持ち主がTURNのアカウントを作ったら、そこに入れるだけで使える（アカウント作成は持ち主に相談）。

## 残っている作業

1. **本物のiPhoneアプリ**（持ち主の希望）：画面が消えていてもマナーモードでも鳴るアラーム（AlarmKit, iOS 26+）、ロック中に声が届く、本物の電話の着信（CallKit + PushKit）。
   - **Apple Developer は登録済み。** 登録を求めない。
   - Appleの鍵が要る関数（`notifyTalk` / `notifyDirectTalk` / `notifyVoiceTalk` / `ringCall`）は、鍵があるときだけ公開。GitHub の Secrets に `APNS_KEY`（.p8 の中身）と `APNS_KEY_ID` を入れて「通知の仕組みを公開」を動かすと、鍵を Secret Manager に入れて公開する。鍵は Apple Developer の Keys で「Apple Push Notifications service (APNs)」を付けて作る（App Store Connect の API キーとは別のもの）。
   - Appleでログイン（`lib/auth/apple_auth.dart`）のボタンは、`AppleAuth.ready` を true にするまで本番に出ない（お試しURLにだけ出る）。Apple Developer と Firebase の設定が終わってから true にする。
     iPhoneアプリには出る（Services ID が要らないため）。Firebase の Apple はオンになっているが、Web版には Services ID・Team ID・鍵の登録がまだ要る（2027-01-02 に「Code flow is not enabled for Apple」と返るのを確認）。
   - iPhoneの Googleログインには、`Info.plist` の `CFBundleURLSchemes`（`app-` ＋ FirebaseのiOSアプリID）が要る。無いと、押した瞬間にアプリが落ちる。
   - 配布は TestFlight。GitHubのMacが割り当てられず進まなかったため、Codemagic（`codemagic.yaml`）で行う。先に画面で用意するものは、そのファイルの先頭に書いてある。
   - Appleでログインを出すときは、`deleteAccount` で Apple 側のつながりも取り消す（Appleの決まり）。
2. Android：端末のアラーム（`setAlarmClock`）・全画面通知・止めるまで鳴る音は作ってある（`android/app/src/main/kotlin`）。実機ではまだ確かめていない。
