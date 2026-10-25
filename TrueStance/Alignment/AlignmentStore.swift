import Foundation

final class AlignmentStore: ObservableObject {
    @Published var profile: VehicleProfile {
        didSet { save(profile, key: "profile") }
    }
    @Published private(set) var history: [AlignmentResult] = []
    @Published var voiceEnabled: Bool {
        didSet { UserDefaults.standard.set(voiceEnabled, forKey: "voiceEnabled") }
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
    }

    func add(_ result: AlignmentResult) {
        history.insert(result, at: 0)
        persistHistory()
    }

    func delete(at offsets: IndexSet) {
        history.remove(atOffsets: offsets)
        persistHistory()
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
