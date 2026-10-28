import Foundation

struct Finding: Identifiable {
    let id = UUID()
    let status: SpecStatus
    let title: String
    let detail: String
    var wheels: [WheelPosition] = []
}

struct WheelChange: Identifiable {
    let position: WheelPosition
    let camberDelta: Double
    let toeDelta: Double

    var id: WheelPosition { position }

    var status: SpecStatus {
        let c = abs(camberDelta), t = abs(toeDelta)
        if c > 0.5 || t > 0.15 { return .bad }
        if c > 0.3 || t > 0.08 { return .marginal }
        return .good
    }
}

struct AlignmentReview {
    let result: AlignmentResult
    let reference: AlignmentResult?
    private(set) var findings: [Finding] = []
    private(set) var changes: [WheelChange] = []

    var isReference: Bool { reference?.id == result.id }
    var comparesToReference: Bool { reference != nil && !isReference }

    var overall: SpecStatus { findings.map(\.status).max() ?? .good }

    var title: String { verdictTitle(overall) }

    func wheelStatus(_ p: WheelPosition) -> SpecStatus {
        var s = findings.filter { $0.wheels.contains(p) }.map(\.status)
        if let c = changes.first(where: { $0.position == p }) { s.append(c.status) }
        return s.max() ?? .good
    }

    init(result r: AlignmentResult, reference: AlignmentResult?) {
        result = r
        self.reference = reference
        addSymmetryFindings(r)
        addLimitFindings(r)
        addSpecFindings(r)
        if let ref = reference, ref.id != r.id { addChanges(r, ref) }
        if !findings.contains(where: { $0.status != .good }) {
            findings.insert(Finding(status: .good, title: "Left and right match",
                                    detail: "No signs of bent parts, uneven toe or extreme angles."), at: 0)
        }
        findings.sort { $0.status > $1.status }
    }

    private mutating func addSymmetryFindings(_ r: AlignmentResult) {
        for (axle, left, right) in [("Front", WheelPosition.frontLeft, WheelPosition.frontRight),
                                    ("Rear", WheelPosition.rearLeft, WheelPosition.rearRight)] {
            let l = r.wheel(left).camberDeg, rr = r.wheel(right).camberDeg
            let d = abs(l - rr)
            guard d > 0.3 else { continue }
            findings.append(Finding(
                status: d > 0.5 ? .bad : .marginal,
                title: "\(axle) camber uneven",
                detail: "Left \(signed(l))°, right \(signed(rr))°, a \(fmt(d, 2))° difference. Left and right should match; this usually means a bent part or worn bushing.",
                wheels: [left, right]))
        }
        let split = r.wheel(.frontLeft).toeDeg - r.wheel(.frontRight).toeDeg
        if abs(split) > 0.1 {
            findings.append(Finding(
                status: abs(split) > 0.2 ? .bad : .marginal,
                title: "Front toe uneven",
                detail: "The \(split > 0 ? "left" : "right") wheel points in \(fmt(abs(split), 2))° more than the other. Expect a crooked steering wheel and a slight pull.",
                wheels: [.frontLeft, .frontRight]))
        }
    }

    private mutating func addLimitFindings(_ r: AlignmentResult) {
        let f = r.frontTotalToeDeg
        if f < -0.1 {
            findings.append(Finding(
                status: f < -0.25 ? .bad : .marginal,
                title: "Front wheels toe out",
                detail: "Total \(signed(f))°. Road cars are set close to straight or slightly toe-in. Toe-out wears the inner tyre edges and makes steering twitchy.",
                wheels: [.frontLeft, .frontRight]))
        } else if f > 0.4 {
            findings.append(Finding(
                status: f > 0.6 ? .bad : .marginal,
                title: "Front wheels toe in a lot",
                detail: "Total \(signed(f))°. That scrubs the outer tyre edges.",
                wheels: [.frontLeft, .frontRight]))
        }
        let b = r.rearTotalToeDeg
        if b < 0 {
            findings.append(Finding(
                status: b < -0.1 ? .bad : .marginal,
                title: "Rear wheels toe out",
                detail: "Total \(signed(b))°. Rear toe-out makes the car feel unstable in fast corners and under braking.",
                wheels: [.rearLeft, .rearRight]))
        } else if b > 0.5 {
            findings.append(Finding(
                status: b > 0.8 ? .bad : .marginal,
                title: "Rear wheels toe in a lot",
                detail: "Total \(signed(b))°. That wears the rear tyres quickly.",
                wheels: [.rearLeft, .rearRight]))
        }
        for p in WheelPosition.allCases {
            let c = r.wheel(p).camberDeg
            if c < -2.3 || c > 0.5 {
                findings.append(Finding(
                    status: (c < -3.0 || c > 1.0) ? .bad : .marginal,
                    title: "\(p.title) camber is extreme",
                    detail: "\(signed(c))°. Road cars rarely run this much \(c < 0 ? "negative" : "positive") camber; check for damage or lowered suspension.",
                    wheels: [p]))
            }
        }
    }

    private mutating func addSpecFindings(_ r: AlignmentResult) {
        let profile = r.profile
        if let s = r.frontToeStatus, s != .good, let spec = profile.frontTotalToe {
            findings.append(Finding(status: s, title: "Front toe outside factory spec",
                                    detail: "\(signed(r.frontTotalToeDeg))° measured, spec \(signed(spec.min))° to \(signed(spec.max))°.",
                                    wheels: [.frontLeft, .frontRight]))
        }
        if let s = r.rearToeStatus, s != .good, let spec = profile.rearTotalToe {
            findings.append(Finding(status: s, title: "Rear toe outside factory spec",
                                    detail: "\(signed(r.rearTotalToeDeg))° measured, spec \(signed(spec.min))° to \(signed(spec.max))°.",
                                    wheels: [.rearLeft, .rearRight]))
        }
        for p in WheelPosition.allCases {
            guard let s = r.camberStatus(p), s != .good,
                  let spec = p.isFront ? profile.frontCamber : profile.rearCamber else { continue }
            findings.append(Finding(status: s, title: "\(p.title) camber outside factory spec",
                                    detail: "\(signed(r.wheel(p).camberDeg))° measured, spec \(signed(spec.min))° to \(signed(spec.max))°.",
                                    wheels: [p]))
        }
    }

    private mutating func addChanges(_ r: AlignmentResult, _ ref: AlignmentResult) {
        changes = WheelPosition.allCases.map { p in
            WheelChange(position: p,
                        camberDelta: r.wheel(p).camberDeg - ref.wheel(p).camberDeg,
                        toeDelta: r.wheel(p).toeDeg - ref.wheel(p).toeDeg)
        }
        let when = ref.date.formatted(date: .abbreviated, time: .omitted)
        let moved = changes.filter { $0.status != .good }
        if moved.isEmpty {
            findings.append(Finding(status: .good, title: "No change since \(when)",
                                    detail: "Every wheel matches your reference check."))
            return
        }
        for c in moved {
            var parts: [String] = []
            if abs(c.camberDelta) > 0.3 { parts.append("camber \(signed(c.camberDelta))°") }
            if abs(c.toeDelta) > 0.08 { parts.append("toe \(signed(c.toeDelta))°") }
            findings.append(Finding(
                status: c.status,
                title: "\(c.position.title) changed since \(when)",
                detail: parts.joined(separator: ", ").capitalizedFirst + ". A pothole or kerb hit is the usual cause.",
                wheels: [c.position]))
        }
    }
}

func verdictTitle(_ s: SpecStatus) -> String {
    switch s {
    case .good: "Looks healthy"
    case .marginal: "Worth a closer look"
    case .bad: "Needs an alignment"
    }
}

private extension String {
    var capitalizedFirst: String { prefix(1).uppercased() + dropFirst() }
}
