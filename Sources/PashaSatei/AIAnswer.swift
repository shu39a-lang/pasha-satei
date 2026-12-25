import Foundation

/// 値段の幅(円)
struct PriceBand: Codable, Equatable {
    var low: Int
    var mid: Int
    var high: Int
}

/// AIが答えた中古の値段の目安
struct AIPrices: Codable, Equatable {
    var mercari: PriceBand?
    var yahoo: PriceBand?
    var rakuma: PriceBand?
    /// 買取店に売るときの値段
    var shop: PriceBand?
    /// 新品の値段
    var new: Int?

    var hasUsed: Bool { mercari != nil || yahoo != nil || rakuma != nil }
}

/// AIアプリの答えを読み取ったもの。
/// このアプリはサーバーもAIのAPIも使わない。使う人が自分のAIアプリで聞き、答えを貼り付ける
struct AIAnswer: Codable, Equatable {
    var name = ""
    var brand = ""
    var modelNumber = ""
    var category = ""
    var confidence = 0
    var evidence: [String] = []
    var candidates: [String] = []
    var prices = AIPrices()
}

enum AIQuestion {
    static let marker = "【パシャ査定の答え】"

    /// AIアプリに貼り付ける質問文
    static func text(hasPhoto: Bool, name: String, barcode: String, ocrText: String) -> String {
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        var lines: [String] = []
        lines.append(hasPhoto
            ? "この写真の商品が何かを調べて、日本で中古として売るときの値段を教えてください。聞き返さずに、今すぐ調べて答えてください。"
            : "「\(name)」を、日本で中古として売るときの値段を教えてください。聞き返さずに、今すぐ調べて答えてください。")
        if hasPhoto && !name.isEmpty {
            lines.append("商品名は「\(name)」だと思います。違っていたら直してください。")
        }
        if !barcode.isEmpty {
            lines.append("バーコードの番号は \(barcode) です。")
        }
        let ocr = ocrText.components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }.joined(separator: " / ")
        if hasPhoto && !ocr.isEmpty {
            lines.append("写真から読み取れた文字(間違いもあります): \(ocr.prefix(300))")
        }
        lines.append("""

        【調べ方】
        ・ネット検索を使い、メルカリ、Yahoo!フリマ、楽天ラクマで、最近売れた値段と今の出品の値段を調べてください。
        ・ケースや付属品だけの出品、壊れたもの、まとめ売りの値段は入れないでください。
        ・値段は円の数字だけで書いてください。
        ・見つからないサイトの値段は、ほかのサイトの値段や知っている相場から目安を書き、理由の行に「(サイト名)は目安」と書いてください。
        ・まったく分からない項目だけ「不明」と書いてください。

        【答え方】
        次の形のまま、説明を付けずに、全部の行をコードブロック(コピーのボタンが付く枠)の中に書いてください。表にはしないでください。

        \(marker)
        商品名:
        ブランド:
        型番:
        種類:
        確かさ: (0から100の数字)
        メルカリ: 安め= ふつう= 高め=
        Yahoo!フリマ: 安め= ふつう= 高め=
        楽天ラクマ: 安め= ふつう= 高め=
        買取店: 安め= ふつう= 高め=
        新品の値段:
        理由: (写真のどこを見て分かったか)
        ほかの候補1:
        ほかの候補2:
        """)
        return lines.joined(separator: "\n")
    }

    /// 答えではなく、質問文をそのまま貼り付けてしまったか
    static func isQuestion(_ text: String) -> Bool {
        text.contains("【答え方】") && parse(text) == nil
    }

    /// AIの答えを読み取る。商品名も値段も見つからないときは nil
    static func parse(_ raw: String) -> AIAnswer? {
        var answer = AIAnswer()
        var candidates: [String] = []

        for (key, text) in fields(raw) {
            // 値段のほかは、最初の1行だけを使う
            let value = firstLine(text)
            if ["メルカリ", "Yahoo", "ラクマ", "買取店"].contains(key) {
                guard let b = band(text) else { continue }
                switch key {
                case "メルカリ": answer.prices.mercari = b
                case "Yahoo": answer.prices.yahoo = b
                case "買取店": answer.prices.shop = b
                default: answer.prices.rakuma = b
                }
                continue
            }
            guard !value.isEmpty else { continue }
            switch key {
            case "商品名": answer.name = value
            case "ブランド": answer.brand = value
            case "型番": answer.modelNumber = value
            case "種類": answer.category = value
            case "確かさ": if let n = numbers(value).first { answer.confidence = min(max(n, 0), 100) }
            case "新品": if let n = numbers(value).first(where: { $0 >= 10 }) { answer.prices.new = n }
            case "理由": answer.evidence = [value]
            default: candidates.append(value)
            }
        }
        answer.candidates = candidates.reduce(into: []) { list, c in
            if c != answer.name && !list.contains(c) { list.append(c) }
        }
        guard !answer.name.isEmpty || answer.prices.hasUsed else { return nil }
        return answer
    }

    /// 読み取る項目と、AIが書きそうな言いかえ
    private static let keys: [(name: String, pattern: String)] = [
        ("商品名", "商品名|製品名|商品"),
        ("ブランド", "ブランド名?|メーカー名?"),
        ("型番", "型番|型式|モデル番号"),
        ("種類", "種類|カテゴリー?"),
        ("確かさ", "確かさ|確信度|確度"),
        ("メルカリ", "メルカリ"),
        ("Yahoo", #"(?:Yahoo\s*!?|ヤフー|PayPay)\s*フリマ"#),
        ("ラクマ", #"(?:楽天\s*)?ラクマ"#),
        ("買取店", "買取店|買取価格"),
        ("新品", "新品の値段|新品の?価格|新品"),
        ("理由", "理由|根拠"),
        ("候補", #"(?:ほか|他|その他)の候補\s*\d*"#)
    ]

    /// 文の中から「項目: 値」を全部さがす。値は次の項目の手前まで。
    /// 太字・箇条書き・表・1行につながった文・値が次の行にある文でも読めるようにする
    private static func fields(_ raw: String) -> [(String, String)] {
        var s = raw
        // 質問文も一緒に貼られたときは、答えの見本より前を読まない
        if let r = s.range(of: "【答え方】") { s = String(s[r.upperBound...]) }
        s = s.folding(options: .widthInsensitive, locale: Locale(identifier: "ja_JP"))
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
            .replacingOccurrences(of: "\u{2028}", with: "\n")
        for (pattern, to) in [
            (#"(?i)<br\s*/?>|</(?:p|li|tr|div|h\d)>"#, "\n"), (#"</t[dh]>"#, "|"), (#"</?[a-zA-Z][^>\n]*>"#, ""),
            (#"\[([^\]\n]*)\]\([^)\n]*\)"#, "$1"), (#"【\d+[^】]*】|\[\d+\]"#, ""), (#"[*`"“”]|__"#, "")
        ] {
            s = s.replacingOccurrences(of: pattern, with: to, options: .regularExpression)
        }

        let names = keys.map { "(\($0.pattern))" }.joined(separator: "|")
        let note = #"[ \t]*(?:\([^)\n]*\))?[ \t]*"#
        // 「項目:」はどこにあっても読む。記号がなく行が終わるときは、行の初めにあるものだけ読む
        let pattern = "(?:\(names))\(note)[:=|\\t]|^[^\\p{L}\\p{N}\\n]*(?:\\d+[.)][ \\t]*)?(?:\(names))\(note)$"
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive, .anchorsMatchLines]) else { return [] }
        let matches = regex.matches(in: s, range: NSRange(s.startIndex..., in: s))
        return matches.enumerated().compactMap { index, m in
            guard let whole = Range(m.range, in: s),
                  let group = (1..<m.numberOfRanges).first(where: { m.range(at: $0).location != NSNotFound }) else { return nil }
            let end = index + 1 < matches.count ? Range(matches[index + 1].range, in: s)?.lowerBound ?? s.endIndex : s.endIndex
            return (keys[(group - 1) % keys.count].name, String(s[whole.upperBound..<end]))
        }
    }

    private static func firstLine(_ text: String) -> String {
        let junk = CharacterSet(charactersIn: "|:=-・•#>,、{} \t\u{3000}")
        let value = text.components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: junk) }
            .first { !$0.isEmpty } ?? ""
        let empty = ["不明", "なし", "無し", "わからない", "分からない", "ー"]
        // 質問文の見本の行は読まない
        if empty.contains(value) || value.hasPrefix("(0から100") || value.hasPrefix("(写真のどこ") { return "" }
        return value
    }

    /// 文字の中の数字を順に取り出す(3,000 / 1.2万 も読む)
    static func numbers(_ s: String) -> [Int] {
        guard let regex = try? NSRegularExpression(pattern: #"(\d[\d,]*(?:\.\d+)?)\s*(万)?"#) else { return [] }
        return regex.matches(in: s, range: NSRange(s.startIndex..., in: s)).compactMap { m in
            guard let r = Range(m.range(at: 1), in: s),
                  let v = Double(s[r].replacingOccurrences(of: ",", with: "")) else { return nil }
            let n = v * (m.range(at: 2).location == NSNotFound ? 1 : 10_000)
            return n < 1_000_000_000 ? Int(n.rounded()) : nil
        }
    }

    /// 「安め=3000 ふつう=4500 高め=6000」を読む
    static func band(_ s: String) -> PriceBand? {
        let labels = ["安め|安い|最安値?|下限", "ふつう|普通|中央値?|平均|相場|中間", "高め|高い|最高値?|上限"]
        let marks = labels.map { s.range(of: $0, options: .regularExpression) }
        var found: [Int?]
        if marks.contains(where: { $0 != nil }) {
            found = marks.map { mark in
                guard let mark else { return nil }
                // 次の項目の手前までの、最初の数字
                let end = marks.compactMap { $0?.lowerBound }.filter { $0 > mark.lowerBound }.min() ?? s.endIndex
                return numbers(String(s[mark.upperBound..<end])).first { $0 >= 10 }
            }
        } else {
            let n = numbers(firstLine(s)).filter { $0 >= 10 }
            switch n.count {
            case 0: return nil
            case 1: found = [nil, n[0], nil]
            case 2: found = [n[0], nil, n[1]]
            default: found = [n[0], n[1], n[2]]
            }
        }
        let known = found.compactMap { $0 }
        guard !known.isEmpty else { return nil }
        let mid = found[1] ?? (known.reduce(0, +) / known.count)
        let sorted = [found[0] ?? mid, mid, found[2] ?? mid].sorted()
        return PriceBand(low: sorted[0], mid: sorted[1], high: sorted[2])
    }
}
