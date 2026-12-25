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
        /// 値段のもとになった出品の数。推定のときは nil
        let sampleCount: Int?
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

    /// 出品中の値段から、売値の目安を出す。
    /// 早く売る = 安いほうから4分の1の値段 / 相場なみ = 真ん中の値段
    static func suggestedPrice(_ prices: [Int], mode: Mode) -> Int? {
        let sorted = prices.filter { $0 > 0 }.sorted()
        guard !sorted.isEmpty else { return nil }
        let value = mode == .quick
            ? sorted[(sorted.count - 1) / 4]
            : MarketPriceSearch.median(sorted)
        return roundedPrice(value)
    }

    /// 値付けしやすいように、下の桁を切り捨てる
    static func roundedPrice(_ value: Int) -> Int {
        let unit = value >= 10_000 ? 100 : 10
        return max(value / unit * unit, min(value, unit))
    }

    static func row(
        site: Site, price: Int, sampleCount: Int?, isEstimated: Bool, shipping: Int
    ) -> Row {
        Row(
            site: site, price: price, sampleCount: sampleCount, isEstimated: isEstimated,
            fee: Int((Double(price) * site.feeRate).rounded(.down)), shipping: shipping
        )
    }

    /// 手取りの多い順
    static func rows(
        mercari mercariPrices: [Int], rakuma rakumaPrices: [Int],
        mode: Mode, customPrice: Int?, shipping: Int
    ) -> [Row] {
        let result: [Row]
        if mode == .custom {
            guard let customPrice, customPrice > 0 else { return [] }
            result = [mercari, yahoo, rakuma].map {
                row(site: $0, price: customPrice, sampleCount: nil, isEstimated: false, shipping: shipping)
            }
        } else {
            // Yahoo!フリマの出品は取得していないので、ほかの2サイトの値段から推定する
            guard let combined = suggestedPrice(mercariPrices + rakumaPrices, mode: mode) else { return [] }
            result = [
                (mercari, mercariPrices), (yahoo, []), (rakuma, rakumaPrices)
            ].map { (site: Site, prices: [Int]) in
                let own = suggestedPrice(prices, mode: mode)
                return row(
                    site: site, price: own ?? combined,
                    sampleCount: own == nil ? nil : prices.count,
                    isEstimated: own == nil, shipping: shipping
                )
            }
        }
        return result.sorted { $0.net > $1.net }
    }
}

/// 「どこで売ると一番得か」を手取りで比べるカード
struct NetProfitCard: View {
    let mercari: YahooPriceResponse?
    let rakuma: YahooPriceResponse?
    let isLoading: Bool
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
            mercari: mercari?.items.map(\.price) ?? [],
            rakuma: rakuma?.items.map(\.price) ?? [],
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
                if isLoading && mode != .custom {
                    HStack(spacing: 8) {
                        ProgressView().tint(green)
                        Text("残りのサイトを調べています。金額が変わることがあります")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                VStack(spacing: 8) {
                    ForEach(rows) { siteRow($0, isBest: $0.net == best.net) }
                }
            } else if mode == .custom {
                Text("値段を入れると、手取りを計算します。")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            } else if isLoading {
                HStack(spacing: 8) {
                    ProgressView().tint(green)
                    Text("値段を調べています…")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            } else {
                Text("値段の目安を出せませんでした。「自分で決める」を押すと、値段を入れて比べられます。")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            shippingPicker

            Text("出品中の値段から計算した目安です。その値段で売れるとは限りません。送料はメルカリ便の料金をもとにした目安です。売上金の振込手数料は入っていません。")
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
        guard let count = row.sampleCount else { return nil }
        return count < 3 ? "出品中 \(count)件だけの値段なので、参考程度です" : "出品中 \(count)件の値段から計算"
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
/// 画面の自動確認用。`-demo tedori` を付けて起動したときだけ出る
struct NetProfitDemoView: View {
    @State private var salePrices: [String: String]
    @State private var shippingCosts: [String: String] = [:]

    init(mode: String) {
        _salePrices = State(initialValue: ["tedori.mode": mode, "tedori.customPrice": "5000"])
    }

    private func sample(_ prices: [Int]) -> YahooPriceResponse {
        YahooPriceResponse(
            ok: true, source: nil, query: nil, count: prices.count,
            minPrice: prices.min() ?? 0, medianPrice: 0, maxPrice: prices.max() ?? 0,
            items: prices.enumerated().map {
                YahooPriceItem(name: "見本\($0.offset)", price: $0.element, url: "https://example.com/\($0.offset)",
                               imageUrl: nil, seller: nil, condition: nil)
            },
            error: nil
        )
    }

    var body: some View {
        ZStack {
            PremiumAppBackground()
            ScrollView {
                NetProfitCard(
                    mercari: sample([9800, 10500, 11200, 12000, 12800, 13500, 14800, 16000]),
                    rakuma: sample([10800, 11900, 12500, 13900, 15000]),
                    isLoading: false, salePrices: $salePrices, shippingCosts: $shippingCosts
                )
                .padding(16)
            }
        }
        .preferredColorScheme(.dark)
    }
}
#endif
