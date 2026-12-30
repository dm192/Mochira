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

    private func matchesDuration(_ other: Double) -> Bool {
        guard duration.isFinite, other.isFinite else { return false }
        guard frames > 1 else { return duration == other }
        // WindowServer can round an animated frame interval to binary32.
        // Compare in that format only, rejecting overflow and underflow to
        // zero. A broader tolerance could mistake another theme for ours.
        let interval = Float32(duration)
        return interval.isFinite && interval > 0 && interval == Float32(other)
    }

    // Compare normalized pixels, since WindowServer can change the bitmap format.
    func matches(_ other: CursorImage) -> Bool {
        guard size == other.size, hot == other.hot, frames == other.frames,
              matchesDuration(other.duration), images.count == other.images.count else { return false }
        // A Retina-only change is still a change of ownership.
        return zip(images, other.images).allSatisfy { a, b in
            guard a.width == b.width, a.height == b.height else { return false }
            let pixels = Self.pixels(a)
            return !pixels.isEmpty && pixels == Self.pixels(b)
        }
    }

    static func pixels(_ image: CGImage) -> [UInt8] {
        var bytes = [UInt8](repeating: 0, count: image.width * image.height * 4)
        let drawn = bytes.withUnsafeMutableBytes { buffer -> Bool in
            let context = CGContext(data: buffer.baseAddress, width: image.width, height: image.height,
                                    bitsPerComponent: 8, bytesPerRow: image.width * 4,
                                    space: CGColorSpaceCreateDeviceRGB(),
                                    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
            guard let context else { return false }
            context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
            return true
        }
        return drawn ? bytes : []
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
    private let restoration: Restoration<CursorImage>
    private struct Backup {
        let base: CursorImage
        var applied: CursorImage
        var percent = 100
    }
    private var backups: [String: Backup] = [:]
    // A cursor may expose just the Retina representation. Pixel bytes alone
    // are ambiguous when two roles use the same art with different hotspots.
    private struct Fingerprint: Hashable {
        let width, height: Int
        let hotX, hotY: CGFloat
        let pixels: Data

        init?(_ image: CGImage, hot: CGPoint) {
            width = image.width
            height = image.height
            hotX = hot.x
            hotY = hot.y
            pixels = Data(CursorImage.pixels(image))
            if pixels.isEmpty { return nil }
        }
    }
    private var visible: [Fingerprint: Set<String>] = [:]
    private var previousArtwork: Set<Fingerprint> = []
    private var pressedNames: Set<String> = []
    var active: Bool { restoration.active }

    init(registry: CursorRegistry, global: Bool) {
        self.registry = registry
        restoration = Restoration(read: registry.current, write: { name, cursor in
            try registry.install(name, cursor, global: global)
        }, matches: { $0.matches($1) })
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

    func apply(_ catalog: CursorCatalog, points: Int = 24, compensated: Bool = false) throws {
        guard !active else { throw ThemeError.busy }
        let fullSize = try catalog.assets.mapValues { try $0.cursor(points: points) }
        let images = compensated ? try fullSize.mapValues { try $0.pressed(90) } : fullSize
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
        // Prepare the entire lookup before changing the first system role.
        // Old images can remain visible until the owning app changes cursors.
        // Recognize those for diagnostics only, never enlarge them.
        for (name, original, image) in changes where image.frames == 1 {
            for rep in image.images {
                if let key = Fingerprint(rep, hot: image.hot) {
                    visible[key, default: []].insert(name)
                }
            }
            if compensated { rememberPrevious(original) }
        }
        if compensated {
            for image in fullSize.values { rememberPrevious(image) }
        }
        do {
            for (name, original, image) in changes {
                try restoration.install(name, original: original, image: image)
                backups[name] = Backup(base: image, applied: image)
            }
        } catch {
            try restore()
            throw error
        }
    }

    private func rememberPrevious(_ image: CursorImage) {
        guard image.frames == 1 else { return }
        for rep in image.images {
            if let key = Fingerprint(rep, hot: image.hot) { previousArtwork.insert(key) }
        }
    }

    func classify(_ cursor: NSCursor?) -> AnimationStatus {
        guard let cursor else { return .matching }
        let reps = cursor.image.representations
        var previous = false
        var decoded = false
        for rep in reps {
            guard let bitmap = rep as? NSBitmapImageRep else { continue }
            if (bitmap.value(forProperty: .frameCount) as? Int ?? 1) > 1 { return .unmatched }
            guard let image = bitmap.cgImage, let key = Fingerprint(image, hot: cursor.hotSpot) else { continue }
            decoded = true
            if visible[key] != nil { return .compensated }
            if previousArtwork.contains(key) { previous = true }
        }
        if !decoded, let image = cursor.image.cgImage(forProposedRect: nil, context: nil, hints: nil),
           let key = Fingerprint(image, hot: cursor.hotSpot) {
            if visible[key] != nil { return .compensated }
            previous = previousArtwork.contains(key)
        }
        return previous ? .matching : .unmatched
    }

    func matchesStatic(_ image: CGImage, hot: CGPoint) -> Bool {
        guard let key = Fingerprint(image, hot: hot) else { return false }
        return visible[key] != nil
    }

    // Only update roles whose artwork matches the cursor under the pointer.
    // A drag can change it mid-press. Animated and app-drawn cursors use the overlay.
    func scale(_ percent: Int, current: [CGImage], hot: CGPoint) throws -> Bool {
        var targets: Set<String> = []
        if percent != 100 {
            for rep in current {
                guard let key = Fingerprint(rep, hot: hot) else { continue }
                if let names = visible[key] {
                    targets = names
                    break
                }
                // Keep tracking a previously scaled image while the pointer
                // crosses displays or WindowServer changes representation.
                for name in pressedNames {
                    guard let applied = backups[name]?.applied else { continue }
                    if applied.images.contains(where: { Fingerprint($0, hot: applied.hot) == key }) {
                        targets.insert(name)
                    }
                }
                if !targets.isEmpty { break }
            }
        }
        for name in pressedNames.union(targets) {
            let amount = targets.contains(name) ? percent : 100
            guard var backup = backups[name], backup.percent != amount else { continue }
            guard let live = registry.current(name) else { throw ThemeError.unavailable }
            guard live.matches(backup.applied) else {
                pressedNames.remove(name)
                continue
            }
            let frame = try backup.base.pressed(amount)
            try restoration.install(name, original: backup.base, image: frame)
            backup.applied = frame
            backup.percent = amount
            backups[name] = backup
            if amount == 100 { pressedNames.remove(name) } else { pressedNames.insert(name) }
        }
        return percent == 100 || !pressedNames.isEmpty
    }

    func recover(at file: URL) throws {
        try restoration.recover(at: file)
    }

    func finish(at file: URL) throws {
        try restoration.finish(at: file)
    }

    func restore() throws {
        visible.removeAll()
        previousArtwork.removeAll()
        pressedNames.removeAll()
        backups.removeAll()
        try restoration.restore()
    }
}

// Store the same premultiplied RGBA samples used by matches(). An encoded
// preview or a single resolution would lose Retina data or animation frames.
extension CursorImage: Codable {
    private struct Bitmap: Codable {
        let width, height: Int
        let rgba: Data

        func decode() throws -> CGImage {
            guard width > 0, height > 0, width <= rgba.count / 4,
                  height == rgba.count / (width * 4), rgba.count == width * 4 * height,
                  let provider = CGDataProvider(data: rgba as CFData),
                  let image = CGImage(width: width, height: height, bitsPerComponent: 8,
                                      bitsPerPixel: 32, bytesPerRow: width * 4,
                                      space: CGColorSpaceCreateDeviceRGB(),
                                      bitmapInfo: .init(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
                                      provider: provider, decode: nil, shouldInterpolate: false,
                                      intent: .defaultIntent) else { throw ThemeError.invalid }
            return image
        }
    }

    private struct Snapshot: Codable {
        let size: CGSize
        let hot: CGPoint
        let frames: Int
        let duration: Double
        let images: [Bitmap]
    }

    func encode(to encoder: Encoder) throws {
        let bitmaps = try images.map { image -> Bitmap in
            let pixels = Self.pixels(image)
            guard !pixels.isEmpty else { throw ThemeError.invalid }
            return Bitmap(width: image.width, height: image.height, rgba: Data(pixels))
        }
        try Snapshot(size: size, hot: hot, frames: frames, duration: duration,
                     images: bitmaps).encode(to: encoder)
    }

    init(from decoder: Decoder) throws {
        let saved = try Snapshot(from: decoder)
        guard saved.size.width.isFinite, saved.size.height.isFinite,
              saved.size.width > 0, saved.size.height > 0,
              saved.hot.x.isFinite, saved.hot.y.isFinite, saved.duration.isFinite,
              saved.frames > 0, !saved.images.isEmpty else { throw ThemeError.invalid }
        self.init(size: saved.size, hot: saved.hot, frames: saved.frames,
                  duration: saved.duration, images: try saved.images.map { try $0.decode() })
    }
}
