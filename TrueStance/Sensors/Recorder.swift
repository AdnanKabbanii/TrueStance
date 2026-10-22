import Foundation
import UIKit

final class Recorder {
    let url: URL
    let startedAt = Date()
    private let handle: FileHandle
    private var buffer = ""
    private var lastFlush: TimeInterval = 0
    private(set) var rows = 0

    init(label: String, header: [String: String]) throws {
        let f = DateFormatter()
        f.dateFormat = "yyyyMMdd_HHmmss"
        f.locale = Locale(identifier: "en_US_POSIX")
        let safe = label.isEmpty ? "rec" : label.replacingOccurrences(
            of: "[^A-Za-z0-9_-]", with: "_", options: .regularExpression)
        url = FileStore.documents.appendingPathComponent("\(safe)_\(f.string(from: Date())).csv")
        FileManager.default.createFile(atPath: url.path, contents: nil)
        handle = try FileHandle(forWritingTo: url)

        var head = "# TrueStance raw sensor log v1\n"
        for (k, v) in header.sorted(by: { $0.key < $1.key }) { head += "# \(k): \(v)\n" }
        head += "# columns: see README\n"
        try handle.write(contentsOf: Data(head.utf8))
    }

    func accel(_ t: TimeInterval, _ a: Vec3) {
        append("A,\(f6(t)),\(f7(a.x)),\(f7(a.y)),\(f7(a.z))", t)
    }

    func gyro(_ t: TimeInterval, _ w: Vec3) {
        append("G,\(f6(t)),\(f8(w.x)),\(f8(w.y)),\(f8(w.z))", t)
    }

    func motion(_ t: TimeInterval, q: Quat, rate: Vec3, gravity: Vec3, user: Vec3) {
        let v = q.vector
        append("M,\(f6(t)),\(f8(v.w)),\(f8(v.x)),\(f8(v.y)),\(f8(v.z)),"
            + "\(f8(rate.x)),\(f8(rate.y)),\(f8(rate.z)),"
            + "\(f7(gravity.x)),\(f7(gravity.y)),\(f7(gravity.z)),"
            + "\(f7(user.x)),\(f7(user.y)),\(f7(user.z))", t)
    }

    func event(_ t: TimeInterval, _ text: String) {
        append("E,\(f6(t)),\"\(text.replacingOccurrences(of: "\"", with: "'"))\"", t)
        flush()
    }

    func capture(_ c: Capture) {
        let v = c.q.vector
        append("C,\(f6(c.time)),\(c.label),\(f8(v.w)),\(f8(v.x)),\(f8(v.y)),\(f8(v.z)),"
            + "\(f6(c.cmYawDeg)),\(f8(c.down.x)),\(f8(c.down.y)),\(f8(c.down.z)),"
            + "\(f6(c.tiltNoiseDeg)),\(f6(c.transitPeakDPS)),\(f6(c.transitRotationDeg)),\(c.samples)",
            c.time)
        flush()
    }

    func close() {
        flush()
        try? handle.close()
    }

    private func append(_ line: String, _ t: TimeInterval) {
        buffer += line
        buffer += "\n"
        rows += 1
        if t - lastFlush > 0.5 {
            lastFlush = t
            flush()
        }
    }

    private func flush() {
        guard !buffer.isEmpty else { return }
        try? handle.write(contentsOf: Data(buffer.utf8))
        buffer = ""
    }

    private func f6(_ x: Double) -> String { String(format: "%.6f", x) }
    private func f7(_ x: Double) -> String { String(format: "%.7f", x) }
    private func f8(_ x: Double) -> String { String(format: "%.9f", x) }
}

enum FileStore {
    static var documents: URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
    }

    static func appendResult(_ fields: [String]) {
        let url = documents.appendingPathComponent("results.csv")
        if !FileManager.default.fileExists(atPath: url.path) {
            let head = "date,device,test,label,values...\n"
            FileManager.default.createFile(atPath: url.path, contents: Data(head.utf8))
        }
        let line = ([ISO8601DateFormatter().string(from: Date()), DeviceInfo.model] + fields)
            .joined(separator: ",") + "\n"
        if let h = try? FileHandle(forWritingTo: url) {
            _ = try? h.seekToEnd()
            try? h.write(contentsOf: Data(line.utf8))
            try? h.close()
        }
    }
}

enum DeviceInfo {
    static let model: String = {
        var info = utsname()
        uname(&info)
        return withUnsafeBytes(of: &info.machine) { raw in
            String(decoding: raw.prefix { $0 != 0 }, as: UTF8.self)
        }
    }()

    static var header: [String: String] {
        let b = Bundle.main
        return [
            "device": model,
            "ios": UIDevice.current.systemVersion,
            "app": "\(b.object(forInfoDictionaryKey: "CFBundleShortVersionString") ?? "?")"
                + " (\(b.object(forInfoDictionaryKey: "CFBundleVersion") ?? "?"))",
            "started": ISO8601DateFormatter().string(from: Date()),
            "requested_rate_hz": "100",
        ]
    }
}
