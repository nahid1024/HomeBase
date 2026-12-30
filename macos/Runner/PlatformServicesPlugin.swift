import AuthenticationServices
import Cocoa
import FlutterMacOS
import UniformTypeIdentifiers
import UserNotifications
import os.log

final class PlatformServicesPlugin: NSObject, ASWebAuthenticationPresentationContextProviding {
  private let notificationsChannel: FlutterMethodChannel
  private let backupChannel: FlutterMethodChannel
  private let chimeChannel: FlutterMethodChannel
  private let oauthChannel: FlutterMethodChannel
  private let dndChannel: FlutterMethodChannel

  private let onOpenFullApp: () -> Void
  private let onModalPanelStateChanged: (Bool) -> Void

  private var pendingLaunchDestination: String?
  private var isBackupPanelOpen = false
  private var activeOAuthSession: ASWebAuthenticationSession?
  private let dndQueue = DispatchQueue(label: "com.homebase.homebase.dnd")
  private static let dndActiveDefaultsKey = "hb.macos.dndActiveByHomeBase"
  private static let dndLog = OSLog(subsystem: "com.homebase.homebase", category: "DND")
  private var didEnableDndByHomeBase: Bool = UserDefaults.standard.bool(
    forKey: "hb.macos.dndActiveByHomeBase"
  )

  private enum DndShortcutTarget {
    case single(name: String)
    case pair
  }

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
    oauthChannel = FlutterMethodChannel(
      name: "com.homebase.homebase/macos_oauth",
      binaryMessenger: messenger
    )
    dndChannel = FlutterMethodChannel(
      name: "com.homebase.homebase/dnd",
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

    oauthChannel.setMethodCallHandler { [weak self] call, result in
      self?.handleOAuthCall(call, result: result)
    }

    dndChannel.setMethodCallHandler { [weak self] call, result in
      self?.handleDndCall(call, result: result)
    }
  }

  func handleNotificationResponse(_ response: UNNotificationResponse) {
    if let destination = response.notification.request.content.userInfo["destination"] as? String {
      pendingLaunchDestination = destination
      notificationsChannel.invokeMethod("onNotificationTap", arguments: destination)
    }
  }

  func cleanup() {
    pauseRunningPomodoroOnTerminate()
    dndQueue.sync {
      guard didEnableDndByHomeBase else { return }
      setDndActiveFlag(false)
      _ = setMacOsDnd(enabled: false)
    }
  }

  private func setDndActiveFlag(_ active: Bool) {
    didEnableDndByHomeBase = active
    UserDefaults.standard.set(active, forKey: Self.dndActiveDefaultsKey)
    UserDefaults.standard.synchronize()
  }

  private func pauseRunningPomodoroOnTerminate() {
    let defaults = UserDefaults.standard
    guard defaults.bool(forKey: "flutter.hb.pomodoro.isRunning") else { return }

    let mode = defaults.string(forKey: "flutter.hb.pomodoro.mode") ?? "focus"
    let focusMins = max(
      1,
      min(120, defaults.object(forKey: "flutter.hb.pomodoro.focusMinutes") as? Int ?? 25)
    )
    let shortMins = max(
      1,
      min(60, defaults.object(forKey: "flutter.hb.pomodoro.shortBreakMinutes") as? Int ?? 5)
    )
    let longMins = max(
      1,
      min(90, defaults.object(forKey: "flutter.hb.pomodoro.longBreakMinutes") as? Int ?? 15)
    )
    let totalSeconds: Int
    switch mode {
    case "shortBreak":
      totalSeconds = shortMins * 60
    case "longBreak":
      totalSeconds = longMins * 60
    default:
      totalSeconds = focusMins * 60
    }

    let rawFallback =
      defaults.object(forKey: "flutter.hb.pomodoro.remainingSeconds") as? Int ?? totalSeconds
    let safeFallback = max(1, min(totalSeconds, rawFallback > 0 ? rawFallback : totalSeconds))
    let nowMs = Int64(Date().timeIntervalSince1970 * 1000.0)
    let remaining: Int
    if let targetEndNum = defaults.object(forKey: "flutter.hb.pomodoro.targetEndTimeMs") as? NSNumber {
      let diffSec = Int((targetEndNum.int64Value - nowMs) / 1000)
      remaining = diffSec > 0 ? min(totalSeconds, diffSec) : safeFallback
    } else {
      remaining = safeFallback
    }

    defaults.set(false, forKey: "flutter.hb.pomodoro.isRunning")
    defaults.set(remaining, forKey: "flutter.hb.pomodoro.remainingSeconds")
    defaults.removeObject(forKey: "flutter.hb.pomodoro.targetEndTimeMs")
    defaults.set(nowMs, forKey: "flutter.hb.sync.pomodoroTimerStateUpdatedAt")
    defaults.synchronize()

    let center = UNUserNotificationCenter.current()
    let identifier = "pomodoro-complete"
    center.removePendingNotificationRequests(withIdentifiers: [identifier])
    center.removeDeliveredNotifications(withIdentifiers: [identifier])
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

  private func activateApp() {
    NSApp.activate(ignoringOtherApps: true)
    NSRunningApplication.current.activate(
      options: [.activateAllWindows, .activateIgnoringOtherApps]
    )
  }

  // MARK: - Do Not Disturb (macOS Focus via Shortcuts Events)

  private func handleDndCall(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    switch call.method {
    case "hasPolicyAccess":
      dndQueue.async { [weak self] in
        let available = self?.detectDndShortcutTarget() != nil
        DispatchQueue.main.async {
          result(available)
        }
      }

    case "openPolicyAccessSettings":
      DispatchQueue.main.async {
        // Close the floating menu bar popover so it does not cover Shortcuts.app.
        (NSApp.delegate as? AppDelegate)?.menuBarController?.closePopover()
        if let shortcutUrl = Bundle.main.url(
          forResource: "HomeBase DND",
          withExtension: "shortcut"
        ) {
          NSWorkspace.shared.open(shortcutUrl)
        } else if let appUrl = URL(string: "shortcuts://") {
          NSWorkspace.shared.open(appUrl)
        }
        result(nil)
      }

    case "enableFocusDnd":
      dndQueue.async { [weak self] in
        guard let self = self else {
          DispatchQueue.main.async { result(false) }
          return
        }
        let ok = self.setMacOsDnd(enabled: true)
        if ok {
          self.setDndActiveFlag(true)
        }
        DispatchQueue.main.async {
          result(ok)
        }
      }

    case "restorePreviousDnd":
      dndQueue.async { [weak self] in
        guard let self = self else {
          DispatchQueue.main.async { result(nil) }
          return
        }
        if self.didEnableDndByHomeBase {
          self.setDndActiveFlag(false)
          _ = self.setMacOsDnd(enabled: false)
        }
        DispatchQueue.main.async {
          result(nil)
        }
      }

    default:
      result(FlutterMethodNotImplemented)
    }
  }

  private func detectDndShortcutTarget() -> DndShortcutTarget? {
    // v2 bundled "HomeBase DND" has 6 actions (Get Text from Input + If + Set Focus On +
    // Otherwise + Set Focus Off + End If). Earlier 5-action builds lacked string coercion
    // on Shortcut Input and failed with AppleScript error -1753; require >= 6 actions so
    // users with the older shortcut are prompted to replace it. Also support "HomeBase DND 1"
    // .. "HomeBase DND 5" if the user chose "Keep Both" when importing, and the explicit On/Off pair.
    // Never iterate `every shortcut` (AppleEvent core/cnte), because App Sandbox scripting-targets
    // for com.apple.shortcuts.run denies core/cnte with errAEPrivilegeError (-10004).
    let candidateChecks = [
      "HomeBase DND",
      "HomeBase DND 1",
      "HomeBase DND 2",
      "HomeBase DND 3",
      "HomeBase DND 4",
      "HomeBase DND 5",
    ].map { name in
      let escaped = Self.escapeAppleScriptString(name)
      return """
        if exists shortcut "\(escaped)" then
          if (action count of shortcut "\(escaped)") >= 6 then
            return "single:\(escaped)"
          end if
        end if
      """
    }.joined(separator: "\n")

    let source = """
    tell application id "com.apple.shortcuts.events"
    \(candidateChecks)
      if (exists shortcut "HomeBase DND On") and (exists shortcut "HomeBase DND Off") then
        return "pair"
      end if
      return ""
    end tell
    """
    var error: NSDictionary?
    guard let script = NSAppleScript(source: source) else { return nil }
    let output = script.executeAndReturnError(&error)
    if let error = error {
      let description = String(describing: error)
      os_log("HomeBase DND detect error: %{public}@", log: Self.dndLog, type: .error, description)
      NSLog("HomeBase DND detect error: %@", error)
      return nil
    }
    guard let raw = output.stringValue, !raw.isEmpty else {
      return nil
    }
    if raw == "pair" {
      return .pair
    }
    if raw.hasPrefix("single:") {
      let name = String(raw.dropFirst("single:".count))
      return name.isEmpty ? nil : .single(name: name)
    }
    return nil
  }

  private static func escapeAppleScriptString(_ value: String) -> String {
    value
      .replacingOccurrences(of: "\\", with: "\\\\")
      .replacingOccurrences(of: "\"", with: "\\\"")
  }

  private func setMacOsDnd(enabled: Bool) -> Bool {
    guard let target = detectDndShortcutTarget() else { return false }
    let source: String
    switch target {
    case .pair:
      let shortcutName = enabled ? "HomeBase DND On" : "HomeBase DND Off"
      source = """
      tell application id "com.apple.shortcuts.events"
        run shortcut "\(shortcutName)"
      end tell
      """
    case .single(let shortcutName):
      let escapedName = Self.escapeAppleScriptString(shortcutName)
      let inputText = enabled ? "on" : "off"
      source = """
      tell application id "com.apple.shortcuts.events"
        run shortcut "\(escapedName)" with input "\(inputText)"
      end tell
      """
    }
    var error: NSDictionary?
    guard let script = NSAppleScript(source: source) else { return false }
    _ = script.executeAndReturnError(&error)
    if let error = error {
      let description = String(describing: error)
      os_log(
        "HomeBase DND run error (enabled=%{public}@): %{public}@",
        log: Self.dndLog,
        type: .error,
        enabled ? "true" : "false",
        description
      )
      NSLog("HomeBase DND run error (enabled=%@): %@", enabled ? "true" : "false", error)
      return false
    }
    return true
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
