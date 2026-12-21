import Flutter
import UIKit
import UserNotifications

@main
@objc class AppDelegate: FlutterAppDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    GeneratedPluginRegistrant.register(with: self)
    if let controller = window?.rootViewController as? FlutterViewController {
      let center = UNUserNotificationCenter.current()
      FlutterMethodChannel(name: "mflip/reminders", binaryMessenger: controller.binaryMessenger)
        .setMethodCallHandler { call, result in
          if call.method == "request" {
            center.requestAuthorization(options: [.alert, .sound]) { granted, _ in
              DispatchQueue.main.async { result(granted) }
            }
          } else if call.method == "replace", let entries = call.arguments as? [String: NSNumber] {
            let kinds = ["keysFull", "dailyStreak"]
            center.removePendingNotificationRequests(withIdentifiers: kinds)
            for kind in kinds {
              guard let ms = entries[kind] else { continue }
              let date = Date(timeIntervalSince1970: ms.doubleValue / 1000)
              guard date > Date() else { continue }
              let day = Calendar.current.startOfDay(for: date)
              let key = "mflip.scheduled." + kind
              if let previous = UserDefaults.standard.object(forKey: key) as? Date,
                  previous <= Date(), Calendar.current.startOfDay(for: previous) >= day { continue }
              let components = Calendar.current.dateComponents([.year,.month,.day,.hour,.minute,.second], from: date)
              let content = UNMutableNotificationContent()
              content.title = kind == "keysFull" ? "Vault Keys Full!" : "Keep your 7-Day Streak!"
              content.body = kind == "keysFull" ? "Your keys are ready for the crypt." : "Visit the daily vault for your login reward."
              content.sound = .default
              let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: false)
              center.add(UNNotificationRequest(identifier: kind, content: content, trigger: trigger))
              UserDefaults.standard.set(date, forKey: key)
            }
            result(nil)
          } else {
            result(FlutterMethodNotImplemented)
          }
        }
    }
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }
}
