import Cocoa
import FlutterMacOS

private final class MenuBarPanel: NSPanel {
  override var canBecomeKey: Bool { true }
  override var canBecomeMain: Bool { false }
}

private final class RoundedPopoverContainerView: NSView {
  override init(frame frameRect: NSRect) {
    super.init(frame: frameRect)
    wantsLayer = true
    updateAppearance()
  }

  required init?(coder: NSCoder) {
    fatalError("init(coder:) has not been implemented")
  }

  override func viewDidChangeEffectiveAppearance() {
    super.viewDidChangeEffectiveAppearance()
    updateAppearance()
  }

  private func updateAppearance() {
    guard let layer = layer else { return }
    layer.cornerRadius = 12
    layer.masksToBounds = true
    layer.borderWidth = 1
    effectiveAppearance.performAsCurrentDrawingAppearance {
      layer.borderColor = NSColor.separatorColor.cgColor
    }
  }
}

private final class MenuBarContainerViewController: NSViewController {
  private let embeddedController: FlutterViewController
  private let containerSize: NSSize

  init(embeddedController: FlutterViewController, size: NSSize) {
    self.embeddedController = embeddedController
    self.containerSize = size
    super.init(nibName: nil, bundle: nil)
  }

  required init?(coder: NSCoder) {
    fatalError("init(coder:) has not been implemented")
  }

  override func loadView() {
    let container = RoundedPopoverContainerView(
      frame: NSRect(origin: .zero, size: containerSize)
    )
    addChild(embeddedController)
    embeddedController.view.frame = container.bounds
    embeddedController.view.autoresizingMask = [.width, .height]
    container.addSubview(embeddedController.view)
    self.view = container
  }
}

final class MenuBarController: NSObject {
  private static let popoverSize = NSSize(width: 390, height: 680)

  private weak var mainWindow: NSWindow?
  private let mainViewId: Int64
  private var statusItem: NSStatusItem?
  private let panel: MenuBarPanel
  private let containerViewController: MenuBarContainerViewController
  let popoverViewController: FlutterViewController
  private let shellChannel: FlutterMethodChannel

  private(set) var isMenuBarEnabled: Bool
  private(set) var launchBehavior: String
  private var currentTimerText: String?

  var hasActiveTimer: Bool {
    !(currentTimerText?.isEmpty ?? true)
  }

  var shouldLaunchInMenuBarOnly: Bool {
    isMenuBarEnabled && launchBehavior == "menuBarOnly"
  }

  static func shouldLaunchInMenuBarOnlyFromDefaults() -> Bool {
    let defaults = UserDefaults.standard
    let enabledObj = defaults.object(forKey: "flutter.hb.settings.menuBarIconEnabled")
    let enabled = (enabledObj as? Bool) ?? true
    let behavior = defaults.string(forKey: "flutter.hb.settings.launchBehavior") ?? "fullApp"
    return enabled && behavior == "menuBarOnly"
  }

  private var localMouseMonitor: Any?
  private var globalMouseMonitor: Any?
  var isModalPanelOpen = false

  init(engine: FlutterEngine, mainWindow: NSWindow, mainViewId: Int64) {
    self.mainWindow = mainWindow
    self.mainViewId = mainViewId

    let defaults = UserDefaults.standard
    let enabledObj = defaults.object(forKey: "flutter.hb.settings.menuBarIconEnabled")
    let initialMenuBarEnabled = (enabledObj as? Bool) ?? true
    let rawLaunchBehavior = defaults.string(forKey: "flutter.hb.settings.launchBehavior") ?? "fullApp"
    self.isMenuBarEnabled = initialMenuBarEnabled
    self.launchBehavior = (initialMenuBarEnabled && rawLaunchBehavior == "menuBarOnly")
      ? "menuBarOnly"
      : "fullApp"

    if initialMenuBarEnabled {
      self.statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    } else {
      self.statusItem = nil
    }
    self.popoverViewController = FlutterViewController(engine: engine, nibName: nil, bundle: nil)
    self.containerViewController = MenuBarContainerViewController(
      embeddedController: popoverViewController,
      size: Self.popoverSize
    )
    self.panel = MenuBarPanel(
      contentRect: NSRect(origin: .zero, size: Self.popoverSize),
      styleMask: [.borderless],
      backing: .buffered,
      defer: false
    )
    self.shellChannel = FlutterMethodChannel(
      name: "com.homebase.homebase/macos_shell",
      binaryMessenger: engine.binaryMessenger
    )

    super.init()

    if initialMenuBarEnabled {
      configureStatusItem()
    }
    configurePanel()
    registerShellChannel()
  }

  private func configureStatusItem() {
    guard let button = statusItem?.button else { return }
    button.image = Self.makeMenuBarHouseImage()
    button.imageScaling = .scaleNone
    button.imagePosition = .imageOnly
    button.title = ""
    button.font = NSFont.monospacedDigitSystemFont(ofSize: NSFont.systemFontSize, weight: .medium)
    button.toolTip = "HomeBase"
    button.setAccessibilityTitle("HomeBase")
    button.setAccessibilityIdentifier("homebase-status-item")
    button.target = self
    button.action = #selector(togglePopover(_:))
    button.sendAction(on: [.leftMouseUp, .rightMouseUp])
  }

  private func configurePanel() {
    popoverViewController.preferredContentSize = Self.popoverSize
    popoverViewController.view.frame = NSRect(origin: .zero, size: Self.popoverSize)
    popoverViewController.backgroundColor = NSColor.windowBackgroundColor
    popoverViewController.mouseTrackingMode = .inKeyWindow
    popoverViewController.view.setAccessibilityIdentifier("homebase-popover-view")

    containerViewController.preferredContentSize = Self.popoverSize

    panel.isFloatingPanel = true
    panel.level = .popUpMenu
    panel.collectionBehavior = [.canJoinAllSpaces, .transient, .ignoresCycle]
    panel.hasShadow = true
    panel.isOpaque = false
    panel.backgroundColor = .clear
    panel.isReleasedWhenClosed = false
    panel.hidesOnDeactivate = false
    panel.setContentSize(Self.popoverSize)
    panel.setAccessibilityIdentifier("homebase-popover-panel")
    panel.contentViewController = containerViewController
  }

  private func registerShellChannel() {
    let popoverViewId = popoverViewController.viewIdentifier

    shellChannel.setMethodCallHandler { [weak self] call, result in
      guard let self = self else {
        result(nil)
        return
      }
      switch call.method {
      case "getShellInfo":
        result([
          "mainViewId": self.mainViewId,
          "popoverViewId": popoverViewId,
        ])

      case "openFullApp":
        DispatchQueue.main.async {
          self.openFullApp()
          result(nil)
        }

      case "closePopover":
        DispatchQueue.main.async {
          self.closePopover()
          result(nil)
        }

      case "quitApp":
        DispatchQueue.main.async {
          result(nil)
          self.closePopover()
          NSApp.terminate(nil)
        }

      case "updateMenuBarTimer":
        let args = call.arguments as? [String: Any]
        let text = args?["text"] as? String
        DispatchQueue.main.async {
          self.updateMenuBarTimer(text)
          result(nil)
        }

      case "setMenuBarEnabled":
        let args = call.arguments as? [String: Any]
        let enabled = args?["enabled"] as? Bool ?? true
        DispatchQueue.main.async {
          self.setMenuBarEnabled(enabled)
          result(nil)
        }

      case "setLaunchBehavior":
        let args = call.arguments as? [String: Any]
        let mode = args?["mode"] as? String ?? "fullApp"
        DispatchQueue.main.async {
          self.setLaunchBehavior(mode)
          result(nil)
        }

      case "getGoogleClientId":
        let raw = Bundle.main.object(forInfoDictionaryKey: "GIDClientID") as? String
        let trimmed = raw?.trimmingCharacters(in: .whitespacesAndNewlines)
        result((trimmed?.isEmpty == false) ? trimmed : nil)

      default:
        result(FlutterMethodNotImplemented)
      }
    }

    DispatchQueue.main.async { [weak self] in
      guard let self = self else { return }
      self.shellChannel.invokeMethod(
        "onShellConfigured",
        arguments: [
          "mainViewId": self.mainViewId,
          "popoverViewId": popoverViewId,
        ]
      )
    }
  }

  @objc private func togglePopover(_ sender: Any?) {
    if panel.isVisible {
      closePopover()
    } else {
      openPopover()
    }
  }

  func openPopover() {
    guard isMenuBarEnabled else { return }
    positionPanelUnderStatusItem()
    activateApp()
    panel.makeKeyAndOrderFront(nil)
    panel.makeFirstResponder(popoverViewController.view)
    DispatchQueue.main.async { [weak self] in
      guard let self = self, self.panel.isVisible else { return }
      self.activateApp()
      self.panel.makeKeyAndOrderFront(nil)
      self.panel.makeFirstResponder(self.popoverViewController.view)
    }
    installMouseMonitors()
  }

  func closePopover() {
    if panel.isVisible {
      panel.orderOut(nil)
    }
    removeMouseMonitors()
  }

  func openFullApp() {
    if NSApp.activationPolicy() != .regular {
      NSApp.setActivationPolicy(.regular)
    }
    activateApp()
    if let window = resolveMainWindow() {
      if window.isMiniaturized {
        window.deminiaturize(nil)
      }
      window.orderFrontRegardless()
      window.makeKeyAndOrderFront(nil)
    }
    closePopover()
    DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) { [weak self] in
      guard let self = self else { return }
      if NSApp.activationPolicy() != .regular {
        NSApp.setActivationPolicy(.regular)
      }
      self.activateApp()
      if let window = self.resolveMainWindow() {
        if window.isMiniaturized {
          window.deminiaturize(nil)
        }
        window.orderFrontRegardless()
        window.makeKeyAndOrderFront(nil)
      }
    }
  }

  private func positionPanelUnderStatusItem() {
    guard let button = statusItem?.button,
          let statusWindow = button.window
    else {
      return
    }
    let buttonInWindow = button.convert(button.bounds, to: nil)
    let buttonScreenRect = statusWindow.convertToScreen(buttonInWindow)
    let panelSize = Self.popoverSize

    var x = buttonScreenRect.midX - (panelSize.width / 2.0)
    var y = buttonScreenRect.minY - panelSize.height - 6.0

    if let screen = statusWindow.screen ?? NSScreen.main ?? NSScreen.screens.first {
      let visible = screen.visibleFrame
      let margin: CGFloat = 8.0
      let minX = visible.minX + margin
      let maxX = max(minX, visible.maxX - panelSize.width - margin)
      let minY = visible.minY + margin
      let maxY = max(minY, visible.maxY - panelSize.height - margin)
      x = max(minX, min(x, maxX))
      y = max(minY, min(y, maxY))
    }

    panel.setFrame(
      NSRect(x: x.rounded(), y: y.rounded(), width: panelSize.width, height: panelSize.height),
      display: true
    )
  }

  private func activateApp() {
    NSApp.activate(ignoringOtherApps: true)
    NSRunningApplication.current.activate(
      options: [.activateAllWindows, .activateIgnoringOtherApps]
    )
  }

  private func resolveMainWindow() -> NSWindow? {
    if let mainWindow = mainWindow {
      return mainWindow
    }
    if let appDelegate = NSApp.delegate as? AppDelegate {
      if let window = appDelegate.mainWindow ?? appDelegate.mainFlutterWindow {
        self.mainWindow = window
        return window
      }
    }
    if let found = NSApp.windows.first(where: { $0 is MainFlutterWindow }) {
      self.mainWindow = found
      return found
    }
    return nil
  }

  func setMenuBarEnabled(_ enabled: Bool) {
    isMenuBarEnabled = enabled
    UserDefaults.standard.set(enabled, forKey: "flutter.hb.settings.menuBarIconEnabled")
    if enabled {
      if statusItem == nil {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        configureStatusItem()
      }
      updateMenuBarTimer(currentTimerText)
    } else {
      closePopover()
      if let item = statusItem {
        NSStatusBar.system.removeStatusItem(item)
        statusItem = nil
      }
      launchBehavior = "fullApp"
      UserDefaults.standard.set("fullApp", forKey: "flutter.hb.settings.launchBehavior")
      if NSApp.activationPolicy() != .regular {
        NSApp.setActivationPolicy(.regular)
      }
      if !(resolveMainWindow()?.isVisible ?? false) {
        openFullApp()
      }
    }
  }

  func setLaunchBehavior(_ mode: String) {
    let normalized = (isMenuBarEnabled && mode == "menuBarOnly") ? "menuBarOnly" : "fullApp"
    launchBehavior = normalized
    UserDefaults.standard.set(normalized, forKey: "flutter.hb.settings.launchBehavior")
  }

  func updateMenuBarTimer(_ timerText: String?) {
    let trimmed = timerText?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
    currentTimerText = trimmed.isEmpty ? nil : trimmed

    guard let item = statusItem, let button = item.button else { return }
    if trimmed.isEmpty {
      button.title = ""
      button.imagePosition = .imageOnly
      button.toolTip = "HomeBase"
    } else {
      button.title = " \(trimmed)"
      button.imagePosition = .imageLeading
      button.toolTip = "HomeBase — \(trimmed)"
    }
    item.length = NSStatusItem.variableLength
  }

  func cleanup() {
    closePopover()
    if let item = statusItem {
      NSStatusBar.system.removeStatusItem(item)
      statusItem = nil
    }
  }

  // MARK: - Outside Click Monitors

  private func installMouseMonitors() {
    if localMouseMonitor == nil {
      localMouseMonitor = NSEvent.addLocalMonitorForEvents(
        matching: [.leftMouseDown, .rightMouseDown]
      ) { [weak self] event in
        guard let self = self else { return event }
        guard !self.isModalPanelOpen, self.panel.isVisible else { return event }

        let statusWindow = self.statusItem?.button?.window
        if event.window !== self.panel && event.window !== statusWindow {
          self.closePopover()
        }
        return event
      }
    }

    if globalMouseMonitor == nil {
      globalMouseMonitor = NSEvent.addGlobalMonitorForEvents(
        matching: [.leftMouseDown, .rightMouseDown]
      ) { [weak self] _ in
        guard let self = self else { return }
        guard !self.isModalPanelOpen, self.panel.isVisible else { return }
        let mouseLocation = NSEvent.mouseLocation
        if self.panel.frame.contains(mouseLocation) {
          return
        }
        if let statusFrame = self.statusItem?.button?.window?.frame,
           statusFrame.contains(mouseLocation)
        {
          return
        }
        self.closePopover()
      }
    }
  }

  private func removeMouseMonitors() {
    if let local = localMouseMonitor {
      NSEvent.removeMonitor(local)
      localMouseMonitor = nil
    }
    if let global = globalMouseMonitor {
      NSEvent.removeMonitor(global)
      globalMouseMonitor = nil
    }
  }

  // MARK: - Template House Icon

  private static func makeMenuBarHouseImage() -> NSImage {
    let size = NSSize(width: 18, height: 18)
    let image = NSImage(size: size, flipped: false) { rect in
      // Vector source from android/app/src/main/res/drawable/ic_stat_homebase.xml:
      // viewport 68x68 with translate(-20, -20).
      let scale = rect.width / 68.0
      let tx: CGFloat = -20.0
      let ty: CGFloat = -20.0

      func pt(_ x: CGFloat, _ y: CGFloat) -> NSPoint {
        let vx = x + tx
        let vy = 68.0 - (y + ty)
        return NSPoint(x: rect.minX + vx * scale, y: rect.minY + vy * scale)
      }

      func addQuad(_ path: NSBezierPath, from p0: NSPoint, control c: NSPoint, to p2: NSPoint) {
        let c1 = NSPoint(
          x: p0.x + (2.0 / 3.0) * (c.x - p0.x),
          y: p0.y + (2.0 / 3.0) * (c.y - p0.y)
        )
        let c2 = NSPoint(
          x: p2.x + (2.0 / 3.0) * (c.x - p2.x),
          y: p2.y + (2.0 / 3.0) * (c.y - p2.y)
        )
        path.curve(to: p2, controlPoint1: c1, controlPoint2: c2)
      }

      let path = NSBezierPath()
      path.windingRule = .evenOdd

      // Outer house + chimney silhouette
      path.move(to: pt(52.6, 29.9))
      addQuad(path, from: pt(52.6, 29.9), control: pt(54.0, 28.7), to: pt(55.4, 29.9))
      path.line(to: pt(65.5, 38.4))
      path.line(to: pt(65.5, 32.5))
      addQuad(path, from: pt(65.5, 32.5), control: pt(65.5, 31.0), to: pt(67.0, 31.0))
      path.line(to: pt(72.3, 31.0))
      addQuad(path, from: pt(72.3, 31.0), control: pt(73.8, 31.0), to: pt(73.8, 32.5))
      path.line(to: pt(73.8, 45.2))
      path.line(to: pt(81.1, 51.2))
      addQuad(path, from: pt(81.1, 51.2), control: pt(82.5, 52.4), to: pt(81.9, 53.3))
      addQuad(path, from: pt(81.9, 53.3), control: pt(81.4, 54.0), to: pt(80.1, 54.0))
      path.line(to: pt(73.8, 54.0))
      path.line(to: pt(73.8, 76.8))
      addQuad(path, from: pt(73.8, 76.8), control: pt(73.8, 78.8), to: pt(71.8, 78.8))
      path.line(to: pt(36.2, 78.8))
      addQuad(path, from: pt(36.2, 78.8), control: pt(34.2, 78.8), to: pt(34.2, 76.8))
      path.line(to: pt(34.2, 54.0))
      path.line(to: pt(27.9, 54.0))
      addQuad(path, from: pt(27.9, 54.0), control: pt(26.6, 54.0), to: pt(26.1, 53.3))
      addQuad(path, from: pt(26.1, 53.3), control: pt(25.5, 52.4), to: pt(26.9, 51.2))
      path.close()

      // Window cutout (even-odd)
      path.move(to: pt(51.6, 55.0))
      path.line(to: pt(56.4, 55.0))
      addQuad(path, from: pt(56.4, 55.0), control: pt(58.0, 55.0), to: pt(58.0, 56.6))
      path.line(to: pt(58.0, 61.4))
      addQuad(path, from: pt(58.0, 61.4), control: pt(58.0, 63.0), to: pt(56.4, 63.0))
      path.line(to: pt(51.6, 63.0))
      addQuad(path, from: pt(51.6, 63.0), control: pt(50.0, 63.0), to: pt(50.0, 61.4))
      path.line(to: pt(50.0, 56.6))
      addQuad(path, from: pt(50.0, 56.6), control: pt(50.0, 55.0), to: pt(51.6, 55.0))
      path.close()

      NSColor.black.setFill()
      path.fill()
      return true
    }
    image.isTemplate = true
    return image
  }
}
