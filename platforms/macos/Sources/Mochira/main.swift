import AppKit
import SwiftUI
import ServiceManagement
import Feedback

final class AppDelegate: NSObject, NSApplicationDelegate {
    private let status = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    private let prefs = Preferences()
    private let overlay = Overlay()
    private var theme: ThemeSession?
    private var monitors: [Any] = []
    private var quitting = false
    private var timer: Timer?
    private var pulse = Pulse()
    private var settings: NSWindow?
    private var updating = false

    func applicationDidFinishLaunching(_ notification: Notification) {
        let icon = NSImage(named: "tray") ?? NSImage(systemSymbolName: "cursorarrow", accessibilityDescription: "Mochira")
        icon?.size = NSSize(width: 18, height: 18)
        status.button?.image = icon
        status.button?.toolTip = "Mochira"
        prefs.change = { [weak self] key in self?.changed(key) }
        NSWorkspace.shared.notificationCenter.addObserver(self, selector: #selector(wake),
            name: NSWorkspace.didWakeNotification, object: nil)
        changed("theme")
        changed("feedback")
    }

    @objc private func wake() {
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) { [weak self] in
            self?.changed("theme")
        }
    }

    private func changed(_ key: String) {
        guard !updating else { return }
        updating = true
        defer { updating = false }
        switch key {
        case "theme", "size":
            stopAnimation()
            refreshTheme()
        case "feedback":
            for monitor in monitors { NSEvent.removeMonitor(monitor) }
            monitors.removeAll()
            stopAnimation()
            if prefs.feedback { start() }
        case "shrink", "speed": stopAnimation()
        case "language": settings?.title = prefs.text("settings")
        default: return
        }
        rebuildMenu()
    }

    // Multiple size or wake notifications during shutdown collapse into
    // one restart using the latest preferences, after the helper exits.
    private func refreshTheme() {
        if let theme {
            theme.stop()
            return
        }
        guard prefs.theme, !quitting else { return }
        do {
            theme = try ThemeSession(points: prefs.size) { [weak self] error in
                guard let self else { return }
                self.theme = nil
                if self.quitting {
                    if let error { self.showError("themeError", error) }
                    NSApp.reply(toApplicationShouldTerminate: true)
                } else if let error {
                    self.prefs.theme = false
                    self.showError("themeError", error)
                } else {
                    self.refreshTheme()
                }
            }
        } catch {
            prefs.theme = false
            showError("themeError", error)
        }
    }

    private func rebuildMenu() {
        let menu = NSMenu()
        func add(_ title: String, _ action: Selector, _ key: String = "") -> NSMenuItem {
            let item = menu.addItem(withTitle: prefs.text(title), action: action, keyEquivalent: key)
            item.target = self
            return item
        }
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""
        menu.addItem(withTitle: "Mochira " + version + " · " + prefs.text("macExperimental"),
                     action: nil, keyEquivalent: "")
        add("cursors", #selector(toggleTheme)).state = prefs.theme ? .on : .off
        add("feedback", #selector(toggleFeedback)).state = prefs.feedback ? .on : .off
        _ = add("settings", #selector(openSettings), ",")
        menu.addItem(.separator())
        _ = add("about", #selector(about))
        _ = add("project", #selector(project))
        _ = add("license", #selector(licenses))
        _ = add("credits", #selector(credits))
        menu.addItem(.separator())
        _ = add("quit", #selector(quit), "q")
        status.menu = menu
    }

    @objc private func toggleTheme() { prefs.theme.toggle() }
    @objc private func toggleFeedback() { prefs.feedback.toggle() }
    @objc private func project() {
        NSWorkspace.shared.open(URL(string: "https://github.com/dm192/Mochira")!)
    }
    @objc private func credits() { openDocument("NOTICE") }
    @objc private func licenses() {
        let language = prefs.bundle.preferredLocalizations.first ?? "en"
        let tag = ["zh-Hans": "zh-CN", "zh-Hant": "zh-TW"][language] ?? language
        openDocument("licenses/Malsora-1.0/" + tag + ".md")
    }

    private func openDocument(_ path: String) {
        guard let url = Bundle.main.resourceURL?.appendingPathComponent(path) else { return }
        NSWorkspace.shared.open([url], withApplicationAt: URL(fileURLWithPath: "/System/Applications/TextEdit.app"),
                                configuration: NSWorkspace.OpenConfiguration(), completionHandler: nil)
    }

    @objc private func openSettings() {
        if settings == nil {
            let view = PreferencesView(prefs: prefs, setLogin: { [weak self] in self?.setLogin($0) },
                                       catalog: try? CursorCatalog.load())
            let window = NSWindow(contentViewController: NSHostingController(rootView: view))
            window.styleMask = [.titled, .closable, .miniaturizable]
            window.isReleasedWhenClosed = false
            window.title = prefs.text("settings")
            window.center()
            settings = window
        }
        prefs.refreshLogin()
        NSApp.activate(ignoringOtherApps: true)
        settings?.makeKeyAndOrderFront(nil)
    }

    private func setLogin(_ enabled: Bool) {
        let service = SMAppService.mainApp
        do {
            if enabled {
                if service.status != .requiresApproval { try service.register() }
                if service.status == .requiresApproval { SMAppService.openSystemSettingsLoginItems() }
            } else {
                try service.unregister()
            }
        } catch { showError("error", error) }
        prefs.refreshLogin()
    }

    func applicationDidBecomeActive(_ notification: Notification) { prefs.refreshLogin() }

    private func showError(_ key: String, _ error: Error) {
        let alert = NSAlert()
        alert.messageText = "Mochira"
        alert.informativeText = prefs.text(key) + " " + String(describing: error).prefix(120)
        alert.runModal()
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        stopAnimation()
        quitting = true
        guard let theme else { return .terminateNow }
        theme.stop()
        return .terminateLater
    }

    private func start() {
        let mask: NSEvent.EventTypeMask = [.leftMouseDown, .rightMouseDown]
        let observe: (NSEvent) -> Void = { [weak self] event in
            guard let self, !self.quitting else { return }
            let bit: Int32 = event.type == .leftMouseDown ? 1 : 2
            tick(pulse.buttons | bit)
            guard timer == nil else { return }
            // React immediately to a down event, then sample both buttons while
            // dragging. Common modes keep the timer active during menu tracking.
            let clock = Timer(timeInterval: 1 / 60, repeats: true) { [weak self] _ in
                self?.tick(Int32(NSEvent.pressedMouseButtons & 3))
            }
            RunLoop.main.add(clock, forMode: .common)
            timer = clock
        }
        // AppKit's global monitor excludes events destined for Mochira.
        // The local monitor must always return the original event unchanged.
        if let global = NSEvent.addGlobalMonitorForEvents(matching: mask, handler: observe) {
            monitors.append(global)
        }
        if let local = NSEvent.addLocalMonitorForEvents(matching: mask, handler: { event in
            observe(event)
            return event
        }) {
            monitors.append(local)
        }
    }

    private func tick(_ buttons: Int32) {
        let now = ProcessInfo.processInfo.systemUptime * 1000 * prefs.speed
        guard advance(&pulse, buttons, now) != 0 else { stopAnimation(); return }
        if prefs.shrink { theme?.scale(Int((pulse.scale * 100).rounded())) }
        var effect = pulse
        effect.light *= prefs.intensity
        overlay.display(&effect, rgb: prefs.rgb)
    }

    private func stopAnimation() {
        timer?.invalidate()
        timer = nil
        theme?.scale(100)
        pulse = Pulse()
        overlay.orderOut(nil)
    }

    @objc private func about() {
        NSApp.activate(ignoringOtherApps: true)
        NSApp.orderFrontStandardAboutPanel(options: [.credits: NSAttributedString(string: prefs.text("notice"))])
    }
    @objc private func quit() { NSApp.terminate(nil) }
}

signal(SIGPIPE, SIG_IGN)
if CommandLine.arguments.count == 3, CommandLine.arguments[1] == "--theme-session",
   let points = Int(CommandLine.arguments[2]), Preferences.sizes.contains(points) {
    do {
        try ThemeSession.run(points: points)
        exit(0)
    } catch {
        try? FileHandle.standardOutput.write(contentsOf: Data(String(describing: error).utf8))
        exit(1)
    }
}
let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.run()
