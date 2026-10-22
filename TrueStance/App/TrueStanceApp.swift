import SwiftUI

@main
struct TrueStanceApp: App {
    @StateObject private var hub = SensorHub()

    var body: some Scene {
        WindowGroup {
            TabView {
                LiveView()
                    .tabItem { Label("Live", systemImage: "gauge.with.dots.needle.33percent") }
                FlipTestView()
                    .tabItem { Label("Flip", systemImage: "arrow.triangle.2.circlepath") }
                LoopTestView()
                    .tabItem { Label("Loop", systemImage: "point.3.connected.trianglepath.dotted") }
                RecordView()
                    .tabItem { Label("Record", systemImage: "record.circle") }
                FilesView()
                    .tabItem { Label("Files", systemImage: "folder") }
            }
            .environmentObject(hub)
            .onAppear { hub.start() }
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
