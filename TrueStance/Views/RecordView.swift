import SwiftUI

struct RecordView: View {
    @EnvironmentObject var hub: SensorHub
    @State private var label = "static"
    @State private var duration: TimeInterval = 0
    @State private var markerText = ""

    private struct Choice: Hashable { let name: String; let seconds: TimeInterval }
    private let durations = [
        Choice(name: "Until stopped", seconds: 0), Choice(name: "10 min", seconds: 600),
        Choice(name: "30 min", seconds: 1800), Choice(name: "2 h", seconds: 7200),
        Choice(name: "6 h", seconds: 21600),
    ]

    var body: some View {
        NavigationStack {
            Form {
                if let url = hub.recordingURL {
                    Section("Recording") {
                        Text(url.lastPathComponent).font(.footnote).monospaced()
                        Text("\(fmt(hub.recordingSeconds / 60, 1)) min · \(hub.recordingRows) rows")
                            .monospacedDigit()
                        StillBadge(live: hub.live)
                        HStack {
                            TextField("Marker text", text: $markerText)
                            Button("Mark") {
                                hub.addMarker(markerText.isEmpty ? "mark" : markerText)
                                markerText = ""
                            }
                        }
                        Button("Stop recording", role: .destructive) { hub.stopRecording() }
                    }
                } else {
                    Section("New recording") {
                        TextField("Label", text: $label)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                        Picker("Duration", selection: $duration) {
                            ForEach(durations, id: \.self) { Text($0.name).tag($0.seconds) }
                        }
                        Button("Start recording") {
                            hub.startRecording(label: label, autoStopAfter: duration > 0 ? duration : nil)
                        }
                        .buttonStyle(.borderedProminent)
                    }
                }

                Section("Static test (Allan variance)") {
                    Text("""
                    1. Plug in the phone and turn on Airplane Mode.
                    2. Lay it flat on a heavy table or concrete floor.
                    3. Record for 2–6 h with the app open. Don't touch it.
                    4. On your PC: python analysis/allan.py <file.csv>
                    """)
                    .font(.callout)
                }
            }
            .navigationTitle("Record")
        }
    }
}
