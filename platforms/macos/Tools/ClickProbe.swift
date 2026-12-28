import AppKit

// Use an ordinary AppKit control so a lost click cannot be mistaken for
// success just because a monitor saw the original mouse-down event.
@main @MainActor final class ClickProbe: NSObject, NSApplicationDelegate {
    private let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 480, height: 180),
                                  styleMask: [.titled, .closable], backing: .buffered, defer: false)
    private let counts = NSTextField(labelWithString: "")
    private var actions = 0
    private var left = 0
    private var right = 0
    private var monitor: Any?

    static func main() {
        guard CommandLine.arguments.dropFirst().elementsEqual(["--isolated"]) else { exit(2) }
        let app = NSApplication.shared
        let probe = ClickProbe()
        app.delegate = probe
        app.setActivationPolicy(.regular)
        withExtendedLifetime(probe) { app.run() }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        window.title = "Mochira input check"
        window.isReleasedWhenClosed = false
        let button = NSButton(title: "Click or drag from here", target: self, action: #selector(clicked))
        button.frame = NSRect(x: 110, y: 75, width: 260, height: 44)
        counts.frame = NSRect(x: 10, y: 24, width: 460, height: 24)
        counts.alignment = .center
        window.contentView?.addSubview(button)
        window.contentView?.addSubview(counts)
        monitor = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) {
            [weak self] event in
            guard let self, event.window === window, let content = window.contentView,
                  content.bounds.contains(event.locationInWindow) else { return event }
            if event.type == .leftMouseDown { left += 1 } else { right += 1 }
            update()
            return event
        }
        update()
        window.center()
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    @objc private func clicked() {
        actions += 1
        update()
    }

    private func update() {
        counts.stringValue = "Left downs \(left)     Right downs \(right)     Button actions \(actions)"
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
}
