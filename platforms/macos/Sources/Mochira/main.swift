import AppKit
import SwiftUI
import ServiceManagement
import Feedback

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var controller: Controller?
    private var themeReady = false

    private func request(_ op: String, _ args: Controller.Object) throws -> Controller.Object {
        guard !quitting else { throw ThemeError.busy }
        let catalog = DesktopService.catalog
        switch op {
        case "status": break
        case "install":
            guard !FileManager.default.fileExists(atPath: catalog.path),
                  let source = Bundle.main.url(forResource: "Cursors", withExtension: "plist")
            else { throw ThemeError.invalid }
            _ = try CursorCatalog.load()
            try FileManager.default.copyItem(at: source, to: catalog)
        case "community":
            guard FileManager.default.fileExists(atPath: DesktopService.community.path) else { throw ThemeError.invalid }
            UserDefaults.standard.set(true, forKey: "communityCatalog")
            prefs.theme = true
        case "apply":
            guard let size = args["size"] as? Int, Preferences.sizes.contains(size),
                  FileManager.default.fileExists(atPath: catalog.path) else { throw ThemeError.invalid }
            UserDefaults.standard.set(false, forKey: "communityCatalog")
            updating = true
            prefs.size = size
            updating = false
            prefs.theme = true
        case "restore": prefs.theme = false
        case "uninstall":
            guard !prefs.theme, !themeReady, theme == nil,
                  let source = Bundle.main.url(forResource: "Cursors", withExtension: "plist"),
                  FileManager.default.contentsEqual(atPath: source.path, andPath: catalog.path)
            else { throw ThemeError.busy }
            try FileManager.default.removeItem(at: catalog)
        case "enable", "disable": prefs.feedback = op == "enable"
        case "autoOn", "autoOff": setLogin(op == "autoOn")
        case "options":
            guard args.count == 1 else { throw ThemeError.invalid }
            if let raw = args["mode"] as? String, let mode = AnimationMode(rawValue: raw) {
                prefs.animationMode = mode
            } else if let speed = args["speed"] as? Double, (0.5...2).contains(speed) {
                prefs.speed = speed
            } else if let intensity = args["intensity"] as? Double, (0...1).contains(intensity) {
                prefs.intensity = intensity
            } else if let rgb = args["rgb"] as? Int, (0...0xffffff).contains(rgb) {
                prefs.rgb = rgb
            } else { throw ThemeError.invalid }
        case "stop":
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { NSApp.terminate(nil) }
        default: throw ThemeError.invalid
        }
        return prefs.desktopStatus(running: true, active: themeReady)
    }

    private let status = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    private let prefs = Preferences()
    private let overlay = Overlay()
    private var theme: ThemeSession?
    private var monitors: [Any] = []
    private var quitting = false
    private var sleeping = false
    private var inactive = false
    private var suspended: Bool { sleeping || inactive }
    private var timer: Timer?
    private var pulse = Pulse()
    private var motion = Motion()
    private var scriptedGesture = false
    private var settings: NSWindow?
    private var updating = false

    func applicationDidFinishLaunching(_ notification: Notification) {
        if DesktopService.active {
            do {
                controller = try Controller { [weak self] op, args in
                    guard let self else { throw ThemeError.unavailable }
                    return try self.request(op, args)
                }
            } catch {
                NSApp.terminate(nil)
                return
            }
        }
        let icon = NSImage(named: "tray") ?? NSImage(systemSymbolName: "cursorarrow", accessibilityDescription: "Mochira")
        icon?.size = NSSize(width: 18, height: 18)
        status.button?.image = icon
        status.button?.toolTip = "Mochira"
        prefs.change = { [weak self] key in self?.changed(key) }
        let center = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.willSleepNotification, NSWorkspace.didWakeNotification,
                     NSWorkspace.sessionDidResignActiveNotification, NSWorkspace.sessionDidBecomeActiveNotification] {
            center.addObserver(self, selector: #selector(workspaceChanged(_:)), name: name, object: nil)
        }
        changed("feedback")
    }

    @objc private func workspaceChanged(_ notification: Notification) {
        let wasSuspended = suspended
        switch notification.name {
        case NSWorkspace.willSleepNotification: sleeping = true
        case NSWorkspace.didWakeNotification: sleeping = false
        case NSWorkspace.sessionDidResignActiveNotification: inactive = true
        case NSWorkspace.sessionDidBecomeActiveNotification: inactive = false
        default: return
        }
        guard wasSuspended != suspended else { return }
        if suspended {
            stopAnimation()
            theme?.stop()
        } else {
            DispatchQueue.main.asyncAfter(deadline: .now() + 1) { [weak self] in
                guard let self, self.theme == nil else { return }
                self.refreshTheme()
            }
        }
    }

    private func changed(_ key: String) {
        guard !updating else { return }
        updating = true
        defer { updating = false }
        switch key {
        case "theme", "size", "animationMode":
            stopAnimation()
            refreshTheme()
        case "feedback":
            for monitor in monitors { NSEvent.removeMonitor(monitor) }
            monitors.removeAll()
            stopAnimation()
            if prefs.feedback { start() }
            // End any press at 100% but keep the same theme and helper alive.
            if theme == nil || !prefs.theme || prefs.animationMode != .compensated {
                refreshTheme()
            }
        case "speed": stopAnimation()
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
        guard !quitting, !suspended else { return }
        let mode = prefs.animationMode.sessionMode(theme: prefs.theme, feedback: prefs.feedback)
        prefs.animationStatus = .highlight
        let pending = try? SessionLock.supportDirectory().appendingPathComponent(NativeScale.journal)
        let recover = AnimationSupport.compensationABI != nil && pending.map { FileManager.default.fileExists(atPath: $0.path) } == true
        guard prefs.theme || recover else { return }
        do {
            theme = try ThemeSession(points: prefs.theme ? prefs.size : 0, mode: mode,
                                     status: { [weak self] state in
                guard let self else { return }
                prefs.animationStatus = state
                themeReady = prefs.theme
                // Ask AppKit to re-evaluate our settings controls after the
                // theme switches, leaving other applications in control.
                if state == .matching, let window = settings, window.isKeyWindow,
                   let view = window.contentView {
                    window.invalidateCursorRects(for: view)
                }
            }) { [weak self] error in
                guard let self else { return }
                self.theme = nil
                self.themeReady = false
                if self.quitting {
                    if let error { self.showError("themeError", error) }
                    NSApp.reply(toApplicationShouldTerminate: true)
                } else if let error {
                    self.updating = true
                    self.prefs.theme = false
                    self.updating = false
                    self.prefs.animationStatus = .failed
                    self.rebuildMenu()
                    self.showError("themeError", error)
                } else {
                    self.refreshTheme()
                }
            }
        } catch {
            prefs.animationStatus = .failed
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
        menu.addItem(withTitle: "Mochira " + version,
                     action: nil, keyEquivalent: "")
        if DesktopService.active {
            _ = add("settings", #selector(openDesktop), ",")
            add("feedback", #selector(toggleFeedback)).state = prefs.feedback ? .on : .off
            _ = add("quit", #selector(quit), "q")
            status.menu = menu
            return
        }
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

    @objc private func openDesktop() {
        // The service is embedded at Contents/Helpers/MochiraService.app.
        let desktop = Bundle.main.bundleURL.deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
        NSWorkspace.shared.openApplication(at: desktop, configuration: .init(), completionHandler: nil)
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
            guard let self, !self.quitting, !self.suspended else { return }
            let bit: Int32 = event.type == .leftMouseDown ? 1 : 2
            if timer == nil {
                let url = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
                    .appendingPathComponent("mochira/profile.bin")
                scriptedGesture = false
                if let file = try? FileHandle(forReadingFrom: url) {
                    defer { try? file.close() }
                    if let data = try? file.read(upToCount: 3953), data.count == 3952 {
                        scriptedGesture = data.withUnsafeBytes {
                            loadMotion(&self.motion, $0.baseAddress!, data.count) != 0
                        }
                    }
                }
            }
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
        // The second button must not restart the press or flash the cursor.
        let position = NSEvent.mouseLocation
        let active = scriptedGesture
            ? scripted(&motion, &pulse, buttons, now, position.x, position.y)
            : advance(&pulse, buttons == 0 ? 0 : 1, now)
        guard active != 0 else { stopAnimation(); return }
        switch prefs.animationStatus {
        case .compensated, .image, .unmatched, .matching: theme?.scale(min(105, max(90, Int((pulse.scale * 100).rounded()))))
        case .highlight, .failed: break
        }
        var effect = pulse
        // The mask already follows the current cursor image. Keep the
        // highlight aligned instead of scaling its outline a second time.
        effect.scale = 1
        effect.light *= prefs.intensity
        let factor = prefs.animationStatus == .compensated ? (pulse.scale * 100).rounded() / 90 : 1
        overlay.display(&effect, rgb: scriptedGesture ? Int(motion.rgb) : prefs.rgb, factor: factor)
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
if CommandLine.arguments.dropFirst().first == "--theme-session" {
    guard CommandLine.arguments.count == 4, let points = Int(CommandLine.arguments[2]),
          points == 0 || Preferences.sizes.contains(points),
          let mode = AnimationMode(rawValue: CommandLine.arguments[3]) else { exit(2) }
    do {
        try ThemeSession.run(points: points, mode: mode)
        exit(0)
    } catch {
        try? FileHandle.standardOutput.write(contentsOf: Data(String(describing: error).utf8))
        exit(1)
    }
}
if DesktopService.active && CommandLine.arguments.dropFirst().first == "--inspect" {
    let result = Preferences().desktopStatus(running: false, active: false)
    FileHandle.standardOutput.write(try JSONSerialization.data(withJSONObject: result))
    exit(0)
}
DesktopService.migrate()
let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.run()
