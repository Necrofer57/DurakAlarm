import Foundation
import StoreKit
import Security
import Observation

/// StoreKit 2 subscription and lifetime Pro plans.
enum ProPlan: String, CaseIterable, Identifiable, Sendable {
    case yearly
    case monthly
    case lifetime

    var id: String { rawValue }

    var productID: String {
        switch self {
        case .yearly: return "com.durakalarm.pro.yearly"
        case .monthly: return "com.durakalarm.pro.monthly"
        case .lifetime: return "com.durakalarm.pro.lifetime"
        }
    }

    var title: String {
        switch self {
        case .yearly: return "Yıllık Pro"
        case .monthly: return "Aylık Pro"
        case .lifetime: return "Ömür Boyu Pro"
        }
    }

    var periodDisplayName: String {
        switch self {
        case .yearly: return "1 Yıl"
        case .monthly: return "1 Ay"
        case .lifetime: return "Tek Seferlik"
        }
    }

    var shortPeriodUnit: String {
        switch self {
        case .yearly: return "yıl"
        case .monthly: return "ay"
        case .lifetime: return ""
        }
    }

    var defaultSubtitle: String {
        switch self {
        case .yearly: return "Yıllık faturalandırılır • İstediğin zaman iptal et"
        case .monthly: return "Aylık faturalandırılır • İstediğin zaman iptal et"
        case .lifetime: return "Tek seferlik ödeme, abonelik yok"
        }
    }

    var badge: String? {
        switch self {
        case .yearly: return "EN POPÜLER"
        case .monthly: return nil
        case .lifetime: return "TEK SEFERLİK"
        }
    }

    var fallbackPrice: String {
        switch self {
        case .yearly: return "349,99 ₺ / yıl"
        case .monthly: return "49,99 ₺ / ay"
        case .lifetime: return "799,99 ₺"
        }
    }
}

/// Keychain-backed monthly free alarm usage store (persists across reinstalls, resets each calendar month).
private enum MonthlyQuotaKeychain {
    private static let service = "com.durakalarm.quota"
    private static let account = "monthlyAlarmUsage"
    private static let fallbackDefaultsKey = "durakalarm.monthlyQuotaFallback"

    static func currentMonthKey(for date: Date = Date()) -> String {
        let components = Calendar.current.dateComponents([.year, .month], from: date)
        let year = components.year ?? 2026
        let month = components.month ?? 1
        return String(format: "%04d-%02d", year, month)
    }

    static func readCount(for date: Date = Date()) -> Int {
        let targetMonth = currentMonthKey(for: date)
        guard let raw = readRawString() ?? UserDefaults.standard.string(forKey: fallbackDefaultsKey) else {
            return 0
        }
        let parts = raw.split(separator: ":", maxSplits: 1).map(String.init)
        guard parts.count == 2, parts[0] == targetMonth, let count = Int(parts[1]) else {
            return 0
        }
        return max(0, count)
    }

    static func writeCount(_ count: Int, for date: Date = Date()) {
        let value = "\(currentMonthKey(for: date)):\(max(0, count))"
        UserDefaults.standard.set(value, forKey: fallbackDefaultsKey)
        writeRawString(value)
    }

    private static func readRawString() -> String? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]
        var result: AnyObject?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        guard status == errSecSuccess, let data = result as? Data else {
            return nil
        }
        return String(data: data, encoding: .utf8)
    }

    private static func writeRawString(_ value: String) {
        guard let data = value.data(using: .utf8) else { return }

        let baseQuery: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]

        let attributes: [String: Any] = [
            kSecValueData as String: data
        ]

        let updateStatus = SecItemUpdate(baseQuery as CFDictionary, attributes as CFDictionary)
        if updateStatus == errSecItemNotFound {
            var addQuery = baseQuery
            addQuery[kSecValueData as String] = data
            addQuery[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
            SecItemAdd(addQuery as CFDictionary, nil)
        }
    }
}

/// Manages StoreKit 2 entitlements, purchases, and the monthly free alarm quota.
@Observable
final class SubscriptionManager {
    /// Master toggle for paid Pro subscriptions and limits.
    /// Flip to `true` when ready to enable StoreKit 2 paywalls and quotas.
    nonisolated static let isMonetizationEnabled = false
    static let freeAlarmsPerMonth = 1

    private static var isRunningInPreviews: Bool {
        ProcessInfo.processInfo.environment["XCODE_RUNNING_FOR_PREVIEWS"] == "1"
    }

    var isPro: Bool = false
    var isLifetimePro: Bool = false
    var freeAlarmsUsedThisMonth: Int = 0
    var products: [String: Product] = [:]
    var introOfferEligibleProductIDs: Set<String> = []
    var isLoadingProducts: Bool = false
    var isPurchasing: Bool = false
    var statusMessage: String?
    var productLoadError: String?

    var hasLoadedProducts: Bool {
        !products.isEmpty
    }

    #if DEBUG
    var debugProOverride: Bool?
    #endif

    @ObservationIgnored private var transactionListenerTask: Task<Void, Never>?
    @ObservationIgnored private var hasStarted = false

    var hasProAccess: Bool {
        guard Self.isMonetizationEnabled else { return true }
        #if DEBUG
        return debugProOverride ?? isPro
        #else
        return isPro
        #endif
    }

    var remainingFreeAlarms: Int {
        if hasProAccess { return Int.max }
        return max(0, Self.freeAlarmsPerMonth - freeAlarmsUsedThisMonth)
    }

    var canArmNewAlarm: Bool {
        hasProAccess || remainingFreeAlarms > 0
    }

    func canAddFavorite(currentCount: Int) -> Bool {
        hasProAccess || currentCount < FavoriteStopsStore.maxFreeFavorites
    }

    init() {
        if Self.isMonetizationEnabled && !Self.isRunningInPreviews {
            freeAlarmsUsedThisMonth = MonthlyQuotaKeychain.readCount()
        }
    }

    deinit {
        transactionListenerTask?.cancel()
    }

    /// Starts StoreKit 2 transaction observation, refreshes entitlements, and loads products.
    func start() {
        guard Self.isMonetizationEnabled, !hasStarted, !Self.isRunningInPreviews else { return }
        hasStarted = true

        freeAlarmsUsedThisMonth = MonthlyQuotaKeychain.readCount()

        transactionListenerTask = Task { [weak self] in
            for await verificationResult in Transaction.updates {
                guard let self else { break }
                if case .verified(let transaction) = verificationResult {
                    await transaction.finish()
                    await self.refreshEntitlements()
                }
            }
        }

        Task { [weak self] in
            await self?.refreshEntitlements()
            await self?.loadProducts()
        }
    }

    /// Loads StoreKit 2 product metadata and intro offer eligibility for Pro plans.
    func loadProducts() async {
        guard Self.isMonetizationEnabled, !Self.isRunningInPreviews else { return }
        productLoadError = nil
        isLoadingProducts = true
        defer { isLoadingProducts = false }

        do {
            let fetched = try await Product.products(for: ProPlan.allCases.map(\.productID))
            var mapped: [String: Product] = [:]
            var eligibleIDs: Set<String> = []

            for product in fetched {
                mapped[product.id] = product
                if let subscription = product.subscription,
                   subscription.introductoryOffer?.paymentMode == .freeTrial,
                   await subscription.isEligibleForIntroOffer {
                    eligibleIDs.insert(product.id)
                }
            }

            products = mapped
            introOfferEligibleProductIDs = eligibleIDs
            if mapped.isEmpty {
                productLoadError = "App Store fiyatları şu an alınamadı. Bağlantınızı kontrol edip yeniden deneyin."
            }
        } catch {
            productLoadError = "App Store fiyatları şu an alınamadı. Bağlantınızı kontrol edip yeniden deneyin."
        }
    }

    func isEligibleForFreeTrial(for plan: ProPlan) -> Bool {
        introOfferEligibleProductIDs.contains(plan.productID)
    }

    func freeTrialLabel(for plan: ProPlan) -> String? {
        guard isEligibleForFreeTrial(for: plan),
              let introOffer = products[plan.productID]?.subscription?.introductoryOffer,
              introOffer.paymentMode == .freeTrial else {
            return nil
        }

        let unitText: String
        switch introOffer.period.unit {
        case .day: unitText = "gün"
        case .week: unitText = "hafta"
        case .month: unitText = "ay"
        case .year: unitText = "yıl"
        @unknown default: unitText = ""
        }
        guard !unitText.isEmpty else { return nil }
        return "\(introOffer.period.value) \(unitText)"
    }

    func displayPriceWithPeriod(for plan: ProPlan) -> String {
        guard let product = products[plan.productID] else {
            return plan.fallbackPrice
        }
        guard plan != .lifetime else {
            return product.displayPrice
        }
        if let period = product.subscription?.subscriptionPeriod {
            let unitText: String
            switch period.unit {
            case .year: unitText = "yıl"
            case .month: unitText = "ay"
            case .week: unitText = "hafta"
            case .day: unitText = "gün"
            @unknown default: unitText = ""
            }
            if !unitText.isEmpty {
                return period.value > 1
                    ? "\(product.displayPrice) / \(period.value) \(unitText)"
                    : "\(product.displayPrice) / \(unitText)"
            }
        }
        return plan.shortPeriodUnit.isEmpty
            ? product.displayPrice
            : "\(product.displayPrice) / \(plan.shortPeriodUnit)"
    }

    func subtitle(for plan: ProPlan) -> String {
        guard plan == .yearly else {
            return plan.defaultSubtitle
        }
        var parts: [String] = []
        if let trial = freeTrialLabel(for: plan) {
            parts.append("\(trial) ücretsiz dene")
        }
        if let product = products[plan.productID] {
            let monthly = (product.price / Decimal(12)).formatted(product.priceFormatStyle)
            parts.append("Aylık ~\(monthly)")
        }
        return parts.isEmpty ? plan.defaultSubtitle : parts.joined(separator: " • ")
    }

    func ctaTitle(for plan: ProPlan) -> String {
        if let trial = freeTrialLabel(for: plan) {
            return "\(trial) Ücretsiz Başlat"
        }
        switch plan {
        case .yearly: return "Yıllık Pro'ya Geç"
        case .monthly: return "Aylık Pro'ya Geç"
        case .lifetime: return "Ömür Boyu Satın Al"
        }
    }

    func billingDisclosure(for plan: ProPlan) -> String {
        if plan == .lifetime {
            return "Tek seferlik \(displayPriceWithPeriod(for: plan)) ödemedir. Otomatik olarak yenilenmez."
        }
        let price = displayPriceWithPeriod(for: plan)
        if let trial = freeTrialLabel(for: plan) {
            return "Önce \(trial) ücretsiz deneme başlar; deneme bitiminden en az 24 saat önce iptal edilmezse \(price) üzerinden otomatik olarak yenilenir. Aboneliğinizi dilediğiniz zaman iPhone Ayarlar > Apple Hesabı > Abonelikler bölümünden yönetebilir veya iptal edebilirsiniz."
        }
        return "Ödeme, satın alma onaylandığında Apple Hesabınızdan tahsil edilir (\(price)). Abonelik, mevcut dönemin bitiminden en az 24 saat önce iptal edilmediği sürece otomatik olarak yenilenir. Aboneliğinizi iPhone Ayarlar > Apple Hesabı > Abonelikler bölümünden yönetebilir veya iptal edebilirsiniz."
    }

    /// Purchases the selected StoreKit 2 plan and updates Pro status.
    func purchase(_ plan: ProPlan) async -> Bool {
        statusMessage = nil
        if products[plan.productID] == nil {
            await loadProducts()
        }
        guard let product = products[plan.productID] else {
            #if DEBUG
            statusMessage = "StoreKit ürünleri App Store Connect veya StoreKit yapılandırma dosyası gerektirir. Test etmek için Ayarlar > Test Araçları'ndan Pro modunu açabilirsiniz."
            #else
            statusMessage = "Ürün bilgileri şu an yüklenemedi. Lütfen internet bağlantınızı kontrol edip tekrar deneyin."
            #endif
            return false
        }

        isPurchasing = true
        defer { isPurchasing = false }

        do {
            let result = try await product.purchase()
            switch result {
            case .success(let verification):
                switch verification {
                case .verified(let transaction):
                    await transaction.finish()
                    await refreshEntitlements()
                    statusMessage = "DurakAlarm Pro aktif edildi! İyi yolculuklar."
                    return true
                case .unverified:
                    statusMessage = "Satın alma doğrulanamadı."
                    return false
                }
            case .userCancelled:
                return false
            case .pending:
                statusMessage = "Satın alma onay bekliyor."
                return false
            @unknown default:
                return false
            }
        } catch {
            statusMessage = "Satın alma tamamlanamadı: \(error.localizedDescription)"
            return false
        }
    }

    /// Restores active StoreKit 2 purchases and subscriptions.
    func restorePurchases() async {
        statusMessage = nil
        isPurchasing = true
        defer { isPurchasing = false }

        do {
            try await AppStore.sync()
            await refreshEntitlements()
            statusMessage = isPro
                ? "Satın almalarınız başarıyla geri yüklendi."
                : "Hesabınızda aktif bir Pro abonelik bulunamadı."
        } catch {
            statusMessage = "Geri yükleme başarısız oldu: \(error.localizedDescription)"
        }
    }

    /// Refreshes entitlements after the system Offer Code Redemption sheet finishes.
    /// Returns a user-facing alert message if Pro was newly activated or an error occurred.
    func handleOfferCodeRedemption(
        result: Result<Void, any Error>,
        wasProBeforeRedemption: Bool
    ) async -> String? {
        switch result {
        case .success:
            await refreshEntitlements()
            if !wasProBeforeRedemption && isPro {
                let message = "Promosyon kodunuz uygulandı ve DurakAlarm Pro aktif edildi! İyi yolculuklar."
                statusMessage = message
                return message
            }
            return nil
        case .failure(let error):
            if let storeKitError = error as? StoreKitError, case .userCancelled = storeKitError {
                return nil
            }
            if error is CancellationError {
                return nil
            }
            let message = "Promosyon kodu kullanılamadı: \(error.localizedDescription)"
            statusMessage = message
            return message
        }
    }

    /// Refreshes active Pro status from StoreKit 2 current entitlements.
    func refreshEntitlements() async {
        let validIDs = Set(ProPlan.allCases.map(\.productID))
        var activePro = false
        var activeLifetime = false

        for await entitlement in Transaction.currentEntitlements {
            if case .verified(let transaction) = entitlement,
               validIDs.contains(transaction.productID),
               transaction.revocationDate == nil {
                let isNotExpired = transaction.expirationDate.map { $0 > Date() } ?? true
                if isNotExpired {
                    activePro = true
                    if transaction.productID == ProPlan.lifetime.productID {
                        activeLifetime = true
                    }
                }
            }
        }
        isPro = activePro
        isLifetimePro = activeLifetime
    }

    /// Consumes 1 free monthly alarm in Keychain when a free user completes an alarm trip.
    func recordCompletedFreeAlarm() {
        guard Self.isMonetizationEnabled, !hasProAccess else { return }
        let current = MonthlyQuotaKeychain.readCount()
        let updated = current + 1
        MonthlyQuotaKeychain.writeCount(updated)
        freeAlarmsUsedThisMonth = updated
    }

    #if DEBUG
    func debugResetMonthlyQuota() {
        MonthlyQuotaKeychain.writeCount(0)
        freeAlarmsUsedThisMonth = 0
    }

    func debugSetPro(_ enabled: Bool?) {
        debugProOverride = enabled
    }
    #endif
}
