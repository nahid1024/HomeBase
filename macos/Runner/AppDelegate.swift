import Cocoa
import FlutterMacOS
import UserNotifications

@main
class AppDelegate: FlutterAppDelegate, UNUserNotificationCenterDelegate {
  var flutterEngine: FlutterEngine?
  var menuBarController: MenuBarController?
  var platformServicesPlugin: PlatformServicesPlugin?
  weak var mainWindow: NSWindow?

  override func applicationWillFinishLaunching(_ notification: Notification) {
    super.applicationWillFinishLaunching(notification)
    if MenuBarController.shouldLaunchInMenuBarOnlyFromDefaults() {
      NSApp.setActivationPolicy(.accessory)
    } else {
      NSApp.setActivationPolicy(.regular)
    }
  }

  override func applicationDidFinishLaunching(_ notification: Notification) {
    UNUserNotificationCenter.current().delegate = self
    let window = mainWindow ?? mainFlutterWindow
    window?.title = "HomeBase"

    if menuBarController?.shouldLaunchInMenuBarOnly == true {
      NSApp.setActivationPolicy(.accessory)
      window?.orderOut(nil)
    } else {
      bringMainWindowToFront()
      DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) { [weak self] in
        guard self?.menuBarController?.shouldLaunchInMenuBarOnly != true else { return }
        self?.bringMainWindowToFront()
      }
      DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { [weak self] in
        guard self?.menuBarController?.shouldLaunchInMenuBarOnly != true,
              !NSApp.isActive
        else { return }
        self?.bringMainWindowToFront()
      }
    }
  }

  private func bringMainWindowToFront() {
    if NSApp.activationPolicy() != .regular {
      NSApp.setActivationPolicy(.regular)
    }
    NSApp.activate(ignoringOtherApps: true)
    NSRunningApplication.current.activate(
      options: [.activateAllWindows, .activateIgnoringOtherApps]
    )
    if let window = mainWindow
      ?? mainFlutterWindow
      ?? NSApp.windows.first(where: { $0 is MainFlutterWindow })
    {
      if window.isMiniaturized {
        window.deminiaturize(nil)
      }
      window.orderFrontRegardless()
      window.makeKeyAndOrderFront(nil)
    }
  }

  override func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
    return false
  }

  override func applicationSupportsSecureRestorableState(_ app: NSApplication) -> Bool {
    return true
  }

  override func applicationShouldHandleReopen(
    _ sender: NSApplication,
    hasVisibleWindows flag: Bool
  ) -> Bool {
    bringMainWindowToFront()
    return true
  }

  override func applicationWillTerminate(_ notification: Notification) {
    menuBarController?.cleanup()
    flutterEngine?.shutDownEngine()
    platformServicesPlugin?.cleanup()
  }

  func userNotificationCenter(
    _ center: UNUserNotificationCenter,
    willPresent notification: UNNotification,
    withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
  ) {
    completionHandler([.banner, .list, .sound])
  }

  func userNotificationCenter(
    _ center: UNUserNotificationCenter,
    didReceive response: UNNotificationResponse,
    withCompletionHandler completionHandler: @escaping () -> Void
  ) {
    DispatchQueue.main.async { [weak self] in
      self?.menuBarController?.openFullApp()
      self?.platformServicesPlugin?.handleNotificationResponse(response)
    }
    completionHandler()
  }
}
