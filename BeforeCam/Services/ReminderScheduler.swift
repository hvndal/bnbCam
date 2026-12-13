import Foundation
import UserNotifications

/// 100% on-device local notification scheduler for check-in and check-out evidence reminders.
enum ReminderScheduler {
    static let storageKey = "remindersEnabled"
    /// 0 (off), 60 or 90: days after check-out before the optional cleanup reminder.
    static let cleanupKey = "cleanupReminderDays"

    static var cleanupDays: Int {
        let value = UserDefaults.standard.integer(forKey: cleanupKey)
        return value == 60 || value == 90 ? value : 0
    }

    /// When the cleanup reminder for a stay fires: 9:00 on the day `days` after check-out.
    static func cleanupFireDate(checkOut: Date, days: Int, calendar: Calendar = .current) -> Date? {
        guard days > 0, let day = calendar.date(byAdding: .day, value: days, to: checkOut) else { return nil }
        return calendar.date(bySettingHour: 9, minute: 0, second: 0, of: day)
    }

    static func schedule(for stay: Stay) async {
        let stayReminders = UserDefaults.standard.bool(forKey: storageKey)
        let cleanup = cleanupDays
        cancel(for: stay.id)
        guard stayReminders || cleanup > 0 else { return }
        let center = UNUserNotificationCenter.current()
        let granted = (try? await center.requestAuthorization(options: [.alert, .sound, .badge])) ?? false
        guard granted else { return }

        let cal = Calendar.current
        let now = Date()

        // 3. Optional cleanup reminder, 60 or 90 days after check-out, once every claim deadline has passed.
        if let fire = cleanupFireDate(checkOut: stay.checkOut, days: cleanup, calendar: cal), fire > now {
            let content = UNMutableNotificationContent()
            content.title = "BeforeCam · \(stay.name)"
            content.body = L("reminder.cleanup.body")
            content.sound = .default
            let comps = cal.dateComponents([.year, .month, .day, .hour, .minute], from: fire)
            let req = UNNotificationRequest(
                identifier: "beforecam.cleanup.\(stay.id.uuidString)",
                content: content,
                trigger: UNCalendarNotificationTrigger(dateMatching: comps, repeats: false)
            )
            try? await center.add(req)
        }

        guard stayReminders else { return }

        // 1. Check-in morning reminder (9:00 AM on check-in date, if still in future)
        if let checkInFire = cal.date(bySettingHour: 9, minute: 0, second: 0, of: stay.checkIn), checkInFire > now {
            let content = UNMutableNotificationContent()
            content.title = "BeforeCam · \(stay.name)"
            content.body = L("reminder.checkin.body")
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
            content.body = L("reminder.checkout.body")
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
            "beforecam.checkout.\(stayID.uuidString)",
            "beforecam.cleanup.\(stayID.uuidString)"
        ])
    }

    /// Re-applies the reminder settings to every stay, for example after the cleanup setting changes.
    static func resync(_ stays: [Stay]) async {
        for stay in stays {
            await schedule(for: stay)
        }
    }
}
