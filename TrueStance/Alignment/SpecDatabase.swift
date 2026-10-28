import Foundation

/// One verified factory spec, bundled in specs.json. Every entry needs a real `source`.
struct SpecEntry: Codable, Identifiable {
    var make: String
    var model: String
    var yearFrom: Int
    var yearTo: Int
    var trim: String?
    var frontCamber: SpecRange?
    var rearCamber: SpecRange?
    var frontTotalToe: SpecRange?
    var rearTotalToe: SpecRange?
    var maxCrossCamber: Double?
    var source: String

    var id: String { "\(make)|\(model)|\(yearFrom)|\(yearTo)|\(trim ?? "")" }
}

enum SpecDatabase {
    static let entries: [SpecEntry] = {
        guard let url = Bundle.main.url(forResource: "specs", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let list = try? JSONDecoder().decode([SpecEntry].self, from: data) else { return [] }
        return list
    }()

    static func match(_ v: VehicleIdentity) -> [SpecEntry] {
        guard let year = Int(v.year), !v.make.isEmpty, !v.model.isEmpty else { return [] }
        let make = v.make.lowercased(), model = v.model.lowercased(), trim = v.trim.lowercased()
        return entries
            .filter { e in
                e.make.lowercased() == make
                    && e.model.lowercased() == model
                    && (e.yearFrom...e.yearTo).contains(year)
                    && (e.trim.map { trim.contains($0.lowercased()) } ?? true)
            }
            .sorted { ($0.trim != nil ? 0 : 1) < ($1.trim != nil ? 0 : 1) }
    }
}
