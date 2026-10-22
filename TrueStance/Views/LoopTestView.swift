import SwiftUI

struct LoopTestView: View {
    @EnvironmentObject var hub: SensorHub
    @State private var stations = 2
    @State private var captures: [Capture] = []
    @State private var results: [LoopResult] = []

    private var sequence: [String] { (1...stations).map { "S\($0)" } + ["S1"] }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Text("""
                    Tape 2–4 straight edges to the floor a few metres apart. Keep the phone \
                    pointing the same way throughout. Visit S1 → … → SN → S1, pressing the \
                    phone against each edge.
                    """)
                    .font(.callout)
                    Stepper("Stations: \(stations)", value: $stations, in: 2...4)
                        .disabled(!captures.isEmpty || !results.isEmpty)
                }

                Section("Loop \(results.count + 1)") {
                    Text(sequence.enumerated().map { i, s in
                        i < captures.count ? "✓\(s)" : (i == captures.count ? "[\(s)]" : s)
                    }.joined(separator: " → "))
                    .monospaced()

                    let label = sequence[captures.count]
                    let closing = captures.count == stations
                    CaptureButton(title: closing ? "Capture \(label) again (closure)" : "Capture \(label)",
                                  label: closing ? "S1_close" : label) { c in
                        captures.append(c)
                        if captures.count == sequence.count { finishLoop() }
                    }
                    if !captures.isEmpty {
                        Button("Undo last capture") { captures.removeLast() }
                        Button("Abort loop", role: .destructive) { captures.removeAll() }
                    }
                }

                if let last = results.last { lastLoopSection(last) }
                if results.count >= 2 { summarySection }

                if !results.isEmpty {
                    Section {
                        Button("Clear all loops", role: .destructive) {
                            results.removeAll()
                            captures.removeAll()
                        }
                    }
                }
            }
            .navigationTitle("Loop test (toe)")
        }
    }

    private func finishLoop() {
        defer { captures.removeAll() }
        guard let r = LoopResult(captures: captures) else { return }
        results.append(r)
        hub.addMarker("loop_done closure_own=\(fmt(r.ownClosure, 4)) closure_cm=\(fmt(r.cmClosure, 4))")
        FileStore.appendResult(["loop", "stations=\(stations)",
                                "dur=\(fmt(r.duration, 1))",
                                "closure_own=\(fmt(r.ownClosure, 5))",
                                "closure_cm=\(fmt(r.cmClosure, 5))"]
                               + r.ownCorrected.enumerated().map { "S\($0.offset + 2)_own=\(fmt($0.element, 5))" }
                               + r.cmCorrected.enumerated().map { "S\($0.offset + 2)_cm=\(fmt($0.element, 5))" })
    }

    private func lastLoopSection(_ r: LoopResult) -> some View {
        Section("Last loop") {
            row("Duration", "\(fmt(r.duration, 1)) s")
            row("Closure (own / CM)", "\(fmt(r.ownClosure, 4))° / \(fmt(r.cmClosure, 4))°")
            row("Peak rate / max rotation", "\(fmt(r.maxTransitDPS, 0)) °/s / \(fmt(r.maxTransitRotationDeg, 0))°")
            ForEach(r.ownCorrected.indices, id: \.self) { i in
                row("S\(i + 2) vs S1 (own, corrected)", "\(fmt(r.ownCorrected[i], 4))°")
            }
            if abs(r.ownClosure) > 0.1 {
                Label("Closure over 0.1°. Redo this loop.",
                      systemImage: "exclamationmark.triangle.fill").foregroundStyle(.orange)
            }
        }
    }

    private var summarySection: some View {
        Section("All loops (\(results.count))") {
            ForEach(0..<(stations - 1), id: \.self) { i in
                VStack(alignment: .leading, spacing: 2) {
                    Text("S\(i + 2) vs S1").font(.subheadline.bold())
                    row("Own, corrected", "\(fmtPM(meanStd(results.map { $0.ownCorrected[i] }), 4))°")
                    row("Own, raw", "\(fmtPM(meanStd(results.map { $0.ownRaw[i] }), 4))°")
                    row("CoreMotion, corrected", "\(fmtPM(meanStd(results.map { $0.cmCorrected[i] }), 4))°")
                }
            }
            row("Closure own (mean |x|)", "\(fmt(meanAbs(results.map(\.ownClosure)), 4))°")
            verdict
        }
    }

    @ViewBuilder private var verdict: some View {
        let worst = (0..<(stations - 1)).map { i in meanStd(results.map { $0.ownCorrected[i] }).std }.max() ?? .infinity
        if results.count < 5 {
            Text("Do at least 5 loops for a verdict.").foregroundStyle(.secondary)
        } else if worst <= 0.03 {
            Label("GO: σ \(fmt(worst, 4))° ≤ 0.03°",
                  systemImage: "checkmark.seal.fill").foregroundStyle(.green)
        } else {
            Label("NO-GO: σ \(fmt(worst, 4))° > 0.03°", systemImage: "xmark.octagon.fill")
                .foregroundStyle(.red)
        }
    }

    private func meanAbs(_ xs: [Double]) -> Double {
        xs.isEmpty ? 0 : xs.map { abs($0) }.reduce(0, +) / Double(xs.count)
    }

    private func row(_ k: String, _ v: String) -> some View {
        HStack { Text(k); Spacer(); Text(v).monospacedDigit().foregroundStyle(.secondary) }
    }
}
