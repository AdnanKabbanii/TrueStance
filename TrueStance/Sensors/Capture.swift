import Foundation
import simd

struct Capture: Identifiable {
    let id = UUID()
    let label: String
    let time: TimeInterval
    let q: Quat
    let cmYawDeg: Double
    let down: Vec3
    let tiltNoiseDeg: Double
    let transitPeakDPS: Double
    let transitRotationDeg: Double
    let samples: Int

    var tilt: (x: Double, y: Double) { tiltDegrees(down: down) }
}

final class CaptureCollector {
    enum Phase: Equatable { case waitingForStill, collecting(progress: Double) }

    let label: String
    let settle: TimeInterval
    let duration: TimeInterval

    private(set) var phase: Phase = .waitingForStill
    private var start: TimeInterval?
    private var downSum = Vec3(0, 0, 0)
    private var qSum = simd_double4(0, 0, 0, 0)
    private var qRef: Quat?
    private var cmYawRef: Double?
    private var cmYawSum = 0.0
    private var cmCount = 0
    private var tiltStats = RunningStats()
    private var count = 0

    init(label: String, settle: TimeInterval = 0.8, duration: TimeInterval = 2.0) {
        self.label = label
        self.settle = settle
        self.duration = duration
    }

    func step(estimator e: AttitudeEstimator, accel: Vec3) -> Capture? {
        let t = e.lastTime
        guard e.initialized, e.isStill, let since = e.stillSince, t - since >= settle else {
            restart()
            return nil
        }
        if start == nil { start = t }
        let elapsed = t - start!

        let down = simd_normalize(accel)
        downSum += down
        tiltStats.add(tiltDegrees(down: down).x)

        let qv = e.q.vector
        if let ref = qRef {
            qSum += simd_dot(qv, ref.vector) < 0 ? -qv : qv
        } else {
            qRef = e.q
            qSum += qv
        }
        count += 1
        phase = .collecting(progress: min(elapsed / duration, 1))

        guard elapsed >= duration, count > 20 else { return nil }
        let qMean = Quat(vector: simd_normalize(qSum))
        return Capture(
            label: label,
            time: start! + elapsed / 2,
            q: qMean,
            cmYawDeg: cmCount > 0 ? cmYawSum / Double(cmCount) : .nan,
            down: simd_normalize(downSum),
            tiltNoiseDeg: tiltStats.std,
            transitPeakDPS: e.transitPeakDPS,
            transitRotationDeg: e.transitRotationDeg,
            samples: count
        )
    }

    func addCoreMotionYaw(_ yawDeg: Double) {
        guard start != nil else { return }
        if let ref = cmYawRef {
            cmYawSum += ref + wrapDegrees(yawDeg - ref)
        } else {
            cmYawRef = yawDeg
            cmYawSum += yawDeg
        }
        cmCount += 1
    }

    private func restart() {
        phase = .waitingForStill
        start = nil
        downSum = Vec3(0, 0, 0)
        qSum = simd_double4(0, 0, 0, 0)
        qRef = nil
        cmYawRef = nil
        cmYawSum = 0
        cmCount = 0
        tiltStats = RunningStats()
        count = 0
    }
}
