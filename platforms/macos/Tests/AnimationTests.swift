import XCTest
@testable import Mochira

final class AnimationTests: XCTestCase {
    private let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    private var scale = 1.5
    private var writes: [Double] = []

    override func tearDown() {
        try? FileManager.default.removeItem(at: file)
        super.tearDown()
    }

    private func session(_ abi: ScaleABI = .float64) throws -> ScaleSession {
        try ScaleSession(file: file, abi: abi, read: { self.scale }, write: {
            self.writes.append($0)
            self.scale = $0
        })
    }

    func testRoutingAndMigration() {
        XCTAssertEqual(AnimationMode.saved(nil, legacyShrink: false), .highlight)
        XCTAssertEqual(AnimationMode.saved(nil, legacyShrink: true), .automatic)
        XCTAssertEqual(AnimationMode.saved("image", legacyShrink: false), .image)
        XCTAssertEqual(AnimationMode.automatic.route(theme: true, native: false, verifiedImage: false), .highlight)
        XCTAssertEqual(AnimationMode.automatic.route(theme: true, native: true, verifiedImage: true), .native)
        XCTAssertEqual(AnimationMode.native.route(theme: false, native: true, verifiedImage: false), .native)
        XCTAssertEqual(AnimationMode.native.route(theme: true, native: false, verifiedImage: true), .image)
        XCTAssertEqual(AnimationMode.image.route(theme: false, native: true, verifiedImage: true), .highlight)
        XCTAssertEqual(AnimationMode.image.route(theme: true, native: false, verifiedImage: false), .image)
        XCTAssertEqual(AnimationMode.highlight.route(theme: true, native: true, verifiedImage: true), .highlight)
    }

    func testPressHoldReboundAndRelease() throws {
        let active = try session()
        for percent in [100, 95, 90, 90, 90, 103, 100, 100] { try active.apply(percent) }
        XCTAssertEqual(writes, [1.425, 1.35, 1.545, 1.5])
        XCTAssertFalse(FileManager.default.fileExists(atPath: file.path))
    }

    func testRestoreAfterInterruptedHold() throws {
        try session(.float32).apply(90)
        XCTAssertEqual(scale, Double(Float(1.35)))
        let next = try session(.float32)
        XCTAssertEqual(next.base, 1.5)
        XCTAssertEqual(scale, 1.5)
        try next.apply(95)
        try next.restore()
        XCTAssertEqual(scale, 1.5)
    }

    func testExternalChangeCancelsSession() throws {
        let active = try session()
        try active.apply(90)
        scale = 2
        XCTAssertThrowsError(try active.apply(100))
        try active.restore()
        XCTAssertThrowsError(try active.apply(90))
        XCTAssertEqual(scale, 2)
        XCTAssertEqual(writes.count, 1)
    }

    func testReadFailureKeepsJournal() throws {
        let active = try session()
        try active.apply(90)
        scale = .nan
        XCTAssertThrowsError(try active.apply(95))
        XCTAssertThrowsError(try active.restore())
        XCTAssertTrue(FileManager.default.fileExists(atPath: file.path))
        scale = 1.35
        try active.restore()
        XCTAssertEqual(scale, 1.5)
    }

    func testPartialWriteRestoresBaseline() throws {
        let active = try ScaleSession(file: file, abi: .float64, read: { self.scale }, write: {
            self.scale = $0
            if $0 != 1.5 { throw ThemeError.unavailable }
        })
        XCTAssertThrowsError(try active.apply(89))
        XCTAssertThrowsError(try active.apply(90))
        XCTAssertEqual(scale, 1.5)
        XCTAssertTrue(active.stopped)
    }
}
