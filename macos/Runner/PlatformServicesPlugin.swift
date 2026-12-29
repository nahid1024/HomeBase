import AuthenticationServices
import Cocoa
import FlutterMacOS
import IOKit.pwr_mgt
import UniformTypeIdentifiers
import UserNotifications

final class PlatformServicesPlugin: NSObject, ASWebAuthenticationPresentationContextProviding {
  private let notificationsChannel: FlutterMethodChannel
  private let backupChannel: FlutterMethodChannel
  private let chimeChannel: FlutterMethodChannel
  private let displayChannel: FlutterMethodChannel
  private let oauthChannel: FlutterMethodChannel

  private let onOpenFullApp: () -> Void
  private let onModalPanelStateChanged: (Bool) -> Void

  private var pendingLaunchDestination: String?
  private var isBackupPanelOpen = false
  private var displayAssertionID: IOPMAssertionID = 0
  private var hasDisplayAssertion = false
  private var activeOAuthSession: ASWebAuthenticationSession?

  init(
    messenger: FlutterBinaryMessenger,
    onOpenFullApp: @escaping () -> Void,
    onModalPanelStateChanged: @escaping (Bool) -> Void
  ) {
    self.onOpenFullApp = onOpenFullApp
    self.onModalPanelStateChanged = onModalPanelStateChanged

    notificationsChannel = FlutterMethodChannel(
      name: "com.homebase.homebase/notifications",
      binaryMessenger: messenger
    )
    backupChannel = FlutterMethodChannel(
      name: "com.homebase.homebase/backup",
      binaryMessenger: messenger
    )
    chimeChannel = FlutterMethodChannel(
      name: "com.homebase.homebase/chime",
      binaryMessenger: messenger
    )
    displayChannel = FlutterMethodChannel(
      name: "com.homebase.homebase/display",
      binaryMessenger: messenger
    )
    oauthChannel = FlutterMethodChannel(
      name: "com.homebase.homebase/macos_oauth",
      binaryMessenger: messenger
    )

    super.init()

    registerHandlers()
  }

  private func registerHandlers() {
    notificationsChannel.setMethodCallHandler { [weak self] call, result in
      self?.handleNotificationsCall(call, result: result)
    }

    backupChannel.setMethodCallHandler { [weak self] call, result in
      self?.handleBackupCall(call, result: result)
    }

    chimeChannel.setMethodCallHandler { [weak self] call, result in
      self?.handleChimeCall(call, result: result)
    }

    displayChannel.setMethodCallHandler { [weak self] call, result in
      self?.handleDisplayCall(call, result: result)
    }

    oauthChannel.setMethodCallHandler { [weak self] call, result in
      self?.handleOAuthCall(call, result: result)
    }
  }

  func handleNotificationResponse(_ response: UNNotificationResponse) {
    if let destination = response.notification.request.content.userInfo["destination"] as? String {
      pendingLaunchDestination = destination
      notificationsChannel.invokeMethod("onNotificationTap", arguments: destination)
    }
  }

  func cleanup() {
    releaseDisplayAssertion()
  }

  // MARK: - Notifications

  private func handleNotificationsCall(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    let center = UNUserNotificationCenter.current()

    switch call.method {
    case "hasPermission":
      center.getNotificationSettings { settings in
        let granted: Bool
        switch settings.authorizationStatus {
        case .authorized, .provisional:
          granted = true
        default:
          granted = false
        }
        DispatchQueue.main.async {
          result(granted)
        }
      }

    case "requestPermission":
      center.requestAuthorization(options: [.alert, .sound, .badge]) { granted, _ in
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
        center.removePendingNotificationRequests(withIdentifiers: [identifier])
        center.removeDeliveredNotifications(withIdentifiers: [identifier])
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
      center.add(request) { _ in
        DispatchQueue.main.async {
          result(nil)
        }
      }

    case "cancelTodoReminder":
      if let args = call.arguments as? [String: Any], let id = args["id"] as? String {
        let identifier = "todo-\(id)"
        center.removePendingNotificationRequests(withIdentifiers: [identifier])
        center.removeDeliveredNotifications(withIdentifiers: [identifier])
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
        center.removePendingNotificationRequests(withIdentifiers: [identifier])
        center.removeDeliveredNotifications(withIdentifiers: [identifier])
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
      center.add(request) { _ in
        DispatchQueue.main.async {
          result(nil)
        }
      }

    case "cancelPomodoroNotifications":
      let identifier = "pomodoro-complete"
      center.removePendingNotificationRequests(withIdentifiers: [identifier])
      center.removeDeliveredNotifications(withIdentifiers: [identifier])
      result(nil)

    case "cancelAll":
      center.removeAllPendingNotificationRequests()
      center.removeAllDeliveredNotifications()
      result(nil)

    case "getInitialDestination":
      let destination = pendingLaunchDestination
      pendingLaunchDestination = nil
      result(destination)

    case "canScheduleExactAlarms", "isIgnoringBatteryOptimizations":
      result(true)

    case "openExactAlarmSettings", "requestIgnoreBatteryOptimizations":
      result(nil)

    default:
      result(FlutterMethodNotImplemented)
    }
  }

  // MARK: - Backup

  private func handleBackupCall(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    switch call.method {
    case "saveBackupFile":
      guard
        let args = call.arguments as? [String: Any],
        let content = args["content"] as? String
      else {
        result(FlutterError(code: "INVALID_ARGS", message: "Missing backup content", details: nil))
        return
      }
      if isBackupPanelOpen {
        result(FlutterError(code: "BUSY", message: "Another file operation is in progress", details: nil))
        return
      }
      let fileName = (args["fileName"] as? String) ?? "homebase_backup.json"

      isBackupPanelOpen = true
      onModalPanelStateChanged(true)
      activateApp()

      let panel = NSSavePanel()
      panel.nameFieldStringValue = fileName
      panel.canCreateDirectories = true
      panel.allowedContentTypes = [.json]

      panel.begin { [weak self] response in
        DispatchQueue.main.async {
          self?.isBackupPanelOpen = false
          self?.onModalPanelStateChanged(false)

          guard response == .OK, let url = panel.url else {
            result(false)
            return
          }
          do {
            try content.write(to: url, atomically: true, encoding: .utf8)
            result(true)
          } catch {
            result(
              FlutterError(
                code: "WRITE_ERROR",
                message: error.localizedDescription,
                details: nil
              )
            )
          }
        }
      }

    case "pickBackupFile":
      if isBackupPanelOpen {
        result(FlutterError(code: "BUSY", message: "Another file operation is in progress", details: nil))
        return
      }

      isBackupPanelOpen = true
      onModalPanelStateChanged(true)
      activateApp()

      let panel = NSOpenPanel()
      panel.canChooseFiles = true
      panel.canChooseDirectories = false
      panel.allowsMultipleSelection = false
      panel.allowedContentTypes = [.json]

      panel.begin { [weak self] response in
        DispatchQueue.main.async {
          self?.isBackupPanelOpen = false
          self?.onModalPanelStateChanged(false)

          guard response == .OK, let url = panel.url else {
            result(nil)
            return
          }
          do {
            let content = try String(contentsOf: url, encoding: .utf8)
            result(content)
          } catch {
            result(
              FlutterError(
                code: "READ_ERROR",
                message: error.localizedDescription,
                details: nil
              )
            )
          }
        }
      }

    default:
      result(FlutterMethodNotImplemented)
    }
  }

  // MARK: - Chime

  private func handleChimeCall(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    switch call.method {
    case "playChime":
      DispatchQueue.main.async {
        if let sound = NSSound(named: NSSound.Name("Glass")) {
          sound.play()
        } else {
          NSSound.beep()
        }
        result(nil)
      }

    case "pickChimeSound":
      result(nil)

    default:
      result(FlutterMethodNotImplemented)
    }
  }

  // MARK: - Display Wake Lock

  private func handleDisplayCall(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    guard call.method == "setKeepScreenOn" else {
      result(FlutterMethodNotImplemented)
      return
    }
    let enabled = (call.arguments as? [String: Any])?["enabled"] as? Bool ?? false
    if enabled {
      acquireDisplayAssertion()
    } else {
      releaseDisplayAssertion()
    }
    result(nil)
  }

  private func activateApp() {
    if #available(macOS 14.0, *) {
      NSApp.activate()
    } else {
      NSApp.activate(ignoringOtherApps: true)
    }
    NSRunningApplication.current.activate()
  }

  private func acquireDisplayAssertion() {
    guard !hasDisplayAssertion else { return }
    var assertionID: IOPMAssertionID = 0
    let status = IOPMAssertionCreateWithName(
      kIOPMAssertionTypePreventUserIdleDisplaySleep as CFString,
      IOPMAssertionLevel(kIOPMAssertionLevelOn),
      "HomeBase active session" as CFString,
      &assertionID
    )
    if status == kIOReturnSuccess {
      displayAssertionID = assertionID
      hasDisplayAssertion = true
    }
  }

  private func releaseDisplayAssertion() {
    guard hasDisplayAssertion else { return }
    IOPMAssertionRelease(displayAssertionID)
    displayAssertionID = 0
    hasDisplayAssertion = false
  }

  // MARK: - Native OAuth (ASWebAuthenticationSession)

  func presentationAnchor(for session: ASWebAuthenticationSession) -> ASPresentationAnchor {
    if let key = NSApp.keyWindow {
      return key
    }
    if let main = (NSApp.delegate as? AppDelegate)?.mainWindow {
      return main
    }
    return NSApp.windows.first ?? NSWindow()
  }

  private func handleOAuthCall(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    guard call.method == "authenticate" else {
      result(FlutterMethodNotImplemented)
      return
    }
    guard
      let args = call.arguments as? [String: Any],
      let authUrlString = args["authUrl"] as? String,
      let callbackScheme = args["callbackScheme"] as? String,
      let authUrl = URL(string: authUrlString)
    else {
      result(
        FlutterError(
          code: "INVALID_ARGS",
          message: "Missing OAuth parameters",
          details: nil
        )
      )
      return
    }

    if activeOAuthSession != nil {
      result(
        FlutterError(
          code: "BUSY",
          message: "Google sign-in is already in progress",
          details: nil
        )
      )
      return
    }

    DispatchQueue.main.async { [weak self] in
      guard let self = self else {
        result(nil)
        return
      }
      self.onModalPanelStateChanged(true)
      self.activateApp()

      let session = ASWebAuthenticationSession(
        url: authUrl,
        callbackURLScheme: callbackScheme
      ) { [weak self] callbackURL, error in
        DispatchQueue.main.async {
          self?.activeOAuthSession = nil
          self?.onModalPanelStateChanged(false)

          if let callbackURL = callbackURL {
            result(callbackURL.absoluteString)
            return
          }
          if let authError = error as? ASWebAuthenticationSessionError,
             authError.code == .canceledLogin
          {
            result(nil)
            return
          }
          result(
            FlutterError(
              code: "OAUTH_ERROR",
              message: error?.localizedDescription ?? "Google sign-in failed",
              details: nil
            )
          )
        }
      }
      session.presentationContextProvider = self
      session.prefersEphemeralWebBrowserSession = false
      self.activeOAuthSession = session
      if !session.start() {
        self.activeOAuthSession = nil
        self.onModalPanelStateChanged(false)
        result(
          FlutterError(
            code: "OAUTH_START_FAILED",
            message: "Unable to start Google sign-in session",
            details: nil
          )
        )
      }
    }
  }
}
