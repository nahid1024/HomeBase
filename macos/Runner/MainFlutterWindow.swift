import Cocoa
import FlutterMacOS

class MainFlutterWindow: NSWindow, NSWindowDelegate {
  override func awakeFromNib() {
    let engine = FlutterEngine(name: "homebase", project: nil, allowHeadlessExecution: true)
    let enableMultiViewSelector = NSSelectorFromString("enableMultiView")
    if engine.responds(to: enableMultiViewSelector) {
      _ = engine.perform(enableMultiViewSelector)
    }

    RegisterGeneratedPlugins(registry: engine)

    let platformServicesPlugin = PlatformServicesPlugin(
      messenger: engine.binaryMessenger,
      onOpenFullApp: {
        (NSApp.delegate as? AppDelegate)?.menuBarController?.openFullApp()
      },
      onModalPanelStateChanged: { isOpen in
        (NSApp.delegate as? AppDelegate)?.menuBarController?.isModalPanelOpen = isOpen
      }
    )

    // Run the engine before attaching FlutterViewControllers so the embedder
    // engine handle is valid when FlutterEngineAddView registers each view.
    engine.run(withEntrypoint: nil)

    let flutterViewController = FlutterViewController(engine: engine, nibName: nil, bundle: nil)
    flutterViewController.backgroundColor = NSColor.windowBackgroundColor
    self.contentViewController = flutterViewController
    self.setContentSize(NSSize(width: 980, height: 740))
    self.minSize = NSSize(width: 420, height: 580)
    self.center()
    self.title = "HomeBase"
    self.setAccessibilityIdentifier("homebase-main-window")
    self.isReleasedWhenClosed = false
    self.isRestorable = false
    self.delegate = self

    let controller = MenuBarController(
      engine: engine,
      mainWindow: self,
      mainViewId: flutterViewController.viewIdentifier
    )

    if let appDelegate = NSApp.delegate as? AppDelegate {
      appDelegate.flutterEngine = engine
      appDelegate.mainWindow = self
      appDelegate.menuBarController = controller
      appDelegate.platformServicesPlugin = platformServicesPlugin
    }

    super.awakeFromNib()
  }

  func windowShouldClose(_ sender: NSWindow) -> Bool {
    let controller = (NSApp.delegate as? AppDelegate)?.menuBarController
    if controller?.isMenuBarEnabled == true {
      sender.orderOut(nil)
      if controller?.launchBehavior == "menuBarOnly" {
        NSApp.setActivationPolicy(.accessory)
      }
      return false
    }
    if controller?.hasActiveTimer == true {
      sender.orderOut(nil)
      return false
    }
    NSApp.terminate(nil)
    return true
  }
}
