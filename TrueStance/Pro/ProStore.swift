import StoreKit

/// One-time "TrueStance Pro" purchase (non-consumable) via StoreKit 2.
@MainActor
final class ProStore: ObservableObject {
    static let productID = "com.kabbani.truestance.pro"

    @Published private(set) var isPro = false
    @Published private(set) var product: Product?
    @Published private(set) var busy = false
    @Published private(set) var loadFailed = false
    @Published private(set) var isTestBuild = false
    @Published private(set) var testUnlock = UserDefaults.standard.bool(forKey: "testProUnlock")
    @Published var message: String?

    private var ownsPurchase = false

    init() {
        Task { [weak self] in
            for await update in Transaction.updates {
                await self?.handle(update)
            }
        }
        Task { [weak self] in
            await self?.detectTestBuild()
            await self?.refresh()
        }
    }

    func setTestUnlock(_ on: Bool) {
        guard isTestBuild else { return }
        testUnlock = on
        UserDefaults.standard.set(on, forKey: "testProUnlock")
        applyEntitlement()
    }

    private func detectTestBuild() async {
        #if DEBUG
        isTestBuild = true
        #else
        if case .verified(let app)? = try? await AppTransaction.shared {
            isTestBuild = app.environment != .production
        }
        #endif
        applyEntitlement()
    }

    private func applyEntitlement() {
        isPro = ownsPurchase || (isTestBuild && testUnlock)
    }

    func refresh() async {
        await loadProduct()
        await updateEntitlement()
    }

    func purchase() async {
        guard let product else {
            message = "The store isn't available right now. Check your connection and try again."
            await loadProduct()
            return
        }
        busy = true
        defer { busy = false }
        do {
            switch try await product.purchase() {
            case .success(let verification):
                if case .verified(let transaction) = verification {
                    await transaction.finish()
                    await updateEntitlement()
                } else {
                    message = "The purchase couldn't be verified. You haven't been charged."
                }
            case .pending:
                message = "Your purchase is waiting for approval."
            case .userCancelled:
                break
            @unknown default:
                break
            }
        } catch {
            message = error.localizedDescription
        }
    }

    func restore() async {
        busy = true
        defer { busy = false }
        do {
            try await AppStore.sync()
        } catch {
            message = error.localizedDescription
            return
        }
        await updateEntitlement()
        if !isPro { message = "No previous purchase was found for this Apple ID." }
    }

    private func loadProduct() async {
        if let found = try? await Product.products(for: [Self.productID]).first {
            product = found
            loadFailed = false
        } else {
            loadFailed = product == nil
        }
    }

    private func updateEntitlement() async {
        var owned = false
        for await entitlement in Transaction.currentEntitlements {
            if case .verified(let t) = entitlement, t.productID == Self.productID, t.revocationDate == nil {
                owned = true
            }
        }
        ownsPurchase = owned
        applyEntitlement()
    }

    private func handle(_ update: VerificationResult<Transaction>) async {
        guard case .verified(let transaction) = update else { return }
        await transaction.finish()
        await updateEntitlement()
    }
}
