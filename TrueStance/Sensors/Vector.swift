import Foundation
import simd

typealias Vec3 = simd_double3
typealias Quat = simd_quatd

let degPerRad = 180.0 / Double.pi

extension Quat {
    static let identity = Quat(ix: 0, iy: 0, iz: 0, r: 1)

    var twistZDegrees: Double {
        2 * atan2(imag.z, real) * degPerRad
    }
}

func wrapDegrees(_ a: Double) -> Double {
    var x = a.truncatingRemainder(dividingBy: 360)
    if x <= -180 { x += 360 }
    if x > 180 { x -= 360 }
    return x
}

func tiltDegrees(down d: Vec3) -> (x: Double, y: Double) {
    let x = atan2(d.y, -d.z) * degPerRad
    let y = atan2(-d.x, -d.z) * degPerRad
    return (x, y)
}

struct RunningStats {
    private(set) var count = 0
    private(set) var mean = 0.0
    private var m2 = 0.0

    mutating func add(_ x: Double) {
        count += 1
        let delta = x - mean
        mean += delta / Double(count)
        m2 += delta * (x - mean)
    }

    var std: Double { count > 1 ? (m2 / Double(count - 1)).squareRoot() : 0 }
}

func meanStd(_ xs: [Double]) -> (mean: Double, std: Double) {
    var s = RunningStats()
    xs.forEach { s.add($0) }
    return (s.mean, s.std)
}
