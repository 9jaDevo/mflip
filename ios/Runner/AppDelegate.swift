import Flutter
import UIKit
import UserNotifications

@main
@objc class AppDelegate: FlutterAppDelegate {
  private var eventChannel: FlutterMethodChannel?
  private var pendingEvent: String?

  override func application(
    _ app: UIApplication,
    open url: URL,
    options: [UIApplication.OpenURLOptionsKey: Any] = [:]
  ) -> Bool {
    guard url.scheme == "mflip" else {
      return super.application(app, open: url, options: options)
    }
    pendingEvent = url.absoluteString
    eventChannel?.invokeMethod("available", arguments: nil)
    return true
  }

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    GeneratedPluginRegistrant.register(with: self)
    if let controller = window?.rootViewController as? FlutterViewController {
      FlutterMethodChannel(name: "mflip/cards", binaryMessenger: controller.binaryMessenger)
        .setMethodCallHandler { [weak controller] call, result in
          guard call.method == "share", let args = call.arguments as? [String: Any],
                let bytes = args["png"] as? FlutterStandardTypedData,
                let caption = args["caption"] as? String, let image = UIImage(data: bytes.data),
                let host = controller, host.presentedViewController == nil else {
            result("unavailable")
            return
          }
          let sheet = UIActivityViewController(activityItems: [image, caption], applicationActivities: nil)
          sheet.popoverPresentationController?.sourceView = host.view
          sheet.popoverPresentationController?.sourceRect = CGRect(x: host.view.bounds.midX, y: host.view.bounds.midY, width: 1, height: 1)
          sheet.completionWithItemsHandler = { kind, done, _, error in
            let social = [UIActivity.ActivityType.message, .mail, .postToTwitter, .postToFacebook]
            let eligible = kind.map { social.contains($0) || !$0.rawValue.hasPrefix("com.apple.") } ?? false
            result(error != nil ? "failed" : !done ? "cancelled" : eligible ? "handoff" : "completed")
          }
          host.present(sheet, animated: true)
        }
      FlutterMethodChannel(name: "mflip/invite", binaryMessenger: controller.binaryMessenger)
        .setMethodCallHandler { [weak controller] call, result in
          guard call.method == "share", let text = call.arguments as? String,
                let host = controller, host.presentedViewController == nil else {
            result(false)
            return
          }
          let sheet = UIActivityViewController(activityItems: [text], applicationActivities: nil)
          sheet.popoverPresentationController?.sourceView = host.view
          sheet.popoverPresentationController?.sourceRect = CGRect(
            x: host.view.bounds.midX, y: host.view.bounds.midY, width: 1, height: 1)
          host.present(sheet, animated: true)
          result(true)
        }
      pendingEvent = (launchOptions?[.url] as? URL)?.absoluteString
      eventChannel = FlutterMethodChannel(name: "mflip/events", binaryMessenger: controller.binaryMessenger)
      eventChannel?.setMethodCallHandler { [weak self] call, result in
        guard call.method == "take" else {
          result(FlutterMethodNotImplemented)
          return
        }
        let link = self?.pendingEvent
        self?.pendingEvent = nil
        result(link)
      }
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
