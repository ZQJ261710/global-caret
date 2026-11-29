import AppKit
import ApplicationServices

final class AppController: NSObject, NSApplicationDelegate {
    private let locator = CaretLocator()
    private let overlay = CaretOverlay()
    private let queue = DispatchQueue(label: "dev.globalcaret.accessibility", qos: .userInteractive)
    private var statusItem: NSStatusItem!
    private var pauseItem: NSMenuItem!
    private var rainbowItem: NSMenuItem!
    private var trailItem: NSMenuItem!
    private var pollTimer: Timer?
    private var tickCount = 0
    private var inFlight = false
    private var generation = 0
    private var lastSample = Date.distantPast
    private var previous: CaretSample?
    private var paused = false

    func applicationDidFinishLaunching(_ notification: Notification) {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        statusItem.button?.title = "▏"
        statusItem.button?.toolTip = "Global Caret"

        let menu = NSMenu()
        let heading = NSMenuItem(title: "Global Caret · macOS", action: nil, keyEquivalent: "")
        heading.isEnabled = false
        menu.addItem(heading)
        menu.addItem(.separator())

        pauseItem = NSMenuItem(title: "暂停效果", action: #selector(togglePause), keyEquivalent: "")
        pauseItem.target = self
        menu.addItem(pauseItem)

        rainbowItem = NSMenuItem(title: "彩虹颜色", action: #selector(toggleRainbow), keyEquivalent: "")
        rainbowItem.target = self
        menu.addItem(rainbowItem)

        trailItem = NSMenuItem(title: "移动拖尾", action: #selector(toggleTrail), keyEquivalent: "")
        trailItem.target = self
        menu.addItem(trailItem)

        menu.addItem(.separator())
        let permissionItem = NSMenuItem(title: "打开辅助功能权限设置…", action: #selector(openAccessibilitySettings), keyEquivalent: "")
        permissionItem.target = self
        menu.addItem(permissionItem)
        menu.addItem(.separator())
        let quitItem = NSMenuItem(title: "退出", action: #selector(quit), keyEquivalent: "")
        quitItem.target = self
        menu.addItem(quitItem)
        statusItem.menu = menu

        let defaults = UserDefaults.standard
        overlay.style = OverlayStyle(
            rainbow: defaults.object(forKey: "rainbow") as? Bool ?? true,
            trail: defaults.object(forKey: "trail") as? Bool ?? true
        )
        updateMenu()

        NSWorkspace.shared.notificationCenter.addObserver(
            self, selector: #selector(frontmostAppChanged),
            name: NSWorkspace.didActivateApplicationNotification, object: nil
        )
        NotificationCenter.default.addObserver(
            self, selector: #selector(displayChanged),
            name: NSApplication.didChangeScreenParametersNotification, object: nil
        )
        pollTimer = Timer.scheduledTimer(withTimeInterval: 0.045, repeats: true) { [weak self] _ in
            self?.poll()
        }
        requestPermissionIfNeeded()
        requestSample()
    }

    func applicationWillTerminate(_ notification: Notification) {
        pollTimer?.invalidate()
        NSWorkspace.shared.notificationCenter.removeObserver(self)
        NotificationCenter.default.removeObserver(self)
        overlay.hide()
    }

    @objc private func frontmostAppChanged(_ notification: Notification) {
        generation += 1
        previous = nil
        overlay.hide()
        requestSample()
    }

    @objc private func displayChanged(_ notification: Notification) {
        generation += 1
        previous = nil
        overlay.hide()
        requestSample()
    }

    private func poll() {
        guard !paused else { return }
        if Date().timeIntervalSince(lastSample) > 0.9 { overlay.hide() }
        tickCount += 1
        if overlay.isVisible || tickCount % 8 == 0 { requestSample() }
    }

    private func requestSample() {
        guard !paused, !inFlight else { return }
        guard AXIsProcessTrusted(),
              let pid = NSWorkspace.shared.frontmostApplication?.processIdentifier,
              pid != ProcessInfo.processInfo.processIdentifier else {
            overlay.hide()
            return
        }
        inFlight = true
        let requestedGeneration = generation
        queue.async { [weak self] in
            guard let self else { return }
            let result = self.locator.locate(expectedPID: pid)
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                self.inFlight = false
                guard !self.paused,
                      requestedGeneration == self.generation,
                      NSWorkspace.shared.frontmostApplication?.processIdentifier == pid else {
                    self.overlay.hide()
                    return
                }
                self.lastSample = Date()
                if let result, let converted = self.convertToAppKit(result.position) {
                    let old = self.previous
                    let same = old.map { CFEqual($0.field, result.field) } ?? false
                    if !same { self.overlay.hide() }
                    var inserted = false
                    if same, let old, let before = old.count, let after = result.count {
                        inserted = after > before && result.offset > old.offset
                    }
                    self.previous = result
                    self.overlay.show(at: converted, insertion: inserted)
                } else {
                    self.previous = nil
                    self.overlay.hide()
                }
            }
        }
    }

    private func convertToAppKit(_ position: CaretPosition) -> CaretPosition? {
        guard let primary = NSScreen.screens.first else { return nil }
        // AX screen coordinates start at the top-left of the primary display.
        let bottom = primary.frame.maxY - position.y - position.height
        let converted = CaretPosition(x: position.x, y: bottom, height: position.height)
        let point = CGPoint(x: converted.x, y: converted.y)
        guard NSScreen.screens.contains(where: { $0.frame.insetBy(dx: -8, dy: -8).contains(point) }) else { return nil }
        return converted
    }

    private func requestPermissionIfNeeded() {
        guard !AXIsProcessTrusted() else { return }
        let key = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
        _ = AXIsProcessTrustedWithOptions([key: true] as CFDictionary)
    }

    private func updateMenu() {
        pauseItem.title = paused ? "恢复效果" : "暂停效果"
        rainbowItem.state = overlay.style.rainbow ? .on : .off
        trailItem.state = overlay.style.trail ? .on : .off
    }

    @objc private func togglePause(_ sender: NSMenuItem) {
        paused.toggle()
        generation += 1
        previous = nil
        if paused { overlay.hide() } else { requestSample() }
        updateMenu()
    }

    @objc private func toggleRainbow(_ sender: NSMenuItem) {
        overlay.style.rainbow.toggle()
        UserDefaults.standard.set(overlay.style.rainbow, forKey: "rainbow")
        updateMenu()
    }

    @objc private func toggleTrail(_ sender: NSMenuItem) {
        overlay.style.trail.toggle()
        UserDefaults.standard.set(overlay.style.trail, forKey: "trail")
        updateMenu()
    }

    @objc private func openAccessibilitySettings(_ sender: NSMenuItem) {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
        }
        requestPermissionIfNeeded()
    }

    @objc private func quit(_ sender: NSMenuItem) { NSApp.terminate(nil) }
}
