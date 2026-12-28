import Flutter
import UIKit
import UserNotifications

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  private var notificationsChannel: FlutterMethodChannel?
  private var pendingLaunchDestination: String?

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    UNUserNotificationCenter.current().delegate = self
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)

    let channel = FlutterMethodChannel(
      name: "com.homebase.homebase/notifications",
      binaryMessenger: engineBridge.applicationRegistrar.messenger()
    )
    notificationsChannel = channel

    channel.setMethodCallHandler { [weak self] call, result in
      guard let self = self else {
        result(nil)
        return
      }
      switch call.method {
      case "hasPermission":
        UNUserNotificationCenter.current().getNotificationSettings { settings in
          let granted: Bool
          switch settings.authorizationStatus {
          case .authorized, .provisional, .ephemeral:
            granted = true
          default:
            granted = false
          }
          DispatchQueue.main.async {
            result(granted)
          }
        }

      case "requestPermission":
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge]) { granted, _ in
          DispatchQueue.main.async {
            result(granted)
          }
        }

      case "scheduleTodoReminder":
        guard
          let args = call.arguments as? [String: Any],
          let id = args["id"] as? String,
          let title = args["title"] as? String,
          let triggerAtMillis = (args["triggerAtMillis"] as? NSNumber)?.doubleValue
        else {
          result(FlutterError(code: "INVALID_ARGS", message: "Missing todo reminder fields", details: nil))
          return
        }

        let triggerDate = Date(timeIntervalSince1970: triggerAtMillis / 1000.0)
        let identifier = "todo-\(id)"
        if triggerDate <= Date() {
          UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [identifier])
          UNUserNotificationCenter.current().removeDeliveredNotifications(withIdentifiers: [identifier])
          result(nil)
          return
        }

        let content = UNMutableNotificationContent()
        content.title = "To-Do Reminder"
        content.body = title
        content.sound = .default
        content.userInfo = ["destination": "myDay"]

        let components = Calendar.current.dateComponents(
          [.year, .month, .day, .hour, .minute, .second],
          from: triggerDate
        )
        let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: false)
        let request = UNNotificationRequest(identifier: identifier, content: content, trigger: trigger)
        UNUserNotificationCenter.current().add(request) { _ in
          DispatchQueue.main.async {
            result(nil)
          }
        }

      case "cancelTodoReminder":
        if let args = call.arguments as? [String: Any], let id = args["id"] as? String {
          let identifier = "todo-\(id)"
          UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [identifier])
          UNUserNotificationCenter.current().removeDeliveredNotifications(withIdentifiers: [identifier])
        }
        result(nil)

      case "startPomodoroNotifications":
        guard let args = call.arguments as? [String: Any] else {
          result(nil)
          return
        }
        let completeTitle = (args["completeTitle"] as? String) ?? "Session Complete"
        let completeBody = (args["completeBody"] as? String) ?? "Ready for your next session."
        let targetEndMillis = (args["targetEndMillis"] as? NSNumber)?.doubleValue ?? 0
        let chimeEnabled = (args["chimeEnabled"] as? Bool) ?? true

        let identifier = "pomodoro-complete"
        let triggerDate = Date(timeIntervalSince1970: targetEndMillis / 1000.0)
        if triggerDate <= Date() {
          UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [identifier])
          UNUserNotificationCenter.current().removeDeliveredNotifications(withIdentifiers: [identifier])
          result(nil)
          return
        }

        let content = UNMutableNotificationContent()
        content.title = completeTitle
        content.body = completeBody
        if chimeEnabled {
          content.sound = .default
        }
        content.userInfo = ["destination": "pomodoro"]

        let components = Calendar.current.dateComponents(
          [.year, .month, .day, .hour, .minute, .second],
          from: triggerDate
        )
        let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: false)
        let request = UNNotificationRequest(identifier: identifier, content: content, trigger: trigger)
        UNUserNotificationCenter.current().add(request) { _ in
          DispatchQueue.main.async {
            result(nil)
          }
        }

      case "cancelPomodoroNotifications":
        let identifier = "pomodoro-complete"
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [identifier])
        UNUserNotificationCenter.current().removeDeliveredNotifications(withIdentifiers: [identifier])
        result(nil)

      case "cancelAll":
        UNUserNotificationCenter.current().removeAllPendingNotificationRequests()
        UNUserNotificationCenter.current().removeAllDeliveredNotifications()
        result(nil)

      case "getInitialDestination":
        let dest = self.pendingLaunchDestination
        self.pendingLaunchDestination = nil
        result(dest)

      case "canScheduleExactAlarms", "isIgnoringBatteryOptimizations":
        result(true)

      case "openExactAlarmSettings", "requestIgnoreBatteryOptimizations":
        result(nil)

      default:
        result(FlutterMethodNotImplemented)
      }
    }
  }

  override func userNotificationCenter(
    _ center: UNUserNotificationCenter,
    willPresent notification: UNNotification,
    withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
  ) {
    if #available(iOS 14.0, *) {
      completionHandler([.banner, .list, .sound])
    } else {
      completionHandler([.alert, .sound])
    }
  }

  override func userNotificationCenter(
    _ center: UNUserNotificationCenter,
    didReceive response: UNNotificationResponse,
    withCompletionHandler completionHandler: @escaping () -> Void
  ) {
    if let destination = response.notification.request.content.userInfo["destination"] as? String {
      if let channel = notificationsChannel {
        channel.invokeMethod("onNotificationTap", arguments: destination)
      } else {
        pendingLaunchDestination = destination
      }
    }
    completionHandler()
  }
}
