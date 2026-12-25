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
            ? "送った写真の商品が何かを調べて、日本での中古の相場を教えてください。"
            : "「\(name)」について、日本での中古の相場を教えてください。")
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
        ・分からない項目は「不明」と書いてください。値段を想像で作らないでください。

        【答え方】
        次の形のまま、説明を付けずに、全部の行を書いてください。

        \(marker)
        商品名:
        ブランド:
        型番:
        種類:
        確かさ: (0から100の数字)
        メルカリ: 安め= ふつう= 高め=
        Yahoo!フリマ: 安め= ふつう= 高め=
        楽天ラクマ: 安め= ふつう= 高め=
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

        for line in raw.components(separatedBy: .newlines) {
            guard let (key, value) = field(line), !value.isEmpty else { continue }
            switch key {
            case "商品名", "商品": answer.name = value
            case "ブランド", "メーカー": answer.brand = value
            case "型番": answer.modelNumber = value
            case "種類", "カテゴリ": answer.category = value
            case "確かさ": if let n = numbers(value).first { answer.confidence = min(max(n, 0), 100) }
            case "メルカリ": if let b = band(value) { answer.prices.mercari = b }
            case "yahoo!フリマ", "yahooフリマ", "ヤフーフリマ", "paypayフリマ":
                if let b = band(value) { answer.prices.yahoo = b }
            case "楽天ラクマ", "ラクマ": if let b = band(value) { answer.prices.rakuma = b }
            case "新品の値段", "新品": if let n = numbers(value).first(where: { $0 >= 10 }) { answer.prices.new = n }
            case "理由", "根拠": answer.evidence = [value]
            case let k where k.hasPrefix("ほかの候補") || k.hasPrefix("他の候補"): candidates.append(value)
            default: break
            }
        }
        answer.candidates = candidates.reduce(into: []) { list, c in
            if c != answer.name && !list.contains(c) { list.append(c) }
        }
        guard !answer.name.isEmpty || answer.prices.hasUsed else { return nil }
        return answer
    }

    /// 1行を「項目: 値」に分ける。太字や箇条書きの記号、全角の数字があっても読めるようにする
    private static func field(_ line: String) -> (String, String)? {
        var s = line.folding(options: .widthInsensitive, locale: Locale(identifier: "ja_JP"))
        s = s.replacingOccurrences(of: #"【\d+[^】]*】|\[\d+\]|\]\([^)]*\)|[*`\[]"#, with: "", options: .regularExpression)
        s = s.replacingOccurrences(of: #"^[\s・\-#>|•]+"#, with: "", options: .regularExpression)
        let parts = s.split(separator: ":", maxSplits: 1, omittingEmptySubsequences: false)
        guard parts.count == 2 else { return nil }
        let key = parts[0].trimmingCharacters(in: .whitespaces).lowercased()
        let value = parts[1].trimmingCharacters(in: CharacterSet(charactersIn: "| \t　"))
        let empty = ["不明", "なし", "無し", "わからない", "分からない", "-", "ー"]
        // 質問文の見本の行は読まない
        if empty.contains(value) || value.hasPrefix("(0から100") || value.hasPrefix("(写真のどこ") { return (key, "") }
        return (key, value)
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
        let labels = ["安め", "ふつう", "高め"]
        let marks = labels.map { s.range(of: $0) }
        var found: [Int?]
        if marks.contains(where: { $0 != nil }) {
            found = marks.map { mark in
                guard let mark else { return nil }
                // 次の項目の手前までの、最初の数字
                let end = marks.compactMap { $0?.lowerBound }.filter { $0 > mark.lowerBound }.min() ?? s.endIndex
                return numbers(String(s[mark.upperBound..<end])).first { $0 >= 10 }
            }
        } else {
            let n = numbers(s).filter { $0 >= 10 }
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
