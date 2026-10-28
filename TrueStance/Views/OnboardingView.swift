import SwiftUI

struct OnboardingView: View {
    let onFinish: () -> Void

    @State private var page = 0

    private let pages: [(icon: String, title: String, text: String)] = [
        ("car.side", "Check your alignment in minutes",
         "TrueStance uses your iPhone's motion sensors to estimate camber and toe at each wheel. No equipment needed."),
        ("figure.walk", "Walk around the car",
         "Park on level ground and take the phone case off. The app guides you to each rim and captures automatically. It takes about three minutes."),
        ("exclamationmark.shield", "A check, not a certificate",
         "TrueStance shows whether something has likely moved. It is not a substitute for a shop's alignment rack. Damaged or dirty rims and a sloped floor can skew readings. Your first full check is free."),
    ]

    private var isLast: Bool { page == pages.count - 1 }

    var body: some View {
        VStack(spacing: 0) {
            TabView(selection: $page) {
                ForEach(0..<pages.count, id: \.self) { i in
                    VStack(spacing: 22) {
                        Spacer()
                        if i == 0 {
                            LevelMark(size: 96)
                        } else {
                            Image(systemName: pages[i].icon)
                                .font(.system(size: 64))
                                .foregroundStyle(i == 2 ? Theme.amber : Theme.green)
                        }
                        Text(pages[i].title).font(.title.bold()).multilineTextAlignment(.center)
                        Text(pages[i].text)
                            .font(.body)
                            .foregroundStyle(Theme.muted)
                            .multilineTextAlignment(.center)
                        Spacer()
                        Spacer()
                    }
                    .padding(.horizontal, 28)
                    .tag(i)
                }
            }
            .tabViewStyle(.page(indexDisplayMode: .always))

            Button {
                if isLast {
                    onFinish()
                } else {
                    withAnimation { page += 1 }
                }
            } label: {
                Text(isLast ? "I understand, let's go" : "Continue")
            }
            .buttonStyle(PrimaryButtonStyle())
            .padding(.horizontal, 20)
            .padding(.bottom, 24)
        }
        .background(Theme.bg.ignoresSafeArea())
        .preferredColorScheme(.dark)
    }
}
