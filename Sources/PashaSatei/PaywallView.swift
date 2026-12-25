import SwiftUI

/// 料金の画面(無料体験を始める・買い切りを購入する・購入を復元)
struct PaywallView: View {
    @EnvironmentObject var purchases: PurchaseStore
    @Environment(\.dismiss) private var dismiss

    private static let termsURL = URL(string: "https://www.apple.com/legal/internet-services/itunes/dev/stdeula/")!
    private static let privacyURL = URL(string: "https://github.com/shu39a-lang/pasha-satei/blob/main/PRIVACY.md")!
    private static let back = Color(red: 9.0 / 255, green: 13.0 / 255, blue: 16.0 / 255)
    private static let panel = Color(red: 34.0 / 255, green: 40.0 / 255, blue: 46.0 / 255)
    private static let ink = Color.white
    private static let gold = Color(red: 255.0 / 255, green: 214.0 / 255, blue: 67.0 / 255)
    private static let copper = Color(red: 240.0 / 255, green: 166.0 / 255, blue: 116.0 / 255)

    private var title: String {
        switch purchases.plan {
        case .notStarted: return "\(PurchaseStore.trialDays)日間、無料で使えます"
        case .trial(let n): return "無料体験中(あと\(n)日)"
        case .expired: return "無料体験が終わりました"
        case .unlocked: return "購入済みです"
        }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Text(title)
                        .font(.system(size: 26, weight: .black))
                        .foregroundStyle(Self.gold)
                        .fixedSize(horizontal: false, vertical: true)
                    if purchases.plan != .unlocked {
                        terms
                        buttons
                    }
                    if let m = purchases.message {
                        Text(m)
                            .font(.system(size: 14, weight: .bold))
                            .foregroundStyle(Self.gold)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Button { Task { await purchases.restore() } } label: {
                        Text("購入を復元")
                            .font(.system(size: 15, weight: .bold))
                            .foregroundStyle(Self.ink)
                            .frame(maxWidth: .infinity, minHeight: 44)
                    }
                    .buttonStyle(.plain)
                    .disabled(purchases.isBuying)
                    HStack(spacing: 20) {
                        Link("利用規約", destination: Self.termsURL)
                        Link("プライバシーポリシー", destination: Self.privacyURL)
                    }
                    .font(.system(size: 13))
                    .frame(maxWidth: .infinity)
                }
                .padding(20)
            }
            .background(Self.back.ignoresSafeArea())
            .navigationTitle("料金")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("閉じる") { dismiss() }
                }
            }
            .task {
                if purchases.unlockProduct == nil || purchases.trialProduct == nil {
                    await purchases.loadProducts()
                }
            }
        }
        .tint(Self.gold)
        .preferredColorScheme(.dark)
    }

    /// 始める前に、日数・終わると使えなくなる機能・そのあとの料金をはっきり書く(Appleの決まり)
    private var terms: some View {
        VStack(alignment: .leading, spacing: 10) {
            if purchases.plan == .notStarted {
                line("無料体験は、始めてから\(PurchaseStore.trialDays)日間です。すべての機能を使えます。")
            }
            if let price = purchases.priceText {
                line("続けて使うときの料金は \(price) です。1回だけのお支払いで、ずっと使えます。")
            }
            line("商品や値段を調べるには、ChatGPTやGeminiなどのAIアプリが別に必要です(無料で使える範囲で大丈夫です)。")
            line("無料体験が終わっても、自動で請求されることはありません。")
            line("無料体験のあと、購入するまでは、新しい写真での査定、値段の比較、商品探しが使えなくなります。前の結果は見られます。")
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Self.panel))
    }

    private func line(_ text: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Text("・")
            Text(text).fixedSize(horizontal: false, vertical: true)
        }
        .font(.system(size: 14, weight: .medium))
        .foregroundStyle(Self.ink)
    }

    private func big(_ text: String, fill: Color, action: @escaping () async -> Void) -> some View {
        Button { Task { await action() } } label: {
            Text(text)
                .font(.system(size: 18, weight: .black))
                .foregroundStyle(fill == Self.copper ? Color.black : Self.ink)
                .frame(maxWidth: .infinity, minHeight: 56)
                .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(fill))
        }
        .buttonStyle(.plain)
        .disabled(purchases.isBuying)
    }

    @ViewBuilder
    private var buttons: some View {
        // 値段を読み込めるまでは、無料体験も始められないようにする(料金を見てから始めてもらうため)
        if let price = purchases.priceText, purchases.trialProduct != nil || purchases.plan != .notStarted {
            if purchases.plan == .notStarted {
                big("\(PurchaseStore.trialDays)日間無料で始める", fill: Self.copper) { await purchases.startTrial() }
                Text("次に App Store の確認画面が出ます。無料体験の料金は0円です。")
                    .font(.system(size: 12))
                    .foregroundStyle(Self.ink)
                    .fixedSize(horizontal: false, vertical: true)
                big("いま購入する(\(price)・買い切り)", fill: Self.panel) { await purchases.buyUnlock() }
            } else {
                big("購入する(\(price)・買い切り)", fill: Self.copper) { await purchases.buyUnlock() }
            }
            if purchases.isBuying { ProgressView().frame(maxWidth: .infinity) }
        } else if purchases.isLoading {
            ProgressView("料金を読み込んでいます…").frame(maxWidth: .infinity)
        } else {
            Text("料金を読み込めませんでした。通信の状態を確かめてください。")
                .font(.system(size: 14))
                .foregroundStyle(Self.ink)
                .fixedSize(horizontal: false, vertical: true)
            big("もう一度読み込む", fill: Self.panel) { await purchases.loadProducts() }
        }
    }
}
