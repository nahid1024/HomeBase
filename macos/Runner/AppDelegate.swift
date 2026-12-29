import Cocoa
import FlutterMacOS
import UserNotifications

@main
class AppDelegate: FlutterAppDelegate, UNUserNotificationCenterDelegate {
  var flutterEngine: FlutterEngine?
  var menuBarController: MenuBarController?
  var platformServicesPlugin: PlatformServicesPlugin?
  weak var mainWindow: NSWindow?

  override func applicationDidFinishLaunching(_ notification: Notification) {
    UNUserNotificationCenter.current().delegate = self
    super.applicationDidFinishLaunching(notification)
    let window = mainWindow ?? mainFlutterWindow
    window?.title = "HomeBase"

    if menuBarController?.shouldLaunchInMenuBarOnly == true {
      NSApp.setActivationPolicy(.accessory)
      window?.orderOut(nil)
    } else {
      NSApp.setActivationPolicy(.regular)
      if #available(macOS 14.0, *) {
        NSApp.activate()
      } else {
        NSApp.activate(ignoringOtherApps: true)
      }
      NSRunningApplication.current.activate()
      window?.orderFrontRegardless()
      window?.makeKeyAndOrderFront(nil)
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
    if NSApp.activationPolicy() != .regular {
      NSApp.setActivationPolicy(.regular)
    }
    if #available(macOS 14.0, *) {
      NSApp.activate()
    } else {
      NSApp.activate(ignoringOtherApps: true)
    }
    NSRunningApplication.current.activate()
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
    return true
  }

  override func applicationWillTerminate(_ notification: Notification) {
    menuBarController?.cleanup()
    platformServicesPlugin?.cleanup()
    super.applicationWillTerminate(notification)
    flutterEngine?.shutDownEngine()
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
