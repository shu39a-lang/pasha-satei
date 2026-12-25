import SwiftUI
import UIKit

/// AIアプリに聞く準備の状態
struct AIAsk {
    var ocrText = ""
    /// 写真の文字の読み取りが終わったか
    var ready = false
    /// true のとき、送り先の一覧を自動で開く(1回だけ)
    var autoSend = false
}

/// 「①写真をAIに送る → ②答えを貼り付ける」のカード。AIは使う人が自分のアプリで使う
struct AskAICard: View {
    let image: UIImage?
    let barcode: String
    @Binding var ask: AIAsk
    /// nil は「自分で入力する」を押したとき
    let onAnswer: (AIAnswer?) -> Void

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
        AIQuestion.text(barcode: barcode, ocrText: ask.ocrText)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("AIに聞く")
                .font(.title3.bold())
                .foregroundStyle(.white)

            step("1", "写真と質問をAIアプリに送る")
            Button(action: send) {
                Label("写真と質問をAIに送る", systemImage: "square.and.arrow.up")
                    .font(.headline)
                    .frame(maxWidth: .infinity, minHeight: 54)
                    .foregroundStyle(.black)
                    .background(gold, in: RoundedRectangle(cornerRadius: 12))
            }
            .buttonStyle(.plain)
            .disabled(image == nil || !ask.ready)
            .opacity(image == nil || !ask.ready ? 0.5 : 1)
            Text("写真の下に質問文を付けた画像を送ります。ChatGPTやGeminiなどを選んで、そのまま送信してください。")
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
                    }
                    HStack(spacing: 8) {
                        Link(destination: URL(string: "https://chatgpt.com/")!) { smallLabel("ChatGPTを開く") }
                        Link(destination: URL(string: "https://gemini.google.com/")!) { smallLabel("Geminiを開く") }
                    }
                    small("AIに聞かずに、自分で商品名を入力する") { onAnswer(nil) }
                }
                .padding(.top, 8)
            }
            .font(.subheadline)
            .tint(.white)
        }
        .padding(16)
        .background(Color(red: 20 / 255, green: 38 / 255, blue: 38 / 255), in: RoundedRectangle(cornerRadius: 18))
        .overlay(RoundedRectangle(cornerRadius: 18).stroke(green.opacity(0.6), lineWidth: 1))
        .task(id: ask.autoSend) {
            guard ask.autoSend else { return }
            // カメラの画面が閉じきってから開く
            try? await Task.sleep(nanoseconds: 700_000_000)
            guard !Task.isCancelled else { return }
            send()
            ask.autoSend = false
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
        guard let image else { return }
        message = ""
        shareItems = ShareItems(items: [Self.picture(image, question: question)])
    }

    private func receive(_ text: String) {
        if let answer = AIQuestion.parse(text) {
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

#if DEBUG
/// 画面の自動確認用
struct FlowDemoView: View {
    let mode: String
    @State private var image: UIImage? = ResaleItemsHero.heroImage

    var body: some View {
        NavigationStack {
            if mode == "picture" {
                Image(uiImage: AskAICard.picture(ResaleItemsHero.heroImage, question: AIQuestion.text(barcode: "", ocrText: "Model A1387")))
                    .resizable().scaledToFit()
            } else if mode == "compare" {
                CompareView(image: $image, productName: "Apple iPhone 4S ブラック", barcode: "", brand: "Apple",
                            modelNumber: "A1387", draftID: "demo")
            } else {
                ResultView(
                    image: $image, productName: .constant(mode == "wait" ? "" : "Apple iPhone 4S ブラック"),
                    detectedBarcode: .constant(""), recognitionSource: .constant(mode == "wait" ? "" : "AIアプリの答え"),
                    confidence: .constant(mode == "wait" ? 0 : 98), brand: .constant(mode == "wait" ? "" : "Apple"),
                    category: .constant(mode == "wait" ? "" : "スマートフォン"), modelNumber: .constant(mode == "wait" ? "" : "A1387"),
                    evidence: .constant([]), candidates: .constant([]), isRecognizing: .constant(mode == "wait"),
                    ask: .constant(AIAsk(ready: true)), onAnswer: { _ in }, onCompare: {}
                )
            }
        }
        .preferredColorScheme(.dark)
    }
}
#endif
