import SwiftUI

/// 手取りの計算。画面とは分けてあるので、手数料が変わったらここだけ直す
enum NetProfit {
    struct Site: Identifiable {
        let id: String
        let name: String
        /// 販売手数料(2026年12月に確認)
        let feeRate: Double
        let feeNote: String?
        let sellURL: String
    }

    struct Row: Identifiable {
        let site: Site
        let price: Int
        let isEstimated: Bool
        let fee: Int
        let shipping: Int

        var id: String { site.id }
        var net: Int { price - fee - shipping }
    }

    enum Mode: String, CaseIterable, Identifiable {
        case quick
        case average
        case custom

        var id: String { rawValue }
        var title: String {
            switch self {
            case .quick: return "早く売る"
            case .average: return "相場なみ"
            case .custom: return "自分で決める"
            }
        }
    }

    static let mercari = Site(
        id: "mercari", name: "メルカリ", feeRate: 0.10, feeNote: nil,
        sellURL: "https://jp.mercari.com/sell"
    )
    static let yahoo = Site(
        id: "yahoo", name: "Yahoo!フリマ", feeRate: 0.05, feeNote: nil,
        sellURL: "https://paypayfleamarket.yahoo.co.jp/sell"
    )
    static let rakuma = Site(
        id: "rakuma", name: "楽天ラクマ", feeRate: 0.10,
        feeNote: "はじめは10%。たくさん売る人は4.5%まで下がります",
        sellURL: "https://fril.jp/item/new"
    )

    /// 早く売る = 安めの値段 / 相場なみ = ふつうの値段
    static func suggestedPrice(_ band: PriceBand?, mode: Mode) -> Int? {
        guard let band else { return nil }
        return roundedPrice(mode == .quick ? band.low : band.mid)
    }

    /// 値付けしやすいように、下の桁を切り捨てる
    static func roundedPrice(_ value: Int) -> Int {
        let unit = value >= 10_000 ? 100 : 10
        return max(value / unit * unit, min(value, unit))
    }

    static func row(
        site: Site, price: Int, isEstimated: Bool, shipping: Int
    ) -> Row {
        Row(
            site: site, price: price, isEstimated: isEstimated,
            fee: Int((Double(price) * site.feeRate).rounded(.down)), shipping: shipping
        )
    }

    /// 手取りの多い順
    static func rows(
        prices: AIPrices?, mode: Mode, customPrice: Int?, shipping: Int
    ) -> [Row] {
        let result: [Row]
        if mode == .custom {
            guard let customPrice, customPrice > 0 else { return [] }
            result = [mercari, yahoo, rakuma].map {
                row(site: $0, price: customPrice, isEstimated: false, shipping: shipping)
            }
        } else {
            let bands = [(mercari, prices?.mercari), (yahoo, prices?.yahoo), (rakuma, prices?.rakuma)]
            let known = bands.compactMap { suggestedPrice($0.1, mode: mode) }
            guard !known.isEmpty else { return [] }
            // 答えがなかったサイトは、ほかのサイトの平均から推定する
            let average = roundedPrice(known.reduce(0, +) / known.count)
            result = bands.map { site, band in
                let own = suggestedPrice(band, mode: mode)
                return row(site: site, price: own ?? average, isEstimated: own == nil, shipping: shipping)
            }
        }
        return result.sorted { $0.net > $1.net }
    }
}

/// 「どこで売ると一番得か」を手取りで比べるカード
struct NetProfitCard: View {
    let prices: AIPrices?
    @Binding var salePrices: [String: String]
    @Binding var shippingCosts: [String: String]

    @FocusState private var editingPrice: Bool

    private static let modeKey = "tedori.mode"
    private static let customKey = "tedori.customPrice"
    private static let shippingKey = "tedori.shipping"

    private static let shippingChoices: [(title: String, cost: Int)] = [
        ("薄い封筒", 210),
        ("小さい箱", 750),
        ("中くらいの箱", 850),
        ("大きめの箱", 1050)
    ]

    private let green = Color(red: 129 / 255, green: 223 / 255, blue: 209 / 255)
    private let gold = Color(red: 255 / 255, green: 214 / 255, blue: 67 / 255)

    private var mode: NetProfit.Mode {
        NetProfit.Mode(rawValue: salePrices[Self.modeKey] ?? "") ?? .quick
    }

    private var shipping: Int {
        Int(shippingCosts[Self.shippingKey] ?? "") ?? 750
    }

    private var rows: [NetProfit.Row] {
        NetProfit.rows(
            prices: prices,
            mode: mode,
            customPrice: Int(salePrices[Self.customKey] ?? ""),
            shipping: shipping
        )
    }

    private var modeBinding: Binding<NetProfit.Mode> {
        Binding(
            get: { mode },
            set: { salePrices[Self.modeKey] = $0.rawValue }
        )
    }

    private var customPriceBinding: Binding<String> {
        Binding(
            get: { salePrices[Self.customKey] ?? "" },
            set: { salePrices[Self.customKey] = String($0.filter { $0.isASCII && $0.isNumber }.prefix(8)) }
        )
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("どこで売ると一番得？")
                .font(.title3.bold())
                .foregroundStyle(.white)

            Picker("売値の決め方", selection: modeBinding) {
                ForEach(NetProfit.Mode.allCases) { Text($0.title).tag($0) }
            }
            .pickerStyle(.segmented)

            if mode == .custom {
                HStack {
                    Text("売りたい値段").font(.subheadline)
                    Spacer()
                    TextField("例 5000", text: customPriceBinding)
                        .keyboardType(.numberPad)
                        .multilineTextAlignment(.trailing)
                        .font(.title3.bold())
                        .focused($editingPrice)
                        .frame(width: 130)
                    Text("円")
                }
                .padding(12)
                .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 10))
            }

            if let best = rows.first {
                bestPanel(best)
                VStack(spacing: 8) {
                    ForEach(rows) { siteRow($0, isBest: $0.net == best.net) }
                }
            } else if mode == .custom {
                Text("値段を入れると、手取りを計算します。")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            } else {
                Text("AIの答えに値段がまだありません。「自分で決める」を押すと、値段を入れて比べられます。")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            shippingPicker

            Text("AIが答えた値段から計算した目安です。その値段で売れるとは限りません。送料はメルカリ便の料金をもとにした目安です。売上金の振込手数料は入っていません。")
                .font(.caption2)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(16)
        .background(Color(red: 20 / 255, green: 38 / 255, blue: 38 / 255), in: RoundedRectangle(cornerRadius: 18))
        .overlay(RoundedRectangle(cornerRadius: 18).stroke(green.opacity(0.6), lineWidth: 1))
        .toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                if editingPrice {
                    Spacer()
                    Button("完了") { editingPrice = false }
                }
            }
        }
    }

    private func bestPanel(_ best: NetProfit.Row) -> some View {
        let winners = rows.filter { $0.net == best.net }.map(\.site.name).joined(separator: "・")
        return VStack(alignment: .leading, spacing: 4) {
            if best.net > 0 {
                Text("一番得なのは \(winners)")
                    .font(.subheadline.bold())
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text("手取り").font(.subheadline)
                    Text(best.net.formatted()).font(.system(size: 36, weight: .black, design: .rounded))
                    Text("円").font(.headline)
                }
            } else {
                Text("この値段では、送料と手数料で赤字になります")
                    .font(.headline)
            }
        }
        .foregroundStyle(.black)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(gold, in: RoundedRectangle(cornerRadius: 12))
        .accessibilityElement(children: .combine)
    }

    private func siteRow(_ row: NetProfit.Row, isBest: Bool) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(alignment: .firstTextBaseline) {
                Text(row.site.name).font(.headline)
                Spacer()
                Text("手取り \(row.net.formatted())円")
                    .font(.headline)
                    .foregroundStyle(row.net <= 0 ? Color.red : (isBest ? gold : Color.white))
            }
            Text("売値 \(row.price.formatted())円 − 手数料 \(row.fee.formatted())円 − 送料 \(row.shipping.formatted())円")
                .font(.caption)
                .foregroundStyle(.white.opacity(0.8))
                .fixedSize(horizontal: false, vertical: true)
            if let note = sourceNote(row) {
                Text(note)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if let feeNote = row.site.feeNote {
                Text(feeNote)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 10))
        .accessibilityElement(children: .combine)
    }

    private func sourceNote(_ row: NetProfit.Row) -> String? {
        if row.isEstimated { return "売値は、ほかのサイトの値段からの推定です" }
        return nil
    }

    private var shippingPicker: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("送る大きさ").font(.subheadline.bold())
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], spacing: 8) {
                ForEach(Self.shippingChoices, id: \.cost) { choice in
                    let selected = choice.cost == shipping
                    Button { shippingCosts[Self.shippingKey] = String(choice.cost) } label: {
                        Text("\(choice.title) \(choice.cost.formatted())円")
                            .font(.caption.bold())
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                            .frame(maxWidth: .infinity, minHeight: 44)
                            .foregroundStyle(selected ? Color.black : Color.white)
                            .background(selected ? green : Color.white.opacity(0.08),
                                        in: RoundedRectangle(cornerRadius: 10))
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(selected ? [.isSelected] : [])
                }
            }
        }
    }
}

#if DEBUG
/// 画面の自動確認用。`-demo quick` などを付けて起動したときだけ出る
struct NetProfitDemoView: View {
    @State private var salePrices: [String: String]
    @State private var shippingCosts: [String: String] = [:]
    private let mode: String

    init(mode: String) {
        self.mode = mode
        _salePrices = State(initialValue: ["tedori.mode": mode, "tedori.customPrice": "5000"])
    }

    private let sample = AIPrices(
        mercari: PriceBand(low: 3000, mid: 4500, high: 6800),
        yahoo: PriceBand(low: 2800, mid: 4200, high: 6000), rakuma: nil, shop: PriceBand(low: 500, mid: 1000, high: 1500), new: 12800
    )

    var body: some View {
        if mode == "result" {
            NavigationStack {
                ResultView(
                    image: .constant(ResaleItemsHero.heroImage), productName: .constant("Apple iPhone 4S"),
                    detectedBarcode: .constant(""), recognitionSource: .constant("AIアプリの答え"),
                    confidence: .constant(98), brand: .constant("Apple"), category: .constant("スマートフォン"),
                    modelNumber: .constant("A1387"), evidence: .constant(["背面のA1387の文字"]),
                    candidates: .constant([]), isRecognizing: .constant(false),
                    answer: .constant(AIAnswer(name: "Apple iPhone 4S", prices: sample)),
                    ocrText: "", draftID: "demo", autoSend: .constant(false), onAnswer: { _ in }, onCompare: {}
                )
            }
            .preferredColorScheme(.dark)
        } else {
            cards
        }
    }

    private var cards: some View {
        ZStack {
            PremiumAppBackground()
            ScrollView {
                VStack(spacing: 18) {
                    if mode == "ask" {
                        AskAICard(image: ResaleItemsHero.heroImage, productName: "", barcode: "", ocrText: "", hasAnswer: false) { _ in }
                    } else if mode == "picture" {
                        Image(uiImage: AskAICard.picture(
                            ResaleItemsHero.heroImage,
                            question: AIQuestion.text(hasPhoto: true, name: "", barcode: "", ocrText: "Model A1387")
                        )).resizable().scaledToFit()
                    } else if mode == "price" {
                        AIPriceCard(prices: sample, query: "iPhone 4S")
                    } else {
                        NetProfitCard(prices: sample, salePrices: $salePrices, shippingCosts: $shippingCosts)
                    }
                }
                .padding(16)
            }
        }
        .preferredColorScheme(.dark)
    }
}
#endif
