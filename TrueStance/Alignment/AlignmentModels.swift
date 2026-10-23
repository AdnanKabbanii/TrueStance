import Foundation
import simd

enum WheelPosition: String, Codable, CaseIterable, Identifiable {
    case frontLeft, frontRight, rearRight, rearLeft

    var id: String { rawValue }

    var isLeft: Bool { self == .frontLeft || self == .rearLeft }
    var isFront: Bool { self == .frontLeft || self == .frontRight }

    var title: String {
        switch self {
        case .frontLeft: "Front left"
        case .frontRight: "Front right"
        case .rearRight: "Rear right"
        case .rearLeft: "Rear left"
        }
    }

    var short: String {
        switch self {
        case .frontLeft: "FL"
        case .frontRight: "FR"
        case .rearRight: "RR"
        case .rearLeft: "RL"
        }
    }
}

struct SpecRange: Codable, Hashable {
    var min: Double
    var max: Double

    func contains(_ x: Double) -> Bool { x >= min && x <= max }

    func status(_ x: Double, margin: Double = 0.1) -> SpecStatus {
        if contains(x) { return .good }
        if x >= min - margin && x <= max + margin { return .marginal }
        return .bad
    }
}

enum SpecStatus: Int, Codable, Comparable {
    case good, marginal, bad

    static func < (a: SpecStatus, b: SpecStatus) -> Bool { a.rawValue < b.rawValue }
}

struct VehicleProfile: Codable, Hashable {
    var name = "My car"
    var tireDiameterMM = 650.0
    var frontCamber = SpecRange(min: -1.5, max: 0.0)
    var rearCamber = SpecRange(min: -2.0, max: -0.5)
    var frontTotalToe = SpecRange(min: -0.05, max: 0.25)
    var rearTotalToe = SpecRange(min: 0.0, max: 0.35)
    var maxCrossCamber = 0.5
    var specsAreGeneric = true
}

struct Calibration: Codable, Equatable {
    var accelBiasZ: Double
    var floorTiltDeg: Double
    var date: Date
}

struct WheelReading: Codable, Equatable {
    var position: WheelPosition
    var headingDeg: Double
    var rotationDeg: Double
    var time: Double
    var camberDeg: Double
    var spatialX: Double?
    var spatialZ: Double?
}

struct WheelResult: Codable, Hashable, Identifiable {
    var position: WheelPosition
    var camberDeg: Double
    var toeDeg: Double

    var id: WheelPosition { position }
}

struct AlignmentResult: Codable, Identifiable, Hashable {
    var id = UUID()
    var date = Date()
    var vehicleName: String
    var wheels: [WheelResult]
    var frontTotalToeDeg: Double
    var rearTotalToeDeg: Double
    var closureDeg: Double
    var scaleError: Double
    var loopRotationDeg: Double
    var floorTiltDeg: Double
    var profile: VehicleProfile

    func wheel(_ p: WheelPosition) -> WheelResult {
        wheels.first { $0.position == p } ?? WheelResult(position: p, camberDeg: 0, toeDeg: 0)
    }

    func toeMM(_ deg: Double) -> Double {
        profile.tireDiameterMM * tan(deg * .pi / 180)
    }

    func camberStatus(_ p: WheelPosition) -> SpecStatus {
        (p.isFront ? profile.frontCamber : profile.rearCamber).status(wheel(p).camberDeg)
    }

    var frontToeStatus: SpecStatus { profile.frontTotalToe.status(frontTotalToeDeg, margin: 0.05) }
    var rearToeStatus: SpecStatus { profile.rearTotalToe.status(rearTotalToeDeg, margin: 0.05) }

    var frontCrossCamber: Double { wheel(.frontLeft).camberDeg - wheel(.frontRight).camberDeg }
    var rearCrossCamber: Double { wheel(.rearLeft).camberDeg - wheel(.rearRight).camberDeg }

    var steeringOffsetDeg: Double { wheel(.frontLeft).toeDeg - wheel(.frontRight).toeDeg }

    var overall: SpecStatus {
        var s = [frontToeStatus, rearToeStatus]
        s += WheelPosition.allCases.map { camberStatus($0) }
        if abs(frontCrossCamber) > profile.maxCrossCamber { s.append(.marginal) }
        return s.max() ?? .good
    }

    var quality: MeasurementQuality {
        if abs(scaleError) > 0.03 || abs(closureDeg) > 3 { return .poor }
        if abs(scaleError) > 0.012 || abs(closureDeg) > 1.2 { return .fair }
        return .good
    }
}

enum MeasurementQuality: String {
    case good, fair, poor
}

enum AlignmentMath {
    static func camber(accelMean a: Vec3, biasZ: Double) -> Double {
        let corrected = Vec3(a.x, a.y, a.z - biasZ)
        let n = simd_length(corrected)
        guard n > 0 else { return 0 }
        return asin(max(-1, min(1, corrected.z / n))) * degPerRad
    }

    static func solve(readings: [WheelReading], closing: WheelReading,
                      profile: VehicleProfile, floorTiltDeg: Double) -> AlignmentResult? {
        func r(_ p: WheelPosition) -> WheelReading? { readings.first { $0.position == p } }
        guard let fl = r(.frontLeft), let fr = r(.frontRight),
              let rr = r(.rearRight), let rl = r(.rearLeft) else { return nil }

        let closure = wrapDegrees(closing.headingDeg - fl.headingDeg)
        let totalRotation = closing.rotationDeg - fl.rotationDeg
        let span = closing.time - fl.time
        let useRotation = abs(totalRotation) > 90

        func corrected(_ w: WheelReading) -> Double {
            let fraction = useRotation
                ? (w.rotationDeg - fl.rotationDeg) / totalRotation
                : (span > 0 ? (w.time - fl.time) / span : 0)
            return w.headingDeg - closure * fraction
        }

        let hFL = corrected(fl), hFR = corrected(fr), hRR = corrected(rr), hRL = corrected(rl)

        let forwardRL = hRL - 90
        let forwardRR = hRR + 90
        let thrust = forwardRL + wrapDegrees(forwardRR - forwardRL) / 2

        let toeFL = wrapDegrees(thrust + 90 - hFL)
        let toeFR = wrapDegrees(hFR - thrust + 90)
        let toeRL = wrapDegrees(thrust + 90 - hRL)
        let toeRR = wrapDegrees(hRR - thrust + 90)

        let camberFL = (fl.camberDeg + closing.camberDeg) / 2

        return AlignmentResult(
            vehicleName: profile.name,
            wheels: [
                WheelResult(position: .frontLeft, camberDeg: camberFL, toeDeg: toeFL),
                WheelResult(position: .frontRight, camberDeg: fr.camberDeg, toeDeg: toeFR),
                WheelResult(position: .rearRight, camberDeg: rr.camberDeg, toeDeg: toeRR),
                WheelResult(position: .rearLeft, camberDeg: rl.camberDeg, toeDeg: toeRL),
            ],
            frontTotalToeDeg: toeFL + toeFR,
            rearTotalToeDeg: toeRL + toeRR,
            closureDeg: closure,
            scaleError: useRotation ? closure / totalRotation : 0,
            loopRotationDeg: totalRotation,
            floorTiltDeg: floorTiltDeg,
            profile: profile
        )
    }
}
