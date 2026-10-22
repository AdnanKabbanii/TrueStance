import Foundation
import CoreMotion
import simd
import UIKit

struct LiveSnapshot {
    var accel = Vec3(0, 0, -1)
    var gyroDPS = Vec3(0, 0, 0)
    var tiltX = 0.0
    var tiltY = 0.0
    var ownYaw = 0.0
    var q: Quat = .identity
    var verticalRotationDeg = 0.0
    var cmYaw = 0.0
    var initialized = false
    var isStill = false
    var isSteady = false
    var stillSeconds = 0.0
    var biasDPS = Vec3(0, 0, 0)
    var biasValid = false
    var transitPeakDPS = 0.0
    var accelHz = 0.0
    var gyroHz = 0.0
    var motionHz = 0.0
}

enum CaptureState: Equatable {
    case idle
    case waitingForStill(label: String)
    case collecting(label: String, progress: Double)
}

final class SensorHub: ObservableObject {
    @Published private(set) var live = LiveSnapshot()
    @Published private(set) var captureState: CaptureState = .idle
    @Published private(set) var recordingURL: URL?
    @Published private(set) var recordingSeconds = 0.0
    @Published private(set) var recordingRows = 0
    @Published private(set) var sensorsAvailable = true

    static let rateHz = 100.0

    private let manager = CMMotionManager()
    private let queue: OperationQueue = {
        let q = OperationQueue()
        q.name = "TrueStance.motion"
        q.maxConcurrentOperationCount = 1
        q.qualityOfService = .userInteractive
        return q
    }()

    private let estimator = AttitudeEstimator()
    private var lastAccel = Vec3(0, 0, -1)
    private var lastGyro = Vec3(0, 0, 0)
    private var lastCMYaw = 0.0
    private var collector: CaptureCollector?
    private var onCapture: ((Capture) -> Void)?
    private var recorder: Recorder?
    private var autoStopAt: Date?
    private var counts = (a: 0, g: 0, m: 0)
    private var rateWindowStart = Date()
    private var rates = (a: 0.0, g: 0.0, m: 0.0)
    private var lastPublish = Date.distantPast
    private var thermalObserver: NSObjectProtocol?

    func start() {
        guard !manager.isAccelerometerActive else { return }
        guard manager.isAccelerometerAvailable, manager.isGyroAvailable,
              manager.isDeviceMotionAvailable else {
            sensorsAvailable = false
            return
        }
        let interval = 1.0 / Self.rateHz
        manager.accelerometerUpdateInterval = interval
        manager.gyroUpdateInterval = interval
        manager.deviceMotionUpdateInterval = interval

        manager.startAccelerometerUpdates(to: queue) { [weak self] data, _ in
            guard let self, let d = data else { return }
            let a = Vec3(d.acceleration.x, d.acceleration.y, d.acceleration.z)
            self.lastAccel = a
            self.estimator.addAccel(a, t: d.timestamp)
            self.recorder?.accel(d.timestamp, a)
            self.counts.a += 1
        }
        manager.startGyroUpdates(to: queue) { [weak self] data, _ in
            guard let self, let d = data else { return }
            let w = Vec3(d.rotationRate.x, d.rotationRate.y, d.rotationRate.z)
            self.lastGyro = w
            self.estimator.addGyro(w, t: d.timestamp)
            self.recorder?.gyro(d.timestamp, w)
            self.counts.g += 1
            self.stepCapture()
            self.publishIfDue()
        }
        manager.startDeviceMotionUpdates(using: .xArbitraryCorrectedZVertical, to: queue) { [weak self] m, _ in
            guard let self, let m else { return }
            let yaw = m.attitude.yaw * degPerRad
            self.lastCMYaw = yaw
            self.collector?.addCoreMotionYaw(yaw)
            if let r = self.recorder {
                let cq = m.attitude.quaternion
                r.motion(m.timestamp,
                         q: Quat(ix: cq.x, iy: cq.y, iz: cq.z, r: cq.w),
                         rate: Vec3(m.rotationRate.x, m.rotationRate.y, m.rotationRate.z),
                         gravity: Vec3(m.gravity.x, m.gravity.y, m.gravity.z),
                         user: Vec3(m.userAcceleration.x, m.userAcceleration.y, m.userAcceleration.z))
            }
            self.counts.m += 1
        }

        thermalObserver = NotificationCenter.default.addObserver(
            forName: ProcessInfo.thermalStateDidChangeNotification, object: nil, queue: nil
        ) { [weak self] _ in
            let state = ProcessInfo.processInfo.thermalState.rawValue
            self?.addMarker("thermal_state=\(state)")
        }
    }

    func resetEstimator() {
        queue.addOperation { [weak self] in
            self?.estimator.reset()
            self?.recorder?.event(self?.estimator.lastTime ?? 0, "estimator_reset")
        }
    }

    func capture(label: String, strict: Bool = true, completion: @escaping (Capture) -> Void) {
        queue.addOperation { [weak self] in
            guard let self else { return }
            self.collector = CaptureCollector(label: label, strict: strict)
            self.onCapture = completion
        }
        captureState = .waitingForStill(label: label)
    }

    func cancelCapture() {
        queue.addOperation { [weak self] in
            self?.collector = nil
            self?.onCapture = nil
        }
    }

    private func stepCapture() {
        guard let c = collector else { return }
        if let done = c.step(estimator: estimator, accel: lastAccel) {
            collector = nil
            estimator.resetTransitStats()
            recorder?.capture(done)
            let cb = onCapture
            onCapture = nil
            DispatchQueue.main.async {
                self.captureState = .idle
                UINotificationFeedbackGenerator().notificationOccurred(.success)
                cb?(done)
            }
        }
    }

    func startRecording(label: String, autoStopAfter: TimeInterval?) {
        let header = DeviceInfo.header.merging(["label": label]) { $1 }
        UIApplication.shared.isIdleTimerDisabled = true
        queue.addOperation { [weak self] in
            guard let self, self.recorder == nil else { return }
            do {
                let r = try Recorder(label: label, header: header)
                self.recorder = r
                self.autoStopAt = autoStopAfter.map { Date().addingTimeInterval($0) }
                r.event(self.estimator.lastTime, "recording_started")
                DispatchQueue.main.async { self.recordingURL = r.url }
            } catch {
                DispatchQueue.main.async { UIApplication.shared.isIdleTimerDisabled = false }
            }
        }
    }

    func stopRecording() {
        queue.addOperation { [weak self] in
            guard let self, let r = self.recorder else { return }
            r.event(self.estimator.lastTime, "recording_stopped")
            r.close()
            self.recorder = nil
            self.autoStopAt = nil
            DispatchQueue.main.async {
                self.recordingURL = nil
                self.recordingSeconds = 0
                self.recordingRows = 0
                UIApplication.shared.isIdleTimerDisabled = false
            }
        }
    }

    func addMarker(_ text: String) {
        queue.addOperation { [weak self] in
            guard let self else { return }
            self.recorder?.event(self.estimator.lastTime, text)
        }
    }

    private func publishIfDue() {
        let now = Date()
        let windowLen = now.timeIntervalSince(rateWindowStart)
        if windowLen >= 1 {
            rates = (Double(counts.a) / windowLen, Double(counts.g) / windowLen, Double(counts.m) / windowLen)
            counts = (0, 0, 0)
            rateWindowStart = now
        }
        if let stop = autoStopAt, now >= stop {
            autoStopAt = nil
            DispatchQueue.main.async { self.stopRecording() }
        }
        guard now.timeIntervalSince(lastPublish) >= 0.1 else { return }
        lastPublish = now

        let e = estimator
        var s = LiveSnapshot()
        s.accel = lastAccel
        s.gyroDPS = lastGyro * degPerRad
        let tilt = tiltDegrees(down: e.meanDown ?? simd_normalize(lastAccel))
        s.tiltX = tilt.x
        s.tiltY = tilt.y
        s.ownYaw = e.yawDegrees
        s.q = e.q
        s.verticalRotationDeg = e.verticalRotationDeg
        s.cmYaw = lastCMYaw
        s.initialized = e.initialized
        s.isStill = e.isStill
        s.isSteady = e.isSteady
        s.stillSeconds = e.stillSince.map { e.lastTime - $0 } ?? 0
        s.biasDPS = e.bias * degPerRad
        s.biasValid = e.biasValid
        s.transitPeakDPS = e.transitPeakDPS
        s.accelHz = rates.a
        s.gyroHz = rates.g
        s.motionHz = rates.m

        let phase = collector?.phase
        let label = collector?.label ?? ""
        let recSeconds = recorder.map { Date().timeIntervalSince($0.startedAt) } ?? 0
        let recRows = recorder?.rows ?? 0

        DispatchQueue.main.async {
            self.live = s
            self.recordingSeconds = recSeconds
            self.recordingRows = recRows
            switch phase {
            case .waitingForStill?: self.captureState = .waitingForStill(label: label)
            case .collecting(let p)?: self.captureState = .collecting(label: label, progress: p)
            case nil: self.captureState = .idle
            }
        }
    }
}
