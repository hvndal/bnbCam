import Foundation
import UserNotifications

/// 100% on-device local notification scheduler for check-in and check-out evidence reminders.
enum ReminderScheduler {
    static let storageKey = "remindersEnabled"

    static func schedule(for stay: Stay) async {
        guard UserDefaults.standard.bool(forKey: storageKey) else { return }
        let center = UNUserNotificationCenter.current()
        let granted = (try? await center.requestAuthorization(options: [.alert, .sound, .badge])) ?? false
        guard granted else { return }

        cancel(for: stay.id)
        let cal = Calendar.current
        let now = Date()

        // 1. Check-in morning reminder (9:00 AM on check-in date, if still in future)
        if let checkInFire = cal.date(bySettingHour: 9, minute: 0, second: 0, of: stay.checkIn), checkInFire > now {
            let content = UNMutableNotificationContent()
            content.title = "BeforeCam · \(stay.name)"
            content.body = "Take sealed check-in photos before unpacking."
            content.sound = .default
            let comps = cal.dateComponents([.year, .month, .day, .hour, .minute], from: checkInFire)
            let req = UNNotificationRequest(
                identifier: "beforecam.checkin.\(stay.id.uuidString)",
                content: content,
                trigger: UNCalendarNotificationTrigger(dateMatching: comps, repeats: false)
            )
            try? await center.add(req)
        }

        // 2. Check-out morning reminder (9:00 AM on check-out date, if still in future)
        if let checkOutFire = cal.date(bySettingHour: 9, minute: 0, second: 0, of: stay.checkOut), checkOutFire > now {
            let content = UNMutableNotificationContent()
            content.title = "BeforeCam · \(stay.name)"
            content.body = "Capture sealed check-out proof before locking up."
            content.sound = .default
            let comps = cal.dateComponents([.year, .month, .day, .hour, .minute], from: checkOutFire)
            let req = UNNotificationRequest(
                identifier: "beforecam.checkout.\(stay.id.uuidString)",
                content: content,
                trigger: UNCalendarNotificationTrigger(dateMatching: comps, repeats: false)
            )
            try? await center.add(req)
        }
    }

    static func cancel(for stayID: UUID) {
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [
            "beforecam.checkin.\(stayID.uuidString)",
            "beforecam.checkout.\(stayID.uuidString)"
        ])
    }
}
