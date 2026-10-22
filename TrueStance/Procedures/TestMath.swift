import Foundation
import simd

struct FlipPair: Identifiable {
    let id = UUID()
    let a: Capture
    let b: Capture

    var surfaceX: Double { (a.tilt.x - b.tilt.x) / 2 }
    var surfaceY: Double { (a.tilt.y - b.tilt.y) / 2 }
    var offsetX: Double { (a.tilt.x + b.tilt.x) / 2 }
    var offsetY: Double { (a.tilt.y + b.tilt.y) / 2 }
}

struct LoopResult: Identifiable {
    let id = UUID()
    let date = Date()
    let ownRaw: [Double]
    let ownCorrected: [Double]
    let cmRaw: [Double]
    let cmCorrected: [Double]
    let ownClosure: Double
    let cmClosure: Double
    let duration: TimeInterval
    let maxTransitDPS: Double
    let maxTransitRotationDeg: Double

    init?(captures c: [Capture]) {
        guard c.count >= 3, let first = c.first, let last = c.last else { return nil }
        let span = last.time - first.time
        guard span > 0 else { return nil }

        func own(_ x: Capture) -> Double { wrapDegrees((x.q * first.q.inverse).twistZDegrees) }
        func cm(_ x: Capture) -> Double { wrapDegrees(x.cmYawDeg - first.cmYawDeg) }

        ownClosure = own(last)
        cmClosure = cm(last)
        let middle = c.dropFirst().dropLast()
        let oc = ownClosure, cc = cmClosure
        ownRaw = middle.map(own)
        cmRaw = middle.map(cm)
        ownCorrected = middle.map { own($0) - oc * ($0.time - first.time) / span }
        cmCorrected = middle.map { cm($0) - cc * ($0.time - first.time) / span }
        duration = span
        maxTransitDPS = c.dropFirst().map(\.transitPeakDPS).max() ?? 0
        maxTransitRotationDeg = c.dropFirst().map(\.transitRotationDeg).max() ?? 0
    }
}

func fmt(_ x: Double, _ digits: Int) -> String {
    x.isFinite ? String(format: "%.\(digits)f", x) : "—"
}

func fmtPM(_ ms: (mean: Double, std: Double), _ digits: Int) -> String {
    "\(fmt(ms.mean, digits)) ± \(fmt(ms.std, digits))"
}
