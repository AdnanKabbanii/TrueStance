import SwiftUI

struct PaywallView: View {
    @EnvironmentObject private var pro: ProStore
    @Environment(\.dismiss) private var dismiss

    private let features: [(icon: String, title: String, detail: String)] = [
        ("infinity", "Unlimited checks and history", "Check as often as you like and keep every result."),
        ("arrow.left.arrow.right", "Before and after", "See exactly how each wheel moved since your reference check."),
        ("doc.richtext", "PDF report for your mechanic", "A clean one-page report to share or print."),
        ("ruler", "Toe in millimetres", "The unit shops actually quote."),
        ("scope", "Repeatability score", "Know how much to trust a reading."),
        ("car.2", "Multiple cars", "Separate specs, history and reminders for each."),
        ("bell.badge", "Re-check reminders", "A nudge after a pothole, new tyres or every six months."),
    ]

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 22) {
                    VStack(spacing: 10) {
                        LevelMark(size: 64)
                        Text("TrueStance Pro").font(.largeTitle.bold())
                        Text("One purchase. Yours for good. No subscription.")
                            .font(.callout).foregroundStyle(Theme.muted)
                    }
                    .padding(.top, 8)

                    VStack(alignment: .leading, spacing: 16) {
                        ForEach(features, id: \.title) { f in
                            HStack(alignment: .top, spacing: 14) {
                                Image(systemName: f.icon)
                                    .font(.title3)
                                    .foregroundStyle(Theme.green)
                                    .frame(width: 30)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(f.title).font(.subheadline.bold())
                                    Text(f.detail).font(.caption).foregroundStyle(Theme.muted)
                                }
                            }
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .card()

                    VStack(spacing: 12) {
                        Button {
                            Task { await pro.purchase() }
                        } label: {
                            if pro.busy {
                                ProgressView().tint(.black)
                            } else if let product = pro.product {
                                Text("Unlock Pro · \(product.displayPrice)")
                            } else {
                                Text("Loading price…")
                            }
                        }
                        .buttonStyle(PrimaryButtonStyle())
                        .disabled(pro.busy || pro.product == nil)

                        if pro.loadFailed {
                            VStack(spacing: 8) {
                                Text("The price couldn't be loaded. Check your connection, or the purchase may not be set up in App Store Connect yet.")
                                    .font(.caption)
                                    .foregroundStyle(Theme.amber)
                                    .multilineTextAlignment(.center)
                                Button("Try again") { Task { await pro.refresh() } }
                                    .font(.subheadline)
                                if pro.isTestBuild {
                                    Button("Unlock Pro for testing") { pro.setTestUnlock(true) }
                                        .font(.subheadline.bold())
                                        .tint(Theme.green)
                                }
                            }
                        }

                        Button("Restore purchases") { Task { await pro.restore() } }
                            .font(.subheadline)
                            .disabled(pro.busy)

                        Text("Your first full check is always free. Payment is charged to your Apple ID once and can be restored on any device signed in with it.")
                            .font(.caption2)
                            .foregroundStyle(Theme.faint)
                            .multilineTextAlignment(.center)
                        HStack(spacing: 16) {
                            Link("Terms of Use", destination: Self.termsURL)
                            NavigationLink("Privacy") { PrivacyView() }
                        }
                        .font(.caption)
                    }
                }
                .padding(20)
            }
            .background(Theme.bg.ignoresSafeArea())
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button { dismiss() } label: { Image(systemName: "xmark") }
                        .accessibilityLabel("Close")
                }
            }
            .alert("TrueStance Pro", isPresented: Binding(get: { pro.message != nil },
                                                          set: { if !$0 { pro.message = nil } })) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(pro.message ?? "")
            }
            .task { if pro.product == nil { await pro.refresh() } }
            .onChange(of: pro.isPro) { _, owned in if owned { dismiss() } }
        }
        .preferredColorScheme(.dark)
    }

    private static let termsURL = URL(string: "https://www.apple.com/legal/internet-services/itunes/dev/stdeula/")!
}
