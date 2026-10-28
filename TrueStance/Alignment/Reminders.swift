import Foundation
import UserNotifications

enum CarEventKind: String, Codable, CaseIterable, Identifiable {
    case pothole, tyres, suspension

    var id: String { rawValue }

    var title: String {
        switch self {
        case .pothole: "I hit a pothole or kerb"
        case .tyres: "I fitted new tyres"
        case .suspension: "I had suspension work done"
        }
    }

    var icon: String {
        switch self {
        case .pothole: "exclamationmark.triangle"
        case .tyres: "circle.circle"
        case .suspension: "wrench.and.screwdriver"
        }
    }

    var delayDays: Double {
        switch self {
        case .pothole: 2
        case .tyres: 14
        case .suspension: 7
        }
    }

    var reminderBody: String {
        switch self {
        case .pothole: "A hard knock can shift your alignment. Run a quick check to be sure."
        case .tyres: "New tyres have settled in. A re-check confirms nothing has moved."
        case .suspension: "Suspension work changes your alignment. Check it now."
        }
    }
}

struct CarEvent: Codable, Identifiable {
    var id = UUID()
    var date = Date()
    var kind: CarEventKind
    var vehicleName: String
}

enum Reminders {
    static let recheckInterval: TimeInterval = 182 * 24 * 3600

    static func requestAccess() async -> Bool {
        let center = UNUserNotificationCenter.current()
        let settings = await center.notificationSettings()
        switch settings.authorizationStatus {
        case .authorized, .provisional, .ephemeral:
            return true
        case .notDetermined:
            return (try? await center.requestAuthorization(options: [.alert, .sound])) ?? false
        default:
            return false
        }
    }

    @discardableResult
    static func schedule(id: String, title: String, body: String, after seconds: TimeInterval) async -> Bool {
        guard await requestAccess() else { return false }
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: max(60, seconds), repeats: false)
        let request = UNNotificationRequest(identifier: id, content: content, trigger: trigger)
        do {
            try await UNUserNotificationCenter.current().add(request)
            return true
        } catch {
            return false
        }
    }

    static func cancel(id: String) {
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [id])
    }
}
