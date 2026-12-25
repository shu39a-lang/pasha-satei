import SwiftUI
import UIKit

/// 「①写真をAIに送る → ②答えを貼り付ける」のカード。AIは使う人が自分のアプリで使う
struct AskAICard: View {
    let image: UIImage?
    let productName: String
    let barcode: String
    let ocrText: String
    let hasAnswer: Bool
    /// true のとき、出てきたらすぐに送り先の一覧を開く(1回だけ)
    var autoSend: Binding<Bool> = .constant(false)
    let onAnswer: (AIAnswer) -> Void

    @State private var shareItems: ShareItems?
    @State private var message = ""
    @State private var isError = false

    private let gold = Color(red: 255 / 255, green: 214 / 255, blue: 67 / 255)
    private let green = Color(red: 129 / 255, green: 223 / 255, blue: 209 / 255)

    private struct ShareItems: Identifiable {
        let id = UUID()
        let items: [Any]
    }

    private var question: String {
        AIQuestion.text(hasPhoto: image != nil, name: productName, barcode: barcode, ocrText: ocrText)
    }

    private var canAsk: Bool {
        image != nil || !productName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(hasAnswer ? "もう一度AIに聞く" : "AIに聞く")
                .font(.title3.bold())
                .foregroundStyle(.white)

            step("1", image == nil ? "質問をAIアプリに送る" : "写真と質問をAIアプリに送る")
            Button(action: send) {
                Label(image == nil ? "質問をAIに送る" : "写真と質問をAIに送る", systemImage: "square.and.arrow.up")
                    .font(.headline)
                    .frame(maxWidth: .infinity, minHeight: 54)
                    .foregroundStyle(.black)
                    .background(gold, in: RoundedRectangle(cornerRadius: 12))
            }
            .buttonStyle(.plain)
            .disabled(!canAsk)
            .opacity(canAsk ? 1 : 0.5)
            Text(image == nil
                 ? "ChatGPTやGeminiなどを選んで、送ってください。"
                 : "写真の下に質問文を付けた画像を送ります。ChatGPTやGeminiなどを選んで、そのまま送信してください。")
                .font(.caption)
                .foregroundStyle(.white.opacity(0.8))
                .fixedSize(horizontal: false, vertical: true)

            step("2", "AIの答えをコピーして、ここに戻る")
            HStack(spacing: 12) {
                Text("コピーしたら、右のボタンを押す")
                    .font(.subheadline.bold())
                    .foregroundStyle(.white)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                PasteButton(payloadType: String.self) { strings in
                    let text = strings.joined(separator: "\n")
                    Task { @MainActor in receive(text) }
                }
                .tint(green)
                .controlSize(.large)
                .buttonBorderShape(.roundedRectangle)
            }

            if !message.isEmpty {
                Text(message)
                    .font(.subheadline.bold())
                    .foregroundStyle(isError ? Color.orange : green)
                    .fixedSize(horizontal: false, vertical: true)
            }

            DisclosureGroup("うまく送れないとき") {
                VStack(alignment: .leading, spacing: 10) {
                    Text("AIアプリを自分で開き、「写真と質問をコピー」したものを貼り付けて送ってください。AIが質問に答えないときは、「質問文をコピー」して、文字でも送ってください。")
                        .font(.caption)
                        .foregroundStyle(.white.opacity(0.8))
                        .fixedSize(horizontal: false, vertical: true)
                    HStack(spacing: 8) {
                        if let image {
                            small("写真と質問をコピー") {
                                UIPasteboard.general.image = Self.picture(image, question: question)
                                show("写真と質問をコピーしました。")
                            }
                        }
                        small("質問文をコピー") {
                            UIPasteboard.general.string = question
                            show("質問文をコピーしました。")
                        }
                        .disabled(!canAsk)
                    }
                    HStack(spacing: 8) {
                        Link(destination: URL(string: "https://chatgpt.com/")!) { smallLabel("ChatGPTを開く") }
                        Link(destination: URL(string: "https://gemini.google.com/")!) { smallLabel("Geminiを開く") }
                    }
                }
                .padding(.top, 8)
            }
            .font(.subheadline)
            .tint(.white)
        }
        .padding(16)
        .background(Color(red: 20 / 255, green: 38 / 255, blue: 38 / 255), in: RoundedRectangle(cornerRadius: 18))
        .overlay(RoundedRectangle(cornerRadius: 18).stroke(green.opacity(0.6), lineWidth: 1))
        .task {
            guard autoSend.wrappedValue else { return }
            autoSend.wrappedValue = false
            // カメラの画面が閉じきってから開く
            try? await Task.sleep(nanoseconds: 700_000_000)
            if !Task.isCancelled { send() }
        }
        .sheet(item: $shareItems) { ShareSheet(items: $0.items).presentationDetents([.medium, .large]) }
    }

    private func step(_ number: String, _ title: String) -> some View {
        HStack(spacing: 8) {
            Text(number)
                .font(.subheadline.bold())
                .foregroundStyle(.black)
                .frame(width: 24, height: 24)
                .background(green, in: Circle())
            Text(title).font(.headline).foregroundStyle(.white)
        }
        .accessibilityElement(children: .combine)
    }

    private func small(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) { smallLabel(title) }.buttonStyle(.plain)
    }

    private func smallLabel(_ title: String) -> some View {
        Text(title)
            .font(.caption.bold())
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity, minHeight: 44)
            .background(Color.white.opacity(0.1), in: RoundedRectangle(cornerRadius: 10))
    }

    private func show(_ text: String, error: Bool = false) {
        message = text
        isError = error
    }

    private func send() {
        message = ""
        shareItems = ShareItems(items: [image.map { Self.picture($0, question: question) as Any } ?? question])
    }

    private func receive(_ text: String) {
        if let answer = AIQuestion.parse(text) {
            show(answer.prices.hasUsed
                 ? "答えを読み取りました。"
                 : "商品名を読み取りました。値段は答えに入っていませんでした。")
            onAnswer(answer)
        } else if AIQuestion.isQuestion(text) {
            show("貼り付けたのは質問文でした。AIアプリで答えが出たら、その答えをコピーしてから、もう一度押してください。", error: true)
        } else {
            let head = text.trimmingCharacters(in: .whitespacesAndNewlines)
                .replacingOccurrences(of: "\n", with: " ").prefix(80)
            show("答えを読み取れませんでした。AIの答えを全部コピーして、もう一度押してください。\n\n貼り付けられた文：\(head.isEmpty ? "(空です)" : String(head))", error: true)
        }
    }

    /// 写真の下に質問文を書いた1枚の画像を作る。AIアプリに1回で両方を送るため。
    /// 描き直すので、撮った場所などの記録は入らない
    static func picture(_ image: UIImage, question: String) -> UIImage {
        let width: CGFloat = 1200
        let margin: CGFloat = 40
        let ratio = min(width / max(image.size.width, 1), 1200 / max(image.size.height, 1))
        let photo = CGSize(width: floor(image.size.width * ratio), height: floor(image.size.height * ratio))
        let text = NSAttributedString(string: question, attributes: [
            .font: UIFont.systemFont(ofSize: 32, weight: .medium), .foregroundColor: UIColor.black
        ])
        let textSize = text.boundingRect(
            with: CGSize(width: width - margin * 2, height: .greatestFiniteMagnitude),
            options: [.usesLineFragmentOrigin, .usesFontLeading], context: nil
        )
        let size = CGSize(width: width, height: photo.height + ceil(textSize.height) + margin * 2)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        return UIGraphicsImageRenderer(size: size, format: format).image { context in
            UIColor.white.setFill()
            context.fill(CGRect(origin: .zero, size: size))
            image.draw(in: CGRect(origin: CGPoint(x: (width - photo.width) / 2, y: 0), size: photo))
            text.draw(
                with: CGRect(x: margin, y: photo.height + margin, width: width - margin * 2, height: ceil(textSize.height)),
                options: [.usesLineFragmentOrigin, .usesFontLeading], context: nil
            )
        }
    }
}

private struct ShareSheet: UIViewControllerRepresentable {
    let items: [Any]

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }

    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}

/// 各サイトの検索ページ。ブラウザやアプリで開くだけで、このアプリは中身を取りに行かない
enum SiteSearch {
    private static func url(_ base: String, _ items: [(String, String)] = []) -> URL {
        var c = URLComponents(string: base)!
        if !items.isEmpty { c.queryItems = items.map { URLQueryItem(name: $0.0, value: $0.1) } }
        // 「+」は空白と読まれるので置きかえる
        c.percentEncodedQuery = c.percentEncodedQuery?.replacingOccurrences(of: "+", with: "%2B")
        return c.url!
    }

    private static func path(_ base: String, _ query: String) -> URL {
        var allowed = CharacterSet.alphanumerics
        allowed.insert(charactersIn: "-_.~")
        let q = query.addingPercentEncoding(withAllowedCharacters: allowed) ?? ""
        return URL(string: base + q) ?? URL(string: base)!
    }

    static func mercari(_ q: String) -> URL { url("https://jp.mercari.com/search", [("keyword", q)]) }
    static func yahoo(_ q: String) -> URL { path("https://paypayfleamarket.yahoo.co.jp/search/", q) }
    static func rakuma(_ q: String) -> URL { url("https://fril.jp/s", [("query", q)]) }
    static func amazon(_ q: String) -> URL { url("https://www.amazon.co.jp/s", [("k", q)]) }
    static func rakuten(_ q: String) -> URL { path("https://search.rakuten.co.jp/search/mall/", q) }
}

/// AIが答えた値段と、実際の出品を見るボタン
struct AIPriceCard: View {
    let prices: AIPrices?
    let query: String

    private let gold = Color(red: 255 / 255, green: 214 / 255, blue: 67 / 255)

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("中古の値段の目安").font(.title3.bold()).foregroundStyle(.white)
            Text("AIが調べた目安です。間違っていることもあるので、売る前に実際の値段も見てください。")
                .font(.caption)
                .foregroundStyle(.white.opacity(0.8))
                .fixedSize(horizontal: false, vertical: true)
            site("メルカリ", prices?.mercari, SiteSearch.mercari(query))
            site("Yahoo!フリマ", prices?.yahoo, SiteSearch.yahoo(query))
            site("楽天ラクマ", prices?.rakuma, SiteSearch.rakuma(query))
            if let shop = prices?.shop {
                Text("買取店に売ると \(shop.low.formatted())〜\(shop.high.formatted())円くらい")
                    .font(.subheadline.bold()).foregroundStyle(.white)
            }
            if let new = prices?.new {
                Text("新品の値段の目安 \(new.formatted())円").font(.subheadline.bold()).foregroundStyle(.white)
            }
        }
        .padding(16)
        .background(Color(red: 34 / 255, green: 40 / 255, blue: 46 / 255), in: RoundedRectangle(cornerRadius: 18))
    }

    private func site(_ name: String, _ band: PriceBand?, _ link: URL) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(name).font(.headline).foregroundStyle(.white)
            if let band {
                HStack(spacing: 8) {
                    price("安め", band.low)
                    price("ふつう", band.mid)
                    price("高め", band.high)
                }
            } else {
                Text("値段の答えはありません").font(.caption).foregroundStyle(.white.opacity(0.7))
            }
            Link(destination: link) {
                Text("\(name)で実際の値段を見る")
                    .font(.caption.bold())
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .background(Color.white.opacity(0.12), in: RoundedRectangle(cornerRadius: 10))
            }
        }
        .padding(12)
        .background(Color.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 12))
    }

    private func price(_ title: String, _ value: Int) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.caption2).foregroundStyle(.white.opacity(0.7))
            Text("\(value.formatted())円")
                .font(.subheadline.bold()).foregroundStyle(gold)
                .lineLimit(1).minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}
