import Foundation
import simd

final class AttitudeEstimator {
    struct Config {
        var gyroJitterDPS = 0.35
        var gyroDriftDPS = 0.06
        var gyroDriftNoBiasDPS = 5.0
        var accelStdG = 0.004
        var window: TimeInterval = 1.0
        var biasMemory: TimeInterval = 180
        var biasSettle: TimeInterval = 1.0
        var biasCommitDelay: TimeInterval = 0.5
        var tiltGain = 0.05
        var steadyJitterDPS = 1.2
        var steadyDriftDPS = 1.0
        var steadyAccelStdG = 0.012
    }

    var config = Config()

    private(set) var q: Quat = .identity
    private(set) var initialized = false
    private(set) var bias = Vec3(0, 0, 0)
    private(set) var biasValid = false
    private(set) var isStill = false
    private(set) var stillSince: TimeInterval?
    private(set) var isSteady = false
    private(set) var steadySince: TimeInterval?
    private(set) var lastTime: TimeInterval = 0
    private(set) var transitPeakDPS = 0.0
    private(set) var transitRotationDeg = 0.0
    private(set) var verticalRotationDeg = 0.0

    private var gyroWin: [(t: TimeInterval, w: Vec3)] = []
    private var accelWin: [(t: TimeInterval, a: Vec3)] = []
    private var lastGyroT: TimeInterval?

    private struct Segment { var sum: Vec3; var count: Int; var end: TimeInterval }
    private var segments: [Segment] = []
    private var current: Segment?
    private var pending: [(t: TimeInterval, w: Vec3)] = []

    func reset() {
        q = .identity
        initialized = false
        bias = Vec3(0, 0, 0)
        biasValid = false
        isStill = false
        stillSince = nil
        isSteady = false
        steadySince = nil
        gyroWin.removeAll()
        accelWin.removeAll()
        lastGyroT = nil
        segments.removeAll()
        current = nil
        pending.removeAll()
        verticalRotationDeg = 0
        resetTransitStats()
    }

    func resetTransitStats() {
        transitPeakDPS = 0
        transitRotationDeg = 0
    }

    var meanDown: Vec3? {
        guard !accelWin.isEmpty else { return nil }
        let s = accelWin.reduce(Vec3(0, 0, 0)) { $0 + $1.a }
        return simd_normalize(s)
    }

    var yawDegrees: Double { q.twistZDegrees }

    func addAccel(_ a: Vec3, t: TimeInterval) {
        accelWin.append((t, a))
        while let f = accelWin.first, t - f.t > config.window { accelWin.removeFirst() }
    }

    func addGyro(_ wRaw: Vec3, t: TimeInterval) {
        lastTime = t
        gyroWin.append((t, wRaw))
        while let f = gyroWin.first, t - f.t > config.window { gyroWin.removeFirst() }

        updateStillness(t: t)

        if let last = lastGyroT, initialized {
            let dt = min(max(t - last, 0), 0.05)
            let w = wRaw - (biasValid ? bias : Vec3(0, 0, 0))
            let rate = simd_length(w)
            if rate > 1e-12 {
                verticalRotationDeg += q.act(w).z * dt * degPerRad
                q = (q * Quat(angle: rate * dt, axis: w / rate)).normalized
            }
            if !isStill {
                transitPeakDPS = max(transitPeakDPS, rate * degPerRad)
                transitRotationDeg += rate * dt * degPerRad
            }
        }
        lastGyroT = t

        if isStill, biasValid, let down = meanDown {
            if !initialized {
                q = Quat(from: down, to: Vec3(0, 0, -1)).normalized
                initialized = true
            } else {
                correctTilt(towards: down)
            }
        }
    }

    private func updateStillness(t: TimeInterval) {
        let span = (gyroWin.last?.t ?? 0) - (gyroWin.first?.t ?? 0)
        guard span >= config.window * 0.9, accelWin.count > 10 else {
            setStill(false, t: t)
            setSteady(false, t: t)
            return
        }
        let n = Double(gyroWin.count)
        let mean = gyroWin.reduce(Vec3(0, 0, 0)) { $0 + $1.w } / n
        let jitter = gyroWin.map { simd_length($0.w - mean) }.max() ?? .infinity

        var normStats = RunningStats()
        accelWin.forEach { normStats.add(simd_length($0.a)) }

        let driftLimit = (biasValid ? config.gyroDriftDPS : config.gyroDriftNoBiasDPS) / degPerRad
        let drift = simd_length(mean - (biasValid ? bias : Vec3(0, 0, 0)))

        let still = jitter < config.gyroJitterDPS / degPerRad
            && drift < driftLimit
            && normStats.std < config.accelStdG
        setStill(still, t: t)

        let steady = jitter < config.steadyJitterDPS / degPerRad
            && (!biasValid || drift < config.steadyDriftDPS / degPerRad)
            && normStats.std < config.steadyAccelStdG
        setSteady(steady || still, t: t)

        if still, let since = stillSince, t - since >= config.biasSettle, let w = gyroWin.last?.w {
            pending.append((t, w))
            while let p = pending.first, t - p.t >= config.biasCommitDelay {
                pending.removeFirst()
                var seg = current ?? Segment(sum: Vec3(0, 0, 0), count: 0, end: p.t)
                seg.sum += p.w
                seg.count += 1
                seg.end = p.t
                current = seg
            }
            recomputeBias(now: t)
        }
    }

    private func setStill(_ still: Bool, t: TimeInterval) {
        if still && !isStill {
            stillSince = t
            current = nil
            pending.removeAll()
        } else if !still && isStill {
            if let c = current, c.count >= 100 { segments.append(c) }
            current = nil
            pending.removeAll()
            stillSince = nil
        }
        isStill = still
    }

    private func setSteady(_ steady: Bool, t: TimeInterval) {
        if steady && !isSteady { steadySince = t }
        if !steady { steadySince = nil }
        isSteady = steady
    }

    private func recomputeBias(now: TimeInterval) {
        segments.removeAll { now - $0.end > config.biasMemory }
        var sum = Vec3(0, 0, 0)
        var count = 0
        for s in segments { sum += s.sum; count += s.count }
        if let c = current, c.count >= 100 { sum += c.sum; count += c.count }
        guard count >= 100 else { return }
        bias = sum / Double(count)
        biasValid = true
    }

    private func correctTilt(towards measured: Vec3) {
        let predicted = q.inverse.act(Vec3(0, 0, -1))
        let fix = Quat(from: measured, to: predicted)
        let partial = simd_slerp(Quat.identity, fix, config.tiltGain)
        q = (q * partial).normalized
    }
}
