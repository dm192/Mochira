import AppKit
import XCTest
@testable import Mochira

final class RegistryTests: XCTestCase {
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
        try session.restore()
        XCTAssertFalse(session.active)
        for (local, original) in originals {
            XCTAssertTrue(original.matches(try XCTUnwrap(registry.current(local))))
        }
        for asset in catalog.assets.keys.sorted() {
            let cursor = try XCTUnwrap(catalog.assets[asset]).cursor()
            try registry.install(key, cursor, global: false)
            let actual = try XCTUnwrap(registry.current(key))
            XCTAssertTrue(cursor.matches(actual), asset)
        }
    }
}
