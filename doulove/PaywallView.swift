import SwiftUI

struct PaywallView: View {
    @ObservedObject var storeManager: StoreKitManager

    private let gradientColors = [Color(red: 0.15, green: 0.02, blue: 0.22), Color(red: 0.05, green: 0.01, blue: 0.12)]
    private let accentGradient = LinearGradient(colors: [Color(red: 1.0, green: 0.31, blue: 0.53), Color(red: 0.82, green: 0.13, blue: 0.52)], startPoint: .topLeading, endPoint: .bottomTrailing)

    @State private var pulse = false

    var body: some View {
        ZStack {
            LinearGradient(gradient: Gradient(colors: gradientColors), startPoint: .topLeading, endPoint: .bottomTrailing)
                .ignoresSafeArea()

            VStack(spacing: 24) {
                Spacer()

                VStack(spacing: 8) {
                    Text("DouLove Premium")
                        .font(.largeTitle).fontWeight(.bold)
                        .foregroundStyle(.white)
                    Text("A more decadent pulse story awaits.")
                        .font(.body).foregroundColor(.white.opacity(0.75))
                }

                VStack(spacing: 16) {
                    benefitLabel(text: "See Your Ex-Analysis Result Now")
                    benefitLabel(text: "Unlock Unlimited Heart Rate Tests")
                    benefitLabel(text: "Remove All Hidden Limits")
                }
                .padding(.vertical, 12)

                if storeManager.isProcessing {
                    ProgressView()
                        .progressViewStyle(CircularProgressViewStyle(tint: .pink))
                        .scaleEffect(1.5)
                }

                Button(action: {
                    Task { await storeManager.purchase() }
                }) {
                    Text("Unlock My Result")
                        .fontWeight(.bold)
                        .frame(maxWidth: .infinity)
                        .padding()
                        .background(accentGradient)
                        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
                        .shadow(color: Color(red: 1, green: 0.15, blue: 0.6).opacity(0.25), radius: 20, x: 0, y: 10)
                }
                .buttonStyle(ScaleButtonStyle(pulse: $pulse))
                .disabled(storeManager.isProcessing)
                .onAppear { pulse = true }

                Text("Lifetime unlock • one charge • no hidden hooks")
                    .font(.footnote)
                    .foregroundColor(.white.opacity(0.7))
                    .multilineTextAlignment(.center)

                HStack(spacing: 24) {
                    Button("Restore Purchases") {
                        Task { await storeManager.restorePurchases() }
                    }
                    .font(.caption)
                    .foregroundColor(.white.opacity(0.6))

                    Link("Terms of Use", destination: URL(string: "https://github.com/Atom-mrbird/doulove/blob/main/TERMS_OF_USE.md")!)
                        .font(.caption)
                        .foregroundColor(.white.opacity(0.6))

                    Link("Privacy Policy", destination: URL(string: "https://github.com/Atom-mrbird/doulove/blob/main/PRIVACY_POLICY.md")!)
                        .font(.caption)
                        .foregroundColor(.white.opacity(0.6))
                }
                .padding(.top, 12)

                Spacer()
            }
            .padding(32)
        }
    }

    @ViewBuilder
    private func benefitLabel(text: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Circle()
                .fill(Color(red: 1, green: 0.38, blue: 0.66))
                .frame(width: 12, height: 12)
                .shadow(color: Color(red: 1, green: 0.09, blue: 0.61), radius: 8, x: 0, y: 0)
            Text(text)
                .font(.headline)
                .foregroundColor(.white)
                .multilineTextAlignment(.leading)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct ScaleButtonStyle: ButtonStyle {
    @Binding var pulse: Bool

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.98 : (pulse ? 1.02 : 1))
            .animation(.easeInOut(duration: 0.9).repeatForever(autoreverses: true), value: pulse)
    }
}
