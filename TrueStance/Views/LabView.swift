import SwiftUI

/// Sensor tests used to validate accuracy. Hidden behind the developer toggle in More.
struct LabView: View {
    var body: some View {
        List {
            Section {
                link("Live sensors", "gauge.with.dots.needle.33percent") { LiveView() }
                link("Flip test", "arrow.triangle.2.circlepath") { FlipTestView() }
                link("Loop test", "point.3.connected.trianglepath.dotted") { LoopTestView() }
                link("Record", "record.circle") { RecordView() }
                link("Files", "folder") { FilesView() }
            } footer: {
                Text("Sensor tests used to validate accuracy. Not needed for a normal alignment check.")
            }
        }
        .navigationTitle("Lab")
    }

    private func link<D: View>(_ title: String, _ icon: String, @ViewBuilder _ destination: @escaping () -> D) -> some View {
        NavigationLink {
            destination()
        } label: {
            Label(title, systemImage: icon)
        }
    }
}
