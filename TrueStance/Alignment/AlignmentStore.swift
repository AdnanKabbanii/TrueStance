import Foundation

final class AlignmentStore: ObservableObject {
    @Published var profile: VehicleProfile {
        didSet { save(profile, key: "profile") }
    }
    @Published private(set) var history: [AlignmentResult] = []
    @Published var voiceEnabled: Bool {
        didSet { UserDefaults.standard.set(voiceEnabled, forKey: "voiceEnabled") }
    }
    @Published private(set) var referenceIDs: [String: UUID] = [:] {
        didSet { save(referenceIDs, key: "referenceIDs") }
    }

    private let historyURL = FileStore.documents.appendingPathComponent("history.json")

    init() {
        var loaded = Self.load(VehicleProfile.self, key: "profile") ?? VehicleProfile()
        if loaded.name == "My car" { loaded.name = "" }
        profile = loaded
        voiceEnabled = UserDefaults.standard.object(forKey: "voiceEnabled") as? Bool ?? true
        if let data = try? Data(contentsOf: historyURL),
           let items = try? JSONDecoder().decode([AlignmentResult].self, from: data) {
            history = items
        }
        referenceIDs = Self.load([String: UUID].self, key: "referenceIDs") ?? [:]
    }

    func add(_ result: AlignmentResult) {
        history.insert(result, at: 0)
        if reference(for: result) == nil { referenceIDs[result.vehicleName] = result.id }
        persistHistory()
    }

    func delete(at offsets: IndexSet) {
        let removed = offsets.map { history[$0] }
        history.remove(atOffsets: offsets)
        for r in removed where referenceIDs[r.vehicleName] == r.id {
            referenceIDs[r.vehicleName] = history.last { $0.vehicleName == r.vehicleName }?.id
        }
        persistHistory()
    }

    func reference(for result: AlignmentResult) -> AlignmentResult? {
        guard let id = referenceIDs[result.vehicleName] else { return nil }
        return history.first { $0.id == id }
    }

    func setReference(_ result: AlignmentResult) {
        referenceIDs[result.vehicleName] = result.id
    }

    func review(for result: AlignmentResult) -> AlignmentReview {
        AlignmentReview(result: result, reference: reference(for: result))
    }

    private func persistHistory() {
        if let data = try? JSONEncoder().encode(history) {
            try? data.write(to: historyURL, options: .atomic)
        }
    }

    private func save<T: Encodable>(_ value: T, key: String) {
        if let data = try? JSONEncoder().encode(value) {
            UserDefaults.standard.set(data, forKey: key)
        }
    }

    private static func load<T: Decodable>(_ type: T.Type, key: String) -> T? {
        guard let data = UserDefaults.standard.data(forKey: key) else { return nil }
        return try? JSONDecoder().decode(type, from: data)
    }
}
