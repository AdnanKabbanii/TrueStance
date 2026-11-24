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

struct VehicleIdentity: Codable, Hashable {
    var vin: String?
    var year: String = ""
    var make: String = ""
    var model: String = ""
    var trim: String = ""
    var body: String = ""
    var drive: String = ""

    var title: String {
        [year, make, model, trim].filter { !$0.isEmpty }.joined(separator: " ")
    }

    var isEmpty: Bool { year.isEmpty && make.isEmpty && model.isEmpty }
}

struct VehicleProfile: Codable, Hashable, Identifiable {
    var id = UUID()
    var name = ""
    var vehicle: VehicleIdentity?
    var tireSize: String?
    var specSource: String?
    var specConfidence: String?
    var frontCamber: SpecRange?
    var rearCamber: SpecRange?
    var frontTotalToe: SpecRange?
    var rearTotalToe: SpecRange?
    var maxCrossCamber: Double?

    var displayName: String {
        let n = name.trimmingCharacters(in: .whitespaces)
        if !n.isEmpty { return n }
        if let v = vehicle, !v.isEmpty { return v.title }
        return "Your car"
    }
    var hasSpecs: Bool { frontCamber != nil || rearCamber != nil || frontTotalToe != nil || rearTotalToe != nil }
    var tireDiameterMM: Double? { tireSize.flatMap(TireSize.diameterMM) }

    init() {}

    private enum CodingKeys: String, CodingKey {
        case id, name, vehicle, tireSize, specSource, specConfidence
        case frontCamber, rearCamber, frontTotalToe, rearTotalToe, maxCrossCamber
        case specsAreGeneric
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        name = try c.decodeIfPresent(String.self, forKey: .name) ?? ""
        vehicle = try c.decodeIfPresent(VehicleIdentity.self, forKey: .vehicle)
        tireSize = try c.decodeIfPresent(String.self, forKey: .tireSize)
        specSource = try c.decodeIfPresent(String.self, forKey: .specSource)
        specConfidence = try c.decodeIfPresent(String.self, forKey: .specConfidence)
        if try c.decodeIfPresent(Bool.self, forKey: .specsAreGeneric) == true { return }
        frontCamber = try c.decodeIfPresent(SpecRange.self, forKey: .frontCamber)
        rearCamber = try c.decodeIfPresent(SpecRange.self, forKey: .rearCamber)
        frontTotalToe = try c.decodeIfPresent(SpecRange.self, forKey: .frontTotalToe)
        rearTotalToe = try c.decodeIfPresent(SpecRange.self, forKey: .rearTotalToe)
        maxCrossCamber = try c.decodeIfPresent(Double.self, forKey: .maxCrossCamber)
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(id, forKey: .id)
        try c.encode(name, forKey: .name)
        try c.encodeIfPresent(vehicle, forKey: .vehicle)
        try c.encodeIfPresent(tireSize, forKey: .tireSize)
        try c.encodeIfPresent(specSource, forKey: .specSource)
        try c.encodeIfPresent(specConfidence, forKey: .specConfidence)
        try c.encodeIfPresent(frontCamber, forKey: .frontCamber)
        try c.encodeIfPresent(rearCamber, forKey: .rearCamber)
        try c.encodeIfPresent(frontTotalToe, forKey: .frontTotalToe)
        try c.encodeIfPresent(rearTotalToe, forKey: .rearTotalToe)
        try c.encodeIfPresent(maxCrossCamber, forKey: .maxCrossCamber)
    }
}

enum TireSize {
    static func diameterMM(_ text: String) -> Double? {
        let pattern = #"(\d{3})\s*/\s*(\d{2})\s*[A-Z]*\s*R?\s*(\d{2})"#
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]),
              let m = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)),
              m.numberOfRanges == 4,
              let w = Range(m.range(at: 1), in: text).flatMap({ Double(text[$0]) }),
              let a = Range(m.range(at: 2), in: text).flatMap({ Double(text[$0]) }),
              let r = Range(m.range(at: 3), in: text).flatMap({ Double(text[$0]) }) else { return nil }
        return r * 25.4 + 2 * w * a / 100
    }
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

    func toeMM(_ deg: Double) -> Double? {
        profile.tireDiameterMM.map { $0 * tan(deg * .pi / 180) }
    }

    func camberStatus(_ p: WheelPosition) -> SpecStatus? {
        (p.isFront ? profile.frontCamber : profile.rearCamber)?.status(wheel(p).camberDeg)
    }

    var frontToeStatus: SpecStatus? { profile.frontTotalToe?.status(frontTotalToeDeg, margin: 0.05) }
    var rearToeStatus: SpecStatus? { profile.rearTotalToe?.status(rearTotalToeDeg, margin: 0.05) }

    func wheelStatus(_ p: WheelPosition) -> SpecStatus? {
        [p.isFront ? frontToeStatus : rearToeStatus, camberStatus(p)].compactMap { $0 }.max()
    }

    var frontCrossCamber: Double { wheel(.frontLeft).camberDeg - wheel(.frontRight).camberDeg }
    var rearCrossCamber: Double { wheel(.rearLeft).camberDeg - wheel(.rearRight).camberDeg }

    var steeringOffsetDeg: Double { wheel(.frontLeft).toeDeg - wheel(.frontRight).toeDeg }

    var overall: SpecStatus? {
        var s = [frontToeStatus, rearToeStatus].compactMap { $0 }
        s += WheelPosition.allCases.compactMap { camberStatus($0) }
        if let limit = profile.maxCrossCamber, abs(frontCrossCamber) > limit { s.append(.marginal) }
        return s.max()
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
            vehicleName: profile.displayName,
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
