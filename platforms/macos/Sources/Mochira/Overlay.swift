import AppKit
import Feedback

final class Overlay: NSPanel {
    private let picture = NSImageView()
    private let mask = CursorMask()

    init() {
        super.init(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel],
                   backing: .buffered, defer: false)
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        // The visual panel can overlap a control during a drag. Leave hit
        // testing and focus entirely with the underlying application.
        ignoresMouseEvents = true
        hidesOnDeactivate = false
        level = .screenSaver
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle, .stationary]
        animationBehavior = .none
        picture.imageScaling = .scaleAxesIndependently
        contentView = picture
    }

    func display(_ pulse: inout Pulse, rgb: Int, factor: CGFloat) {
        guard let cursor = NSCursor.currentSystem, mask.update(cursor),
              let image = mask.frame(&pulse, rgb: rgb) else {
            orderOut(nil)
            return
        }
        let point = NSEvent.mouseLocation
        let origin = NSPoint(x: point.x + mask.offset.x * factor, y: point.y + mask.offset.y * factor)
        picture.image = image
        let size = NSSize(width: mask.size.width * factor, height: mask.size.height * factor)
        setFrame(NSRect(origin: origin, size: size), display: true)
        if !isVisible { orderFrontRegardless() }
    }
}
