import Foundation

/// How closely repeated checks of the same car, made within a few hours, agree.
struct Repeatability {
    let count: Int
    let spreadDeg: Double

    var score: Int { Int(max(0, min(100, 100 - spreadDeg * 250)).rounded()) }

    var label: String {
        switch score {
        case 90...: "Excellent"
        case 75...: "Good"
        case 50...: "Fair"
        default: "Low"
        }
    }

    var status: SpecStatus {
        switch score {
        case 75...: .good
        case 50...: .marginal
        default: .bad
        }
    }

    static func compute(for result: AlignmentResult, in history: [AlignmentResult]) -> Repeatability? {
        let window: TimeInterval = 3 * 3600
        let group = history.filter {
            $0.vehicleName == result.vehicleName && abs($0.date.timeIntervalSince(result.date)) < window
        }
        guard group.count >= 2 else { return nil }
        var spread = 0.0
        for p in WheelPosition.allCases {
            let camber = group.map { $0.wheel(p).camberDeg }
            let toe = group.map { $0.wheel(p).toeDeg }
            spread = max(spread,
                         (camber.max() ?? 0) - (camber.min() ?? 0),
                         (toe.max() ?? 0) - (toe.min() ?? 0))
        }
        return Repeatability(count: group.count, spreadDeg: spread)
    }
}
