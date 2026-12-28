import AppKit
import Feedback

final class CursorMask {
    private var shape = Shape()
    private var previous: [UInt8]?
    private var pixels = [UInt32](repeating: 0, count: Int(SIDE * SIDE))
    private(set) var offset = NSPoint.zero
    private(set) var size = NSSize.zero

    func update(_ cursor: NSCursor) -> Bool {
        let image = cursor.image
        guard image.size.width > 0, image.size.height > 0,
              let source = image.cgImage(forProposedRect: nil, context: nil, hints: nil),
              source.width <= MAX_CURSOR, source.height <= MAX_CURSOR else { return false }
        let width = source.width, height = source.height
        // AppKit positions the panel in points. The shared C mask uses pixels,
        // so both padding and the hotspot must follow the current display scale.
        let sx = CGFloat(width) / image.size.width
        let sy = CGFloat(height) / image.size.height
        let padX = CGFloat(PAD) / sx
        let padY = CGFloat(PAD) / sy
        // Screen coordinates start at bottom left, hotspots at top left.
        let origin = NSPoint(x: -cursor.hotSpot.x - padX,
                             y: cursor.hotSpot.y - image.size.height - padY)
        var alpha = [UInt8](repeating: 0, count: width * height)
        guard readAlpha(source, &alpha) else { return false }
        let bounds = NSSize(width: image.size.width + 2 * padX, height: image.size.height + 2 * padY)
        if previous == alpha && origin == offset && size == bounds && shape.width == width { return true }
        shape.width = Int32(width)
        shape.height = Int32(height)
        shape.hot_x = Int32((cursor.hotSpot.x * sx).rounded())
        shape.hot_y = Int32((cursor.hotSpot.y * sy).rounded())
        setAlpha(&shape, alpha)
        previous = alpha
        offset = origin
        size = bounds
        return true
    }

    func frame(_ pulse: inout Pulse, rgb: Int = 0xff66aa) -> NSImage? {
        render(&shape, &pulse, &pixels)
        let height = Int(shape.height) + 2 * PAD
        if rgb != 0xff66aa {
            tint(&pixels, shape.width + 2 * Int32(PAD), Int32(height), UInt32(rgb & 0xffffff))
        }
        // The C renderer advances by SIDE pixels even for narrow cursors.
        // Using the visible width as the row stride would skew the image.
        let stride = Int(SIDE) * 4
        let data = pixels.withUnsafeBytes { Data($0.prefix(stride * height)) }
        let format = CGBitmapInfo.byteOrder32Little.rawValue | CGImageAlphaInfo.premultipliedFirst.rawValue
        guard let provider = CGDataProvider(data: data as CFData),
              let image = CGImage(width: Int(shape.width) + 2 * PAD, height: height,
                                  bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: stride,
                                  space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: .init(rawValue: format),
                                  provider: provider, decode: nil, shouldInterpolate: false,
                                  intent: .defaultIntent) else { return nil }
        return NSImage(cgImage: image, size: size)
    }
}
