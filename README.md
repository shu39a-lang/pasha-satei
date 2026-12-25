# パシャ査定 iOS 試作版 0.1

Apple向けSwiftUI試作版です。

## 現在できること
- カメラ撮影
- 写真ライブラリから選択
- 仮査定結果の表示
- 商品状態の切替
- 販売先・買取店候補の表示

## 次段階
- 商品画像認識API接続
- JAN/型番認識
- 実価格データ接続
- 店舗検索・位置情報
- アイコン/プライバシーポリシー
- App Store Connect署名・TestFlight

## Bundle ID
`com.shu39a.pashasatei`

## Codemagic
`codemagic.yaml` はまずシミュレータ向けにビルド確認する設定です。署名設定後にIPA/TestFlight用へ切り替えます。

## 料金(1週間無料 → 買い切り)
- ダウンロード無料 → 7日間無料 → その後は買い切り。App Store Connect で「非消耗型」の商品を2つ作る
  - `com.shu39a.pashasatei.trial7`(0円) / `com.shu39a.pashasatei.unlock`(700円)
- 無料体験の間、写真の判定は1日5回まで(`PurchaseStore.trialJudgesPerDay`)。購入した人には上限なし
- 有料アプリのころに買った人(最初のビルド番号が100000未満)は、そのままずっと使える
- TestFlightで商品がまだ読み込めないときは、料金の画面を出さずに試せる
- アプリ本体の値段は、審査に出す直前に0円へ変える
