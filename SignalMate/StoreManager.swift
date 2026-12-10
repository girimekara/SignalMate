import Foundation
import StoreKit

/// Free / Pro limits defined by the product spec (2026-12-11).
/// The core search is free forever — the replaced app charged $4.99
/// up front while people were panicking over a lost device, and
/// refund demands filled its reviews. Pro only adds extras.
enum UnlockLimits {
    /// Free: save up to 3 devices. Pro: unlimited (nil).
    static func savedDeviceLimit(isPro: Bool) -> Int? { isPro ? nil : 3 }
    /// Free: last-seen time only. Pro: last-seen place on a map.
    static func canRecordLastSeenPlace(isPro: Bool) -> Bool { isPro }
    /// Free: visual meter only. Pro: beep + haptic feedback.
    static func canUseSoundFeedback(isPro: Bool) -> Bool { isPro }
}

/// StoreKit 2 manager for the one-time (non-consumable) Pro unlock, $4.99.
/// No subscription. The product must be registered in App Store Connect
/// (and in SignalMate.storekit for local testing) before purchase works.
/// Mirrors the TipMate StoreManager pattern.
@MainActor
final class StoreManager: ObservableObject {
    static let proProductID = "com.signalmate.pro.unlock"

    @Published private(set) var isPro = false
    @Published private(set) var product: Product?
    @Published var purchaseMessage: String?

    private var updatesTask: Task<Void, Never>? = nil

    init() {
        updatesTask = listenForTransactions()
        Task { await loadProduct() }
    }

    deinit {
        updatesTask?.cancel()
    }

    func loadProduct() async {
        do {
            let products = try await Product.products(for: [Self.proProductID])
            product = products.first
        } catch {
            purchaseMessage = error.localizedDescription
        }
        await refreshEntitlements()
    }

    func refreshEntitlements() async {
        var owned = false
        for await result in StoreKit.Transaction.currentEntitlements {
            if case .verified(let transaction) = result, transaction.productID == Self.proProductID {
                owned = true
            }
        }
        isPro = owned
    }

    func purchase() async {
        guard let product else {
            purchaseMessage = String(localized: "The Pro product is not available yet.")
            return
        }
        do {
            let result = try await product.purchase()
            switch result {
            case .success(let verification):
                if case .verified(let transaction) = verification {
                    await transaction.finish()
                    isPro = true
                }
            case .userCancelled, .pending:
                break
            @unknown default:
                break
            }
        } catch {
            purchaseMessage = error.localizedDescription
        }
    }

    func restorePurchases() async {
        do {
            try await AppStore.sync()
        } catch {
            purchaseMessage = error.localizedDescription
        }
        await refreshEntitlements()
    }

    private func listenForTransactions() -> Task<Void, Never> {
        Task(priority: .background) {
            for await result in StoreKit.Transaction.updates {
                if case .verified(let transaction) = result {
                    await transaction.finish()
                    await self.refreshEntitlements()
                }
            }
        }
    }
}
