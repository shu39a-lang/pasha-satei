# パシャ査定(iOS)

写真の商品を、使う人のAIアプリ(ChatGPT・Geminiなど)に見せ、答えを貼り戻して、どこで売ると得かを比べるアプリ。

## 仕組み
- サーバーもAIのAPIも使わない。アプリからの通信は、App Store の購入と地図(近くの買取店)だけ
- 質問文と答えの読み取りは `AIAnswer.swift`、送る・貼り付ける画面は `AskAICard.swift`
- 各フリマの手数料は `NetProfitCard.swift`
- 1.0 は Google Cloud のサーバーを使っている。1.1 が公開されるまで止めない

## Bundle ID
`com.shu39a.pashasatei`

## Codemagic
`codemagic.yaml` はまずシミュレータ向けにビルド確認する設定です。署名設定後にIPA/TestFlight用へ切り替えます。

## 料金(1週間無料 → 買い切り)
- ダウンロード無料 → 7日間無料 → その後は買い切り。App Store Connect で「非消耗型」の商品を2つ作る
  - `com.shu39a.pashasatei.trial7`(0円) / `com.shu39a.pashasatei.unlock`(700円)
- 有料アプリのころに買った人(最初のビルド番号が100000未満)は、そのままずっと使える
- TestFlightで商品がまだ読み込めないときは、料金の画面を出さずに試せる
- アプリ本体の値段は、審査に出す直前に0円へ変える
