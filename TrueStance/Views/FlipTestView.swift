import simd
import SwiftUI

struct FlipTestView: View {
    @EnvironmentObject var hub: SensorHub
    @State private var pendingA: Capture?
    @State private var pairs: [FlipPair] = []

    var body: some View {
        Group {
            List {
                Section {
                    Text("""
                    Press the phone against a straight edge taped to a table. Capture A, \
                    turn the phone 180° against the same edge, capture B. Repeat 10 times.
                    """)
                    .font(.callout)
                }

                Section("Next step") {
                    if let a = pendingA {
                        let turned = abs(wrapDegrees((hub.live.q * a.q.inverse).twistZDegrees))
                        let turnedOK = abs(turned - 180) <= 20
                        Text("A captured. Now turn the phone 180° against the same edge.")
                            .font(.callout)
                        HStack {
                            Text("Turned")
                            Spacer()
                            Text("\(Int(turned.rounded()))° of 180°")
                                .monospacedDigit()
                                .foregroundStyle(turnedOK ? .green : .orange)
                        }
                        ProgressView(value: min(turned, 180), total: 180)
                            .tint(turnedOK ? .green : .orange)
                        if turnedOK {
                            CaptureButton(title: "Capture B", label: "flip_B") { b in
                                let bTurn = abs(wrapDegrees((b.q * a.q.inverse).twistZDegrees))
                                guard abs(bTurn - 180) <= 20 else { return }
                                let p = FlipPair(a: a, b: b)
                                pairs.append(p)
                                pendingA = nil
                                hub.addMarker("flip_pair surfX=\(fmt(p.surfaceX, 4)) surfY=\(fmt(p.surfaceY, 4))")
                                FileStore.appendResult(["flip", "pair", fmt(p.surfaceX, 5), fmt(p.surfaceY, 5),
                                                        fmt(p.offsetX, 5), fmt(p.offsetY, 5)])
                            }
                        } else {
                            Text("Capture unlocks once the phone has turned about 180°.")
                                .font(.caption).foregroundStyle(.secondary)
                        }
                        Button("Discard A", role: .destructive) { pendingA = nil }
                    } else {
                        CaptureButton(title: "Capture A", label: "flip_A") { pendingA = $0 }
                    }
                }

                if !pairs.isEmpty {
                    Section("Summary (\(pairs.count) pairs, mean ± σ)") {
                        row("Surface tilt X", "\(fmtPM(meanStd(pairs.map(\.surfaceX)), 4))°")
                        row("Surface tilt Y", "\(fmtPM(meanStd(pairs.map(\.surfaceY)), 4))°")
                        row("Sensor offset X", "\(fmtPM(meanStd(pairs.map(\.offsetX)), 4))°")
                        row("Sensor offset Y", "\(fmtPM(meanStd(pairs.map(\.offsetY)), 4))°")
                        verdict
                    }
                    Section("Pairs") {
                        ForEach(pairs.reversed()) { p in
                            VStack(alignment: .leading) {
                                Text("surface X \(fmt(p.surfaceX, 4))°  Y \(fmt(p.surfaceY, 4))°")
                                Text("offset X \(fmt(p.offsetX, 4))°  Y \(fmt(p.offsetY, 4))°  noise \(fmt(p.a.tiltNoiseDeg, 4))°")
                                    .font(.caption).foregroundStyle(.secondary)
                            }
                            .monospacedDigit()
                        }
                    }
                    Section {
                        Button("Clear results", role: .destructive) { pairs.removeAll(); pendingA = nil }
                    }
                }
            }
            .navigationTitle("Flip test (camber)")
        }
    }

    @ViewBuilder private var verdict: some View {
        if pairs.count >= 5 {
            let worst = max(meanStd(pairs.map(\.surfaceX)).std, meanStd(pairs.map(\.surfaceY)).std)
            let pass = worst <= 0.02
            let title: String = pass ? "PASS: σ \(fmt(worst, 4))° ≤ 0.02°"
                                     : "FAIL: σ \(fmt(worst, 4))° > 0.02°"
            Label(title, systemImage: pass ? "checkmark.seal.fill" : "exclamationmark.triangle.fill")
                .foregroundStyle(pass ? .green : .orange)
        } else {
            Text("Need at least 5 pairs for a verdict.").foregroundStyle(.secondary)
        }
    }

    private func row(_ k: String, _ v: String) -> some View {
        HStack { Text(k); Spacer(); Text(v).monospacedDigit().foregroundStyle(.secondary) }
    }
}
