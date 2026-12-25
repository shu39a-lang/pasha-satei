import Foundation

/// AIアプリの答えを読み取ったもの。
/// このアプリはAIのAPIを使わない。使う人が自分のAIアプリで聞き、答えを貼り付ける
struct AIAnswer: Codable, Equatable {
    var name = ""
    var brand = ""
    var modelNumber = ""
    var category = ""
    var confidence = 0
    var evidence: [String] = []
    var candidates: [String] = []
}

enum AIQuestion {
    static let marker = "【パシャ査定の答え】"

    /// AIアプリに貼り付ける質問文
    static func text(barcode: String, ocrText: String) -> String {
        var lines = ["この写真の商品が何かを、できるだけ正確に調べてください。聞き返さずに、今すぐ答えてください。"]
        if !barcode.isEmpty {
            lines.append("バーコードの番号は \(barcode) です。")
        }
        let ocr = ocrText.components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }.joined(separator: " / ")
        if !ocr.isEmpty {
            lines.append("写真から読み取れた文字(間違いもあります): \(ocr.prefix(300))")
        }
        lines.append("""

        【答え方】
        次の形のまま、説明を付けずに、全部の行をコードブロック(コピーのボタンが付く枠)の中に書いてください。表にはしないでください。分からない項目は「不明」と書いてください。
        商品名は、フリマで検索しやすいように、メーカー名、商品名、容量や色を短く書いてください。

        \(marker)
        商品名:
        ブランド:
        型番:
        種類:
        確かさ: (0から100の数字)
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

    /// AIの答えを読み取る。商品名が見つからないときは nil
    static func parse(_ raw: String) -> AIAnswer? {
        var answer = AIAnswer()
        var candidates: [String] = []

        for (key, text) in fields(raw) {
            let value = firstLine(text)
            guard !value.isEmpty else { continue }
            switch key {
            case "商品名": answer.name = value
            case "ブランド": answer.brand = value
            case "型番": answer.modelNumber = value
            case "種類": answer.category = value
            case "確かさ": if let n = number(value) { answer.confidence = min(n, 100) }
            case "理由": answer.evidence = [value]
            default: candidates.append(value)
            }
        }
        answer.candidates = candidates.reduce(into: []) { list, c in
            if c != answer.name && !list.contains(c) { list.append(c) }
        }
        guard !answer.name.isEmpty else { return nil }
        return answer
    }

    /// 読み取る項目と、AIが書きそうな言いかえ
    private static let keys: [(name: String, pattern: String)] = [
        ("商品名", "商品名|製品名|商品"),
        ("ブランド", "ブランド名?|メーカー名?"),
        ("型番", "型番|型式|モデル番号"),
        ("種類", "種類|カテゴリー?"),
        ("確かさ", "確かさ|確信度|確度"),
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

    private static func number(_ s: String) -> Int? {
        s.range(of: #"\d{1,3}"#, options: .regularExpression).flatMap { Int(s[$0]) }
    }
}
