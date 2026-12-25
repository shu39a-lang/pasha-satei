import Foundation

// AIの答えの読み取りの確認。GitHub Actions で動かす(アプリには入らない)
var failed = 0
func check(_ ok: Bool, _ name: String) {
    print(ok ? "OK  \(name)" : "NG  \(name)")
    if !ok { failed += 1 }
}

let plain = """
【パシャ査定の答え】
商品名: Apple iPhone 4S 16GB ブラック
ブランド: Apple
型番: A1387
種類: スマートフォン本体
確かさ: 98
メルカリ: 安め=2000 ふつう=3000 高め=5000
Yahoo!フリマ: 安め=1,800 ふつう=2,800 高め=4,500
楽天ラクマ: 不明
買取店: 安め=500 ふつう=1000 高め=1500
新品の値段: 不明
理由: 背面のA1387の文字
ほかの候補1: Apple iPhone 4
ほかの候補2: 不明
"""
let a = AIQuestion.parse(plain)
check(a?.name == "Apple iPhone 4S 16GB ブラック", "商品名")
check(a?.modelNumber == "A1387", "型番")
check(a?.confidence == 98, "確かさ")
check(a?.candidates == ["Apple iPhone 4"], "候補")

let messy = """
お調べしました。
- **商品名：** ソニー WH-1000XM5
* **ブランド**：ソニー
| メルカリ：安め＝１８，０００円、ふつう＝2.2万円、高め＝28,000円【12†source】
**Yahoo!フリマ：** 安め=17000円〜18000円 ふつう=21000円 高め=26000円 [1]
楽天ラクマ： 20000
新品の値段： 約49,500円
"""
let b = AIQuestion.parse(messy)
check(b?.name == "ソニー WH-1000XM5", "太字の商品名")
check(b?.brand == "ソニー", "太字のブランド")

let q = AIQuestion.text(barcode: "4901234567894", ocrText: "型番: A1387\n商品名: みほん")
check(AIQuestion.parse(q) == nil && AIQuestion.isQuestion(q), "質問文は答えと間違えない")
check(AIQuestion.parse(q + "\n" + plain)?.name == a?.name, "質問文と答えをまとめて貼っても読める")
let table = """
| 項目 | 内容 |
|---|---|
| 商品名 | Apple iPhone 4S |
| 型番 | A1387 |

| サイト | 安め | ふつう | 高め |
|---|---|---|---|
| メルカリ | 2,000円 | 3,000円 | 5,000円 |
| Yahoo!フリマ | 1,800円 | 2,800円 | 4,500円 |
"""
let c = AIQuestion.parse(table)
check(c?.name == "Apple iPhone 4S" && c?.modelNumber == "A1387", "表の商品名")

let d = AIQuestion.parse(plain.replacingOccurrences(of: "\n", with: " "))
check(d?.name == a?.name, "1行につながった答え")

let e = AIQuestion.parse("""
## 商品名
Apple iPhone 4S

### メルカリ
- 安め: 2,000円
- 普通: 3,000円
- 高め: 5,000円

1. 新品の値段
不明
""")
check(e?.name == "Apple iPhone 4S", "値が次の行にある商品名")
check(AIQuestion.parse("<p>商品名: iPad</p><p>メルカリ: 安め=1000 ふつう=2000 高め=3000</p>")?.name == "iPad", "HTML")
check(AIQuestion.parse("こんにちは") == nil, "関係ない文は読まない")
check(AIQuestion.parse("") == nil, "空")
exit(failed == 0 ? 0 : 1)
