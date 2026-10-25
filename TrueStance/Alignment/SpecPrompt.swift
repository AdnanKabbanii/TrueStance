import Foundation

enum SpecPrompt {
    static let header = "TRUESTANCE SPECS"

    static func build(vehicle: VehicleIdentity, tireSize: String?) -> String {
        var car = vehicle.title.isEmpty ? "(not set)" : vehicle.title
        if !vehicle.body.isEmpty { car += ", \(vehicle.body)" }
        if !vehicle.drive.isEmpty { car += ", \(vehicle.drive)" }
        var lines = [
            "I need the factory wheel alignment specifications for this car.",
            "",
            "Car: \(car)",
        ]
        if let vin = vehicle.vin, !vin.isEmpty { lines.append("VIN: \(vin)") }
        if let tireSize, !tireSize.isEmpty { lines.append("Tyre size: \(tireSize)") }
        lines += [
            "",
            "Rules:",
            "- Use the manufacturer's published specs for this exact model, year and trim. If the trim or suspension package changes the specs, say which one you used.",
            "- Give every value in decimal degrees. Convert degrees-and-minutes to decimals. If toe is published in mm or inches, convert it to degrees using the tyre size above.",
            "- Toe-in is positive, toe-out is negative. Total toe is left plus right.",
            "- Give each spec as a range: min to max. If the spec is published as nominal ± tolerance, convert it to min to max.",
            "- If a value isn't published or you're not certain, write unknown. Do not guess.",
            "",
            "Reply with only this block, filled in:",
            "",
            header,
            "vehicle: <year make model trim you used>",
            "front camber: <min> to <max>",
            "rear camber: <min> to <max>",
            "front total toe: <min> to <max>",
            "rear total toe: <min> to <max>",
            "max camber difference: <value or unknown>",
            "source: <where these numbers come from>",
            "confidence: <high, medium or low>",
        ]
        return lines.joined(separator: "\n")
    }

    struct Parsed {
        var vehicle: String?
        var frontCamber: SpecRange?
        var rearCamber: SpecRange?
        var frontTotalToe: SpecRange?
        var rearTotalToe: SpecRange?
        var maxCrossCamber: Double?
        var source: String?
        var confidence: String?
        var warnings: [String] = []

        var foundAny: Bool { frontCamber != nil || rearCamber != nil || frontTotalToe != nil || rearTotalToe != nil }
    }

    static func parse(_ text: String) -> Parsed {
        var p = Parsed()
        for rawLine in text.components(separatedBy: .newlines) {
            let line = rawLine
                .replacingOccurrences(of: "*", with: "")
                .replacingOccurrences(of: "`", with: "")
                .trimmingCharacters(in: .whitespaces)
            guard let colon = line.firstIndex(of: ":") else { continue }
            let key = line[..<colon].lowercased()
                .replacingOccurrences(of: "-", with: " ")
                .replacingOccurrences(of: "_", with: " ")
                .trimmingCharacters(in: .whitespaces)
            let value = String(line[line.index(after: colon)...]).trimmingCharacters(in: .whitespaces)
            switch key {
            case "vehicle": p.vehicle = value
            case "front camber": p.frontCamber = range(value)
            case "rear camber": p.rearCamber = range(value)
            case "front total toe", "front toe": p.frontTotalToe = range(value)
            case "rear total toe", "rear toe": p.rearTotalToe = range(value)
            case "max camber difference", "cross camber": p.maxCrossCamber = numbers(value).first.map(abs)
            case "source": p.source = value
            case "confidence": p.confidence = value.lowercased()
            default: continue
            }
        }
        for (name, r, limit) in [("Front camber", p.frontCamber, 5.0), ("Rear camber", p.rearCamber, 5.0),
                                 ("Front total toe", p.frontTotalToe, 1.5), ("Rear total toe", p.rearTotalToe, 1.5)] {
            if let r, abs(r.min) > limit || abs(r.max) > limit {
                p.warnings.append("\(name) looks too large for degrees. Check it wasn't given in mm or minutes.")
            }
        }
        if p.confidence?.hasPrefix("low") == true {
            p.warnings.append("The AI rated its confidence as low. Check these against a manual or a shop printout.")
        }
        return p
    }

    static func range(_ value: String) -> SpecRange? {
        let lower = value.lowercased()
        if lower.contains("unknown") || lower.contains("n/a") { return nil }
        let nums = numbers(value)
        let plusMinus = value.contains("±") || lower.contains("+/-") || lower.contains("+-")
        if plusMinus, nums.count >= 2 {
            let tol = abs(nums[1])
            return SpecRange(min: nums[0] - tol, max: nums[0] + tol)
        }
        guard nums.count >= 2 else { return nil }
        return SpecRange(min: Swift.min(nums[0], nums[1]), max: Swift.max(nums[0], nums[1]))
    }

    static func numbers(_ value: String) -> [Double] {
        var s = value
            .replacingOccurrences(of: "\u{2212}", with: "-")
            .replacingOccurrences(of: "\u{2013}", with: " to ")
            .replacingOccurrences(of: "\u{2014}", with: " to ")
        if let dm = try? NSRegularExpression(pattern: #"([-+]?)(\d+)\s*°\s*(\d+(?:\.\d+)?)\s*['′]"#) {
            while let m = dm.firstMatch(in: s, range: NSRange(s.startIndex..., in: s)),
                  let whole = Range(m.range, in: s),
                  let signR = Range(m.range(at: 1), in: s),
                  let degR = Range(m.range(at: 2), in: s),
                  let minR = Range(m.range(at: 3), in: s),
                  let deg = Double(s[degR]), let mins = Double(s[minR]) {
                let v = (deg + mins / 60) * (s[signR] == "-" ? -1 : 1)
                s.replaceSubrange(whole, with: String(format: "%.4f", v))
            }
        }
        if let hyphenRange = try? NSRegularExpression(pattern: #"(\d)\s*-\s*(\d)"#) {
            s = hyphenRange.stringByReplacingMatches(in: s, range: NSRange(s.startIndex..., in: s), withTemplate: "$1 to $2")
        }
        guard let regex = try? NSRegularExpression(pattern: #"(?<![\d.])[-+]?\d*\.?\d+"#) else { return [] }
        return regex.matches(in: s, range: NSRange(s.startIndex..., in: s)).compactMap { m in
            Range(m.range, in: s).flatMap { Double(s[$0]) }
        }
    }
}
