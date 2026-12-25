import Foundation
import Combine
import StoreKit

/// 料金。ダウンロードは無料 → 7日間は全部の機能を無料で使える → その後は買い切り(1回だけの支払い)。
/// ・無料体験も App Store の「0円のアプリ内購入」で始める(Appleの審査ガイドライン 3.1.1 の決まり)。
///   始めた日は App Store が覚えているので、アプリを入れ直しても日数は変わらない
/// ・7日たっても自動で請求されることはない
/// ・有料アプリだったころに買った人は、そのままずっと使える
@MainActor
final class PurchaseStore: ObservableObject {
    static let shared = PurchaseStore()

    /// App Store Connect の「アプリ内購入」で作る製品ID(どちらも「非消耗型」)
    nonisolated static let trialID = "com.shu39a.pashasatei.trial7"
    nonisolated static let unlockID = "com.shu39a.pashasatei.unlock"
    nonisolated static let trialDays = 7
    /// 無料体験の間に、写真を判定できる1日の回数(判定には1回ごとにAIの費用がかかるため)
    nonisolated static let trialJudgesPerDay = 5
    /// 無料に変えた最初のビルドから、ビルド番号は 100000 + Codemagic の番号になる(codemagic.yaml)。
    /// 最初に入れたビルドがこれより小さい人は、有料アプリのころに買った人
    nonisolated static let freeFromBuild = 100_000

    enum Plan: Equatable {
        case notStarted
        case trial(daysLeft: Int)
        case expired
        case unlocked
    }

    @Published private(set) var unlocked: Bool
    @Published private(set) var trialStart: Date?
    @Published private(set) var trialProduct: Product?
    @Published private(set) var unlockProduct: Product?
    @Published private(set) var productsTried = false
    @Published private(set) var isLoading = false
    @Published private(set) var isBuying = false
    @Published var message: String?
    @Published var showPaywall = false
    @Published var showJudgeLimit = false
    @Published private(set) var judgedToday = 0

    private let d = UserDefaults.standard
    private var checked = false
    private var pending: (@MainActor () -> Void)?   // 無料体験を始めた・購入したあとに続ける操作
    private var updates: Task<Void, Never>?
    /// TestFlight(テスト用の配布)で動いているか。App Store から入れたアプリでは false
    private let isTestFlight = Bundle.main.appStoreReceiptURL?.lastPathComponent == "sandboxReceipt"

    private init() {
        // 開いた直後だけ前回の状態を使い、すぐ App Store の記録で確かめ直す
        unlocked = d.bool(forKey: "plan.unlocked")
        trialStart = d.object(forKey: "plan.trialStart") as? Date
        syncJudgeDay()
    }

    // MARK: - いまの状態

    private var trialEnd: Date? {
        trialStart.flatMap { Calendar.current.date(byAdding: .day, value: Self.trialDays, to: $0) }
    }

    var plan: Plan {
        if unlocked { return .unlocked }
        guard let end = trialEnd else { return .notStarted }
        let left = end.timeIntervalSinceNow
        return left > 0 ? .trial(daysLeft: Int((left / 86_400).rounded(.up))) : .expired
    }

    /// TestFlight で、まだ商品が App Store Connect にないときは、アプリを試せるようにする
    private var testFree: Bool {
        isTestFlight && productsTried && trialProduct == nil && unlockProduct == nil
    }

    var canUse: Bool {
        if testFree { return true }
        switch plan {
        case .unlocked, .trial: return true
        case .notStarted, .expired: return false
        }
    }

    /// 買い切りの値段(App Store の表示どおり)。読み込む前は nil
    var priceText: String? { unlockProduct?.displayPrice }

    /// トップ画面の案内に出す文。購入済みのときは nil(出さない)
    var homeText: String? {
        if testFree { return nil }
        switch plan {
        case .unlocked: return nil
        case .notStarted: return "7日間無料で始める・購入する"
        case .trial(let n): return "無料体験中(あと\(n)日・今日の判定あと\(judgesLeft)回) 購入する"
        case .expired: return "無料体験が終わりました 購入する"
        }
    }

    // MARK: - 使えるときだけ動かす

    /// 使えるならそのまま動かす。使えないなら料金の画面を出し、始めた・買ったあとに続きを動かす
    func use(_ action: @escaping @MainActor () -> Void) {
        if canUse { action(); return }
        Task {
            // 購入の記録の確認が終わるのを待つ。返ってこないこともあるので、長くても1.5秒まで
            for _ in 0..<15 where !checked { try? await Task.sleep(nanoseconds: 100_000_000) }
            if canUse {
                action()
            } else {
                pending = action
                message = nil
                showPaywall = true
            }
        }
    }

    // MARK: - 無料体験の1日の回数

    /// 今日あと何回判定できるか。購入した人には上限がない
    var judgesLeft: Int { max(0, Self.trialJudgesPerDay - judgedToday) }

    private var hasJudgeLimit: Bool {
        if testFree { return false }
        if case .trial = plan { return true }
        return false
    }

    /// 日付が変わっていたら、数え直す
    func syncJudgeDay() {
        let c = Calendar.current.dateComponents([.year, .month, .day], from: Date())
        let today = "\(c.year ?? 0)-\(c.month ?? 0)-\(c.day ?? 0)"
        if d.string(forKey: "judge.day") != today {
            d.set(today, forKey: "judge.day")
            d.set(0, forKey: "judge.count")
        }
        let count = d.integer(forKey: "judge.count")
        if judgedToday != count { judgedToday = count }
    }

    /// 写真の判定へ進む操作に使う。上限に達していたら、案内を出して止める
    func useJudge(_ action: @escaping @MainActor () -> Void) {
        use {
            self.syncJudgeDay()
            if self.hasJudgeLimit && self.judgesLeft == 0 {
                // カメラや写真を選ぶ画面が閉じきってから案内を出す
                Task {
                    try? await Task.sleep(nanoseconds: 700_000_000)
                    self.showJudgeLimit = true
                }
            } else {
                action()
            }
        }
    }

    /// AIの判定が成功したときに1回数える
    func countJudge() {
        syncJudgeDay()
        guard hasJudgeLimit else { return }
        d.set(judgedToday + 1, forKey: "judge.count")
        judgedToday += 1
    }

    func openPaywall() {
        pending = nil
        message = nil
        showPaywall = true
    }

    /// 料金の画面が閉じたとき
    func paywallClosed() {
        let next = pending
        pending = nil
        guard canUse, let next else { return }
        // 画面が閉じきってから次の画面を出す
        Task {
            try? await Task.sleep(nanoseconds: 400_000_000)
            next()
        }
    }

    // MARK: - App Store

    /// アプリの起動時に1回呼ぶ
    func start() {
        guard updates == nil else { return }
        updates = Task { [weak self] in
            for await result in StoreKit.Transaction.updates {
                if case .verified(let t) = result { await t.finish() }
                await self?.refresh()
            }
        }
        Task {
            await refresh()
            await loadProducts()
        }
    }

    /// 購入の記録を読み直す
    func refresh() async {
        var bought = false
        var started: Date?
        for await result in StoreKit.Transaction.currentEntitlements {
            guard case .verified(let t) = result, t.revocationDate == nil else { continue }
            if t.productID == Self.unlockID { bought = true }
            if t.productID == Self.trialID { started = t.originalPurchaseDate }
        }
        if !bought { bought = await paidBefore() }
        apply(bought: bought, started: started)
        // 確認が遅れて終わり、もう使えると分かったら、出していた料金の画面を閉じて続きへ進む
        if canUse && pending != nil && !isBuying { showPaywall = false }
    }

    /// 有料アプリだったころに買った人か(一度わかったら覚えておく)
    private func paidBefore() async -> Bool {
        if d.bool(forKey: "plan.paidBefore") { return true }
        if d.bool(forKey: "plan.paidBeforeChecked") { return false }
        guard let result = try? await AppTransaction.shared,
              case .verified(let app) = result else { return false }
        // テスト用の環境では最初のビルド番号がいつも「1.0」になるので、本番だけで判定する
        guard app.environment == .production else { return false }
        let first = Int(app.originalAppVersion.split(separator: ".").first ?? "") ?? Self.freeFromBuild
        let paid = first < Self.freeFromBuild
        d.set(true, forKey: "plan.paidBeforeChecked")
        d.set(paid, forKey: "plan.paidBefore")
        return paid
    }

    private func apply(bought: Bool, started: Date?) {
        unlocked = bought
        trialStart = started
        checked = true
        d.set(bought, forKey: "plan.unlocked")
        if let started {
            d.set(started, forKey: "plan.trialStart")
        } else {
            d.removeObject(forKey: "plan.trialStart")
        }
    }

    func loadProducts() async {
        guard !isLoading else { return }
        isLoading = true
        defer { isLoading = false }
        do {
            let list = try await Product.products(for: [Self.trialID, Self.unlockID])
            trialProduct = list.first { $0.id == Self.trialID }
            unlockProduct = list.first { $0.id == Self.unlockID }
        } catch {
            // 画面には「読み込めませんでした」と「もう一度」を出す
            trialProduct = nil
            unlockProduct = nil
        }
        productsTried = true
    }

    func startTrial() async { await buy(trialProduct) }
    func buyUnlock() async { await buy(unlockProduct) }

    private func buy(_ product: Product?) async {
        guard let product, !isBuying else { return }
        isBuying = true
        message = nil
        defer { isBuying = false }
        do {
            switch try await product.purchase() {
            case .success(let result):
                guard case .verified(let t) = result else {
                    message = "購入を確認できませんでした。「購入を復元」を押してください。"
                    return
                }
                await t.finish()
                // 買った記録をそのまま使う(読み直しを待たない)
                apply(bought: unlocked || t.productID == Self.unlockID,
                      started: t.productID == Self.trialID ? t.originalPurchaseDate : trialStart)
                if canUse {
                    showPaywall = false
                } else {
                    message = "この Apple アカウントの無料体験は終わっています。"
                }
            case .pending:
                message = "承認を待っています。承認されると使えるようになります。"
            case .userCancelled:
                break
            @unknown default:
                break
            }
        } catch {
            message = "手続きができませんでした。通信の状態を確かめて、もう一度お試しください。"
        }
    }

    /// 購入を復元(機種変更・入れ直しのとき)
    func restore() async {
        guard !isBuying else { return }
        isBuying = true
        message = nil
        defer { isBuying = false }
        do {
            try await AppStore.sync()
        } catch {
            message = "復元できませんでした。通信の状態を確かめて、もう一度お試しください。"
            return
        }
        await refresh()
        if unlocked {
            message = "購入を復元しました。"
            showPaywall = false
        } else {
            message = "復元できる購入が見つかりませんでした。"
        }
    }
}
