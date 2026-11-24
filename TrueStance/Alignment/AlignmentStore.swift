import Foundation

final class AlignmentStore: ObservableObject {
    @Published private(set) var vehicles: [VehicleProfile] = [] {
        didSet { save(vehicles, key: "vehicles") }
    }
    @Published private(set) var selectedVehicleID: UUID? {
        didSet { UserDefaults.standard.set(selectedVehicleID?.uuidString, forKey: "selectedVehicle") }
    }
    @Published private(set) var history: [AlignmentResult] = []
    @Published var voiceEnabled: Bool {
        didSet { UserDefaults.standard.set(voiceEnabled, forKey: "voiceEnabled") }
    }
    @Published var useBar: Bool {
        didSet { UserDefaults.standard.set(useBar, forKey: "useBar") }
    }
    @Published private(set) var referenceIDs: [String: UUID] = [:] {
        didSet { save(referenceIDs, key: "referenceIDs") }
    }
    @Published private(set) var freeCheckUsed = false
    @Published private(set) var recheckReminder = false
    @Published private(set) var events: [CarEvent] = [] {
        didSet { save(events, key: "events") }
    }

    private let historyURL = FileStore.documents.appendingPathComponent("history.json")
    private static let recheckID = "recheck"

    /// The car the user is currently measuring.
    var profile: VehicleProfile {
        get { vehicles.first { $0.id == selectedVehicleID } ?? vehicles[0] }
        set {
            guard let i = vehicles.firstIndex(where: { $0.id == newValue.id }) else { return }
            vehicles[i] = newValue
        }
    }

    init() {
        voiceEnabled = UserDefaults.standard.object(forKey: "voiceEnabled") as? Bool ?? true
        useBar = UserDefaults.standard.bool(forKey: "useBar")

        var list = Self.load([VehicleProfile].self, key: "vehicles") ?? []
        if list.isEmpty {
            var legacy = Self.load(VehicleProfile.self, key: "profile") ?? VehicleProfile()
            if legacy.name == "My car" { legacy.name = "" }
            list = [legacy]
        }
        vehicles = list
        let savedID = UserDefaults.standard.string(forKey: "selectedVehicle").flatMap(UUID.init(uuidString:))
        selectedVehicleID = list.contains { $0.id == savedID } ? savedID : list[0].id
        save(list, key: "vehicles")

        if let data = try? Data(contentsOf: historyURL),
           let items = try? JSONDecoder().decode([AlignmentResult].self, from: data) {
            history = items
        }
        referenceIDs = Self.load([String: UUID].self, key: "referenceIDs") ?? [:]
        events = Self.load([CarEvent].self, key: "events") ?? []
        freeCheckUsed = UserDefaults.standard.object(forKey: "freeCheckUsed") as? Bool ?? !history.isEmpty
        recheckReminder = UserDefaults.standard.bool(forKey: "recheckReminder")
    }

    func resetFreeCheck() {
        freeCheckUsed = false
        UserDefaults.standard.set(false, forKey: "freeCheckUsed")
    }

    // MARK: Vehicles

    func select(_ id: UUID) {
        guard vehicles.contains(where: { $0.id == id }) else { return }
        selectedVehicleID = id
    }

    @discardableResult
    func addVehicle() -> VehicleProfile {
        var p = VehicleProfile()
        var n = vehicles.count + 1
        while vehicles.contains(where: { $0.displayName == "Car \(n)" }) { n += 1 }
        p.name = "Car \(n)"
        vehicles.append(p)
        selectedVehicleID = p.id
        return p
    }

    func deleteVehicle(_ id: UUID) {
        guard vehicles.count > 1 else { return }
        vehicles.removeAll { $0.id == id }
        if selectedVehicleID == id { selectedVehicleID = vehicles[0].id }
    }

    // MARK: History

    func add(_ result: AlignmentResult) {
        history.insert(result, at: 0)
        if reference(for: result) == nil { referenceIDs[result.vehicleName] = result.id }
        persistHistory()
        freeCheckUsed = true
        UserDefaults.standard.set(true, forKey: "freeCheckUsed")
        if recheckReminder { scheduleRecheck(from: result.date) }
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

    // MARK: Reminders

    @MainActor
    func setRecheckReminder(_ on: Bool) async -> Bool {
        if on {
            guard await Reminders.requestAccess() else { return false }
            recheckReminder = true
            UserDefaults.standard.set(true, forKey: "recheckReminder")
            if let last = history.first { scheduleRecheck(from: last.date) }
        } else {
            recheckReminder = false
            UserDefaults.standard.set(false, forKey: "recheckReminder")
            Reminders.cancel(id: Self.recheckID)
        }
        return true
    }

    @MainActor
    func log(_ kind: CarEventKind) async -> Bool {
        let event = CarEvent(kind: kind, vehicleName: profile.displayName)
        events.append(event)
        return await Reminders.schedule(id: "event-\(event.id.uuidString)",
                                        title: "Time to re-check your alignment",
                                        body: kind.reminderBody,
                                        after: kind.delayDays * 24 * 3600)
    }

    private func scheduleRecheck(from date: Date) {
        let wait = date.addingTimeInterval(Reminders.recheckInterval).timeIntervalSinceNow
        Task {
            await Reminders.schedule(id: Self.recheckID,
                                     title: "Time for an alignment check",
                                     body: "It's been about six months since your last TrueStance check.",
                                     after: wait)
        }
    }

    // MARK: Persistence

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
