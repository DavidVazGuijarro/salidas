import Foundation
import UserNotifications

/// Recordatorio diario opcional. Solo se pide permiso una vez, al abrir el primer cofre.
enum Reminders {
    private static let askedKey = "salida.remindersAsked"

    static func offerDailyReminder() {
        guard !UserDefaults.standard.bool(forKey: askedKey) else { return }
        UserDefaults.standard.set(true, forKey: askedKey)

        let center = UNUserNotificationCenter.current()
        center.requestAuthorization(options: [.alert, .sound]) { granted, _ in
            guard granted else { return }
            let content = UNMutableNotificationContent()
            content.title = "Salida"
            content.body = "Tu cofre diario y las misiones de hoy te esperan."
            var when = DateComponents()
            when.hour = 19
            when.minute = 30
            let trigger = UNCalendarNotificationTrigger(dateMatching: when, repeats: true)
            let request = UNNotificationRequest(identifier: "salida.daily", content: content, trigger: trigger)
            center.add(request)
        }
    }
}
