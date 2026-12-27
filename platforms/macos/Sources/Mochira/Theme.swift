import AppKit

struct CursorCatalog: Decodable {
    struct Asset: Decodable {
        let x, y: Double
        let frames: Int
        let duration: Double
        let images: [Data]

        func cursor(points: Int = 24) throws -> CursorImage {
            let reps = try images.map { data -> CGImage in
                guard let source = CGImageSourceCreateWithData(data as CFData, nil),
                      let image = CGImageSourceCreateImageAtIndex(source, 0, nil),
                      image.width > 0, image.height == image.width * frames else {
                    throw ThemeError.invalid
                }
                return image
            }
            guard !reps.isEmpty, frames > 0 else { throw ThemeError.invalid }
            let side = CGFloat(points)
            let spot = CGPoint(x: (x * side / 24).rounded(), y: (y * side / 24).rounded())
            let images = try reps.map { source in
                let width = source.width * points / 24
                if width == source.width { return source }
                let best = reps.first { $0.width >= width } ?? source
                return try CursorImage.draw(best, width: width, height: width * frames)
            }
            return CursorImage(size: CGSize(width: side, height: side), hot: spot,
                               frames: frames, duration: duration, images: images)
        }
    }
    static func load() throws -> CursorCatalog {
        guard let url = Bundle.main.url(forResource: "Cursors", withExtension: "plist") else {
            throw ThemeError.invalid
        }
        return try PropertyListDecoder().decode(Self.self, from: Data(contentsOf: url))
    }

    let roles: [String: String]
    let assets: [String: Asset]
}

enum ThemeError: Error {
    case invalid, unavailable, registration(String)
}

struct CursorImage {
    var size: CGSize
    var hot: CGPoint
    var frames: Int
    var duration: Double
    var images: [CGImage]

    static func draw(_ source: CGImage, width: Int, height: Int,
                     transform: CGAffineTransform = .identity) throws -> CGImage {
        guard let context = CGContext(data: nil, width: width, height: height,
                                      bitsPerComponent: 8, bytesPerRow: 0,
                                      space: CGColorSpaceCreateDeviceRGB(),
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else {
            throw ThemeError.invalid
        }
        context.interpolationQuality = .high
        context.concatenate(transform)
        context.draw(source, in: CGRect(x: 0, y: 0, width: width, height: height))
        guard let image = context.makeImage() else { throw ThemeError.invalid }
        return image
    }

    // Scale the artwork inside a fixed canvas, keeping the point of contact fixed.
    func pressed(_ percent: Int) throws -> CursorImage {
        guard percent != 100, frames == 1 else { return self }
        let scale = CGFloat(percent) / 100
        var result = self
        result.images = try images.map { image in
            let ratio = CGFloat(image.width) / size.width
            let x = hot.x * ratio, y = (size.height - hot.y) * ratio
            let transform = CGAffineTransform(translationX: x, y: y)
                .scaledBy(x: scale, y: scale).translatedBy(x: -x, y: -y)
            return try Self.draw(image, width: image.width, height: image.height, transform: transform)
        }
        return result
    }

    // Compare normalized pixels, since WindowServer can change the bitmap format.
    func matches(_ other: CursorImage) -> Bool {
        guard size == other.size, hot == other.hot, frames == other.frames,
              let a = images.first, let b = other.images.first,
              a.width == b.width, a.height == b.height else { return false }
        return Self.pixels(a) == Self.pixels(b)
    }

    static func pixels(_ image: CGImage) -> [UInt8] {
        var bytes = [UInt8](repeating: 0, count: image.width * image.height * 4)
        bytes.withUnsafeMutableBytes { buffer in
            let context = CGContext(data: buffer.baseAddress, width: image.width, height: image.height,
                                    bitsPerComponent: 8, bytesPerRow: image.width * 4,
                                    space: CGColorSpaceCreateDeviceRGB(),
                                    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
            context?.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        }
        return bytes
    }
}

// The public NSCursor API only sets a cursor within our own app. Resolve the
// session APIs at runtime so unsupported systems can still use click feedback.
struct CursorRegistry {
    private typealias Connection = @convention(c) () -> Int32
    private typealias Read = @convention(c) (Int32, UnsafePointer<CChar>, UnsafeMutablePointer<CGSize>,
        UnsafeMutablePointer<CGPoint>, UnsafeMutablePointer<Int>, UnsafeMutablePointer<Double>,
        UnsafeMutablePointer<Unmanaged<CFArray>?>) -> Int32
    private typealias Write = @convention(c) (Int32, UnsafePointer<CChar>, Bool, Bool, CGSize,
        CGPoint, Int, Double, CFArray, UnsafeMutablePointer<Int32>) -> Int32
    private let connection: Int32
    private let read: Read
    private let write: Write

    init() throws {
        let symbols = UnsafeMutableRawPointer(bitPattern: -2)
        guard let main = dlsym(symbols, "CGSMainConnectionID"),
              let copy = dlsym(symbols, "CGSCopyRegisteredCursorImages"),
              let register = dlsym(symbols, "CGSRegisterCursorWithImages") else {
            throw ThemeError.unavailable
        }
        connection = unsafeBitCast(main, to: Connection.self)()
        read = unsafeBitCast(copy, to: Read.self)
        write = unsafeBitCast(register, to: Write.self)
    }

    func current(_ name: String) -> CursorImage? {
        var size = CGSize.zero, hot = CGPoint.zero
        var frames = 0, duration = 0.0
        var array: Unmanaged<CFArray>?
        guard read(connection, name, &size, &hot, &frames, &duration, &array) == 0,
              let images = array?.takeRetainedValue() as? [CGImage], !images.isEmpty,
              frames > 0 else { return nil }
        return CursorImage(size: size, hot: hot, frames: frames, duration: duration, images: images)
    }

    func install(_ name: String, _ cursor: CursorImage, global: Bool) throws {
        var seed: Int32 = 0
        guard write(connection, name, global, global, cursor.size, cursor.hot, cursor.frames,
                    cursor.duration, cursor.images as CFArray, &seed) == 0 else {
            throw ThemeError.registration(name)
        }
    }
}

final class CursorTheme {
    private let registry: CursorRegistry
    private let global: Bool
    private struct Backup {
        let original: CursorImage
        let base: CursorImage
        var applied: CursorImage
        var percent = 100
    }
    private var backups: [String: Backup] = [:]
    private var visible: [Data: Set<String>] = [:]
    private var pressedNames: Set<String> = []
    var active: Bool { !backups.isEmpty }

    init(registry: CursorRegistry, global: Bool) {
        self.registry = registry
        self.global = global
    }

    // On macOS 26/27 writes to legacy names may succeed without taking effect.
    // Use the same registered name for backup, installation and restoration.
    // https://github.com/alexzielenski/Mousecape/pull/308
    static func liveName(_ name: String, registered: (String) -> Bool) -> String {
        switch name {
        case "com.apple.coregraphics.Arrow", "com.apple.coregraphics.IBeam":
            let alias = name + "S"
            if registered(alias) { return alias }
        default: break
        }
        return name
    }

    func apply(_ catalog: CursorCatalog, points: Int = 24) throws {
        guard !active else { return }
        let images = try catalog.assets.mapValues { try $0.cursor(points: points) }
        var changes: [(String, CursorImage, CursorImage)] = []
        var hasArrow = false
        for role in catalog.roles.keys.sorted() {
            let name = Self.liveName(role) { registry.current($0) != nil }
            guard let key = catalog.roles[role], let image = images[key] else { throw ThemeError.invalid }
            // Some OS releases use a 30-frame beach ball that the registration
            // API cannot restore. Leave that role and unregistered roles alone.
            guard let original = registry.current(name), original.frames <= 24 else { continue }
            if key == "default" { hasArrow = true }
            changes.append((name, original, image))
        }
        guard hasArrow else {
            throw ThemeError.unavailable
        }
        do {
            for (name, original, image) in changes {
                try registry.install(name, image, global: global)
                backups[name] = Backup(original: original, base: image, applied: image)
                if image.frames == 1, let first = image.images.first {
                    visible[Data(CursorImage.pixels(first)), default: []].insert(name)
                }
                guard let actual = registry.current(name), image.matches(actual) else {
                    throw ThemeError.registration(name)
                }
            }
        } catch {
            try restore()
            throw error
        }
    }

    // Only update roles whose artwork matches the cursor under the pointer.
    // A drag can change it mid-press. Animated and app-drawn cursors use the overlay.
    func scale(_ percent: Int, current: CGImage?) throws {
        var targets: Set<String> = []
        if percent != 100, let current {
            let key = Data(CursorImage.pixels(current))
            targets = visible[key] ?? []
            if targets.isEmpty, let name = pressedNames.first,
               let frame = backups[name]?.applied.images.first, Data(CursorImage.pixels(frame)) == key {
                targets = pressedNames
            }
        }
        for name in pressedNames.union(targets) {
            let amount = targets.contains(name) ? percent : 100
            guard var backup = backups[name], backup.percent != amount,
                  let live = registry.current(name), live.matches(backup.applied) else { continue }
            let frame = try backup.base.pressed(amount)
            try registry.install(name, frame, global: global)
            backup.applied = frame
            backup.percent = amount
            backups[name] = backup
            if amount == 100 { pressedNames.remove(name) } else { pressedNames.insert(name) }
        }
    }

    func restore() throws {
        visible.removeAll()
        pressedNames.removeAll()
        for (name, backup) in backups {
            guard let current = registry.current(name) else { continue }
            // Respect changes made by another theme manager while Mochira ran.
            if current.matches(backup.applied) {
                do {
                    try registry.install(name, backup.original, global: global)
                    guard let restored = registry.current(name), restored.matches(backup.original) else { continue }
                } catch { continue }
            }
            backups.removeValue(forKey: name)
        }
        if let failed = backups.keys.first { throw ThemeError.registration(failed) }
    }
}
