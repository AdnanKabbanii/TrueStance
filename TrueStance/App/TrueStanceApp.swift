import SwiftUI

@main
struct TrueStanceApp: App {
    @StateObject private var hub = SensorHub()
    @StateObject private var store = AlignmentStore()

    var body: some Scene {
        WindowGroup {
            TabView {
                AlignHomeView()
                    .tabItem { Label("Align", systemImage: "car.side") }
                HistoryView()
                    .tabItem { Label("History", systemImage: "clock.arrow.circlepath") }
                LabView()
                    .tabItem { Label("Lab", systemImage: "flask") }
            }
            .tint(Theme.green)
            .preferredColorScheme(.dark)
            .environmentObject(hub)
            .environmentObject(store)
            .onAppear {
                hub.start()
                Feedback.shared.voiceEnabled = store.voiceEnabled
            }
        }
    }
}

struct CaptureButton: View {
    @EnvironmentObject var hub: SensorHub
    let title: String
    let label: String
    let onCapture: (Capture) -> Void

    var body: some View {
        VStack(spacing: 8) {
            switch hub.captureState {
            case .idle:
                Button {
                    hub.capture(label: label, completion: onCapture)
                } label: {
                    Text(title).font(.headline).frame(maxWidth: .infinity, minHeight: 44)
                }
                .buttonStyle(.borderedProminent)
                .disabled(!hub.live.initialized)
                if !hub.live.initialized {
                    Text("Set the phone down and leave it still for ~4 s to learn the gyro bias.")
                        .font(.caption).foregroundStyle(.secondary)
                }
            case .waitingForStill(let l):
                ProgressView("\(l): hold still…")
                Button("Cancel", role: .cancel) { hub.cancelCapture() }
            case .collecting(let l, let p):
                ProgressView("\(l): measuring", value: p)
                Button("Cancel", role: .cancel) { hub.cancelCapture() }
            }
        }
        .padding(.vertical, 4)
    }
}

struct StillBadge: View {
    let live: LiveSnapshot

    var body: some View {
        HStack(spacing: 6) {
            Circle().fill(live.isStill ? Color.green : Color.orange).frame(width: 10, height: 10)
            Text(verbatim: live.isStill ? "Still \(fmt(live.stillSeconds, 1)) s" : "Moving")
                .monospacedDigit()
        }
    }
}
