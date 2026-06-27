import Foundation
import StoreKit
import Combine

@MainActor
final class StoreKitManager: ObservableObject {
    let objectWillChange = ObservableObjectPublisher()
    
    @Published private(set) var product: Product?
    @Published private(set) var isPremiumUnlocked = false
    @Published var isProcessing = false
    @Published private(set) var lastError: Error?

    private let premiumProductID = "solutions.postless.expulse.lifetime"
    private var listenerTask: Task<Void, Never>?

    init() {
        Task {
            await loadProduct()
            await updateTransactionListener()
        }
    }

    deinit {
        listenerTask?.cancel()
    }

    func purchase() async {
        guard let product else { return }
        isProcessing = true
        lastError = nil
        defer { isProcessing = false }

        do {
            let result = try await product.purchase()
            switch result {
            case .success(let verificationResult):
                await handleVerification(verificationResult)
            case .pending: break
            case .userCancelled: break
            @unknown default: break
            }
        } catch {
            lastError = error
        }
    }

    func restorePurchases() async {
        isProcessing = true
        lastError = nil
        defer { isProcessing = false }

        do {
            try await AppStore.sync()
        } catch {
            lastError = error
        }
    }

    private func loadProduct() async {
        do {
            let products = try await Product.products(for: [premiumProductID])
            product = products.first
        } catch {
            lastError = error
        }
    }

    private func updateTransactionListener() async {
        listenerTask?.cancel()
        listenerTask = Task { [weak self] in
            for await verification in Transaction.currentEntitlements {
                await self?.handleVerification(verification)
            }
        }
    }

    private func handleVerification(_ verification: VerificationResult<Transaction>) async {
        switch verification {
        case .verified(let transaction):
            guard transaction.productID == premiumProductID else { return }
            isPremiumUnlocked = true
            await transaction.finish()
        case .unverified(_, let error):
            lastError = error
        }
    }
}
