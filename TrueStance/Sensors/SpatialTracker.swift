import ARKit
import AVFoundation
import Foundation

final class SpatialTracker: NSObject, ARSessionDelegate {
    static var isSupported: Bool { ARWorldTrackingConfiguration.isSupported }

    private let session = ARSession()
    private(set) var running = false
    private(set) var lastPosition: SIMD3<Float>?
    private(set) var lastGoodAt: Date?
    private(set) var denied = false

    var available: Bool { Self.isSupported && !denied }

    func start() {
        guard Self.isSupported, !running else { return }
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .denied, .restricted:
            denied = true
            return
        default:
            break
        }
        let config = ARWorldTrackingConfiguration()
        config.worldAlignment = .gravity
        session.delegate = self
        session.run(config, options: [.resetTracking])
        running = true
    }

    func stop() {
        guard running else { return }
        session.pause()
        running = false
        lastPosition = nil
        lastGoodAt = nil
    }

    func recentPosition(within seconds: TimeInterval = 6) -> SIMD3<Float>? {
        guard let p = lastPosition, let t = lastGoodAt, Date().timeIntervalSince(t) <= seconds else { return nil }
        return p
    }

    func session(_ session: ARSession, didUpdate frame: ARFrame) {
        guard case .normal = frame.camera.trackingState else { return }
        let c = frame.camera.transform.columns.3
        lastPosition = SIMD3(c.x, c.y, c.z)
        lastGoodAt = Date()
    }

    func session(_ session: ARSession, didFailWithError error: Error) {
        if (error as? ARError)?.code == .cameraUnauthorized { denied = true }
        running = false
    }

    static func horizontalDistance(_ a: SIMD3<Float>, _ b: SIMD3<Float>) -> Double {
        let dx = Double(a.x - b.x)
        let dz = Double(a.z - b.z)
        return (dx * dx + dz * dz).squareRoot()
    }
}
