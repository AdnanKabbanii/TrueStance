import Foundation

enum VINDecoder {
    enum Failure: LocalizedError {
        case invalid(String)
        case network
        case notFound

        var errorDescription: String? {
            switch self {
            case .invalid(let reason): reason
            case .network: "Couldn't reach the VIN service. Check your connection and try again."
            case .notFound: "No vehicle found for that VIN. Check it, or enter the car by hand."
            }
        }
    }

    static func clean(_ raw: String) -> String {
        raw.uppercased().filter { $0.isLetter || $0.isNumber }
    }

    static func validate(_ vin: String) -> String? {
        if vin.count != 17 { return "A VIN has 17 characters. This one has \(vin.count)." }
        if vin.contains(where: { "IOQ".contains($0) }) { return "VINs never use the letters I, O or Q. Check for 1 and 0." }
        return nil
    }

    static func checkDigitMatches(_ vin: String) -> Bool {
        let values: [Character: Int] = [
            "A": 1, "B": 2, "C": 3, "D": 4, "E": 5, "F": 6, "G": 7, "H": 8,
            "J": 1, "K": 2, "L": 3, "M": 4, "N": 5, "P": 7, "R": 9,
            "S": 2, "T": 3, "U": 4, "V": 5, "W": 6, "X": 7, "Y": 8, "Z": 9,
        ]
        let weights = [8, 7, 6, 5, 4, 3, 2, 10, 0, 9, 8, 7, 6, 5, 4, 3, 2]
        let chars = Array(vin)
        guard chars.count == 17 else { return false }
        var sum = 0
        for (i, ch) in chars.enumerated() {
            let v = ch.wholeNumberValue ?? values[ch] ?? 0
            sum += v * weights[i]
        }
        let r = sum % 11
        let expected: Character = r == 10 ? "X" : Character(String(r))
        return chars[8] == expected
    }

    static func decode(_ raw: String) async throws -> VehicleIdentity {
        let vin = clean(raw)
        if let problem = validate(vin) { throw Failure.invalid(problem) }
        guard let url = URL(string: "https://vpic.nhtsa.dot.gov/api/vehicles/DecodeVinValues/\(vin)?format=json") else {
            throw Failure.invalid("That VIN can't be looked up.")
        }
        let data: Data
        do {
            data = try await URLSession.shared.data(from: url).0
        } catch {
            throw Failure.network
        }
        struct Response: Decodable { let Results: [[String: String?]] }
        guard let row = try? JSONDecoder().decode(Response.self, from: data).Results.first else { throw Failure.notFound }
        func field(_ key: String) -> String {
            (row[key] ?? nil)?.trimmingCharacters(in: .whitespaces) ?? ""
        }
        var v = VehicleIdentity()
        v.vin = vin
        v.year = field("ModelYear")
        v.make = field("Make").capitalized
        v.model = field("Model")
        v.trim = [field("Trim"), field("Series")].first { !$0.isEmpty } ?? ""
        v.body = field("BodyClass")
        v.drive = field("DriveType")
        guard !v.make.isEmpty, !v.model.isEmpty else { throw Failure.notFound }
        return v
    }
}
