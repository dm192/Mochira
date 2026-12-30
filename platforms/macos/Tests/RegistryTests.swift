import AppKit
import XCTest
@testable import Mochira

final class RegistryTests: XCTestCase {
    func testRecoveryPreservesAnimationAndAllResolutions() throws {
        // Use asymmetric frames so row inversion or channel swaps are visible.
        let images = try [16, 32].map { side -> CGImage in
            let context = try XCTUnwrap(CGContext(data: nil, width: side, height: side * 2,
                bitsPerComponent: 8, bytesPerRow: side * 4,
                space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
            context.setFillColor(red: 1, green: 0, blue: 0, alpha: 0.5)
            context.fill(CGRect(x: 0, y: 0, width: side, height: side))
            context.setFillColor(red: 0, green: 0, blue: 1, alpha: 1)
            context.fill(CGRect(x: 1, y: side, width: side - 1, height: side))
            return try XCTUnwrap(context.makeImage())
        }
        let cursor = CursorImage(size: CGSize(width: 16, height: 16), hot: CGPoint(x: 2, y: 3),
                                 frames: 2, duration: 0.125, images: images)
        let data = try PropertyListEncoder().encode(cursor)
        let decoded = try PropertyListDecoder().decode(CursorImage.self, from: data)
        XCTAssertTrue(cursor.matches(decoded))
    }

    func testAnimatedRegistrationAcceptsOnlyBinary32TimingRounding() throws {
        let context = try XCTUnwrap(CGContext(data: nil, width: 2, height: 48,
            bitsPerComponent: 8, bytesPerRow: 8, space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        context.setFillColor(red: 1, green: 0, blue: 0, alpha: 1)
        context.fill(CGRect(x: 0, y: 0, width: 2, height: 48))
        let requested = CursorImage(size: CGSize(width: 2, height: 2), hot: .zero,
                                    frames: 24, duration: 0.033, images: [try XCTUnwrap(context.makeImage())])
        var returned = requested
        returned.duration = Double(Float32(0.033))
        XCTAssertNotEqual(requested.duration, returned.duration)
        XCTAssertTrue(requested.matches(returned))
        XCTAssertTrue(returned.matches(requested))

        var changed = returned
        changed.duration = 0.04
        XCTAssertFalse(requested.matches(changed))
        changed.duration = Double(Float32(0.033).nextUp)
        XCTAssertFalse(requested.matches(changed))
        changed = returned
        changed.hot.x = 1
        XCTAssertFalse(requested.matches(changed))
        changed = returned
        context.clear(CGRect(x: 1, y: 47, width: 1, height: 1))
        changed.images[0] = try XCTUnwrap(context.makeImage())
        XCTAssertFalse(requested.matches(changed))

        for invalid in [0, -0.033, Double.nan, .infinity, .greatestFiniteMagnitude, .leastNonzeroMagnitude] {
            changed = requested
            changed.duration = invalid
            XCTAssertFalse(changed.matches(changed))
        }
    }

    func testStaticDurationRemainsExact() throws {
        let context = try XCTUnwrap(CGContext(data: nil, width: 2, height: 2,
            bitsPerComponent: 8, bytesPerRow: 8, space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        var cursor = CursorImage(size: CGSize(width: 2, height: 2), hot: .zero,
                                 frames: 1, duration: 0, images: [try XCTUnwrap(context.makeImage())])
        XCTAssertTrue(cursor.matches(cursor))
        cursor.duration = 0.033
        var changed = cursor
        changed.duration = Double(Float32(cursor.duration))
        XCTAssertFalse(cursor.matches(changed))
    }

    func testLiveNames() {
        for role in ["com.apple.coregraphics.Arrow", "com.apple.coregraphics.IBeam"] {
            XCTAssertEqual(CursorTheme.liveName(role) { $0 == role + "S" }, role + "S")
            XCTAssertEqual(CursorTheme.liveName(role) { _ in false }, role)
        }
        let other = "com.apple.coregraphics.IBeamXOR"
        XCTAssertEqual(CursorTheme.liveName(other) { _ in true }, other)
    }

    @MainActor func testLocalRegistration() async throws {
        _ = NSApplication.shared
        let registry = try CursorRegistry()
        let arrow = try XCTUnwrap(registry.current("com.apple.coregraphics.Arrow"))
        let key = "io.github.dm192.Mochira.test." + UUID().uuidString
        try registry.install(key, arrow, global: false)
        let saved = try XCTUnwrap(registry.current(key))
        XCTAssertTrue(arrow.matches(saved))
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let file = root.appendingPathComponent("dist/Mochira.app/Contents/Resources/Cursors.plist")
        try XCTSkipUnless(FileManager.default.fileExists(atPath: file.path), "Build the app to test the bundled theme")
        let data = try Data(contentsOf: file)
        let catalog = try PropertyListDecoder().decode(CursorCatalog.self, from: data)
        var roles: [String: String] = [:]
        var originals: [String: CursorImage] = [:]
        for (name, role) in catalog.roles {
            guard let original = registry.current(name), original.frames <= 24 else { continue }
            let local = key + role + String(roles.count)
            try registry.install(local, original, global: false)
            originals[local] = original
            roles[local] = role
        }
        let session = CursorTheme(registry: registry, global: false)
        try session.apply(CursorCatalog(roles: roles, assets: catalog.assets))
        XCTAssertTrue(session.active)
        let base = try XCTUnwrap(catalog.assets["default"]).cursor()
        let retina = try XCTUnwrap(base.images.max { $0.width < $1.width })
        XCTAssertTrue(try session.scale(90, current: [retina], hot: base.hot))
        let held = try base.pressed(90)
        XCTAssertTrue(try session.scale(90, current: held.images, hot: held.hot))
        let wrongHotspot = CGPoint(x: base.hot.x + 1, y: base.hot.y)
        XCTAssertFalse(try session.scale(90, current: [retina], hot: wrongHotspot))
        XCTAssertTrue(try session.scale(100, current: [], hot: .zero))
        try session.restore()
        XCTAssertFalse(session.active)
        for (local, original) in originals {
            XCTAssertTrue(original.matches(try XCTUnwrap(registry.current(local))))
        }
        let compensated = CursorTheme(registry: registry, global: false)
        try compensated.apply(CursorCatalog(roles: roles, assets: catalog.assets), points: 32, compensated: true)
        for (name, role) in roles {
            let actual = try XCTUnwrap(registry.current(name))
            let full = try XCTUnwrap(catalog.assets[role]).cursor(points: 32)
            XCTAssertEqual(actual.hot, full.hot)
            XCTAssertTrue(actual.matches(try full.pressed(90)), role)
            if full.frames == 1 {
                for rep in actual.images {
                    XCTAssertTrue(compensated.matchesStatic(rep, hot: actual.hot), role)
                }
            } else {
                XCTAssertTrue(actual.matches(full))
            }
        }
        func cursor(_ frame: CursorImage) -> NSCursor {
            let image = NSImage(size: frame.size)
            let bitmap = NSBitmapImageRep(cgImage: frame.images[1])
            bitmap.size = frame.size
            image.addRepresentation(bitmap)
            return NSCursor(image: image, hotSpot: frame.hot)
        }
        let fullArrow = try XCTUnwrap(catalog.assets["default"]).cursor(points: 32)
        let activeArrow = try fullArrow.pressed(90)
        XCTAssertEqual(compensated.classify(nil), .matching)
        XCTAssertEqual(compensated.classify(cursor(fullArrow)), .matching)
        XCTAssertEqual(compensated.classify(cursor(activeArrow)), .compensated)
        var custom = activeArrow
        custom.hot.x += 1
        XCTAssertEqual(compensated.classify(cursor(custom)), .unmatched)
        XCTAssertEqual(compensated.classify(cursor(activeArrow)), .compensated)
        try compensated.restore()
        XCTAssertEqual(compensated.classify(cursor(fullArrow)), .unmatched)
        for asset in catalog.assets.keys.sorted() {
            let cursor = try XCTUnwrap(catalog.assets[asset]).cursor()
            try registry.install(key, cursor, global: false)
            let actual = try XCTUnwrap(registry.current(key))
            XCTAssertTrue(cursor.matches(actual), asset)
        }
    }
}
