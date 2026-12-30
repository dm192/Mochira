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
        XCTAssertEqual(AnimationMode.saved("native", legacyShrink: false), .automatic)
        XCTAssertEqual(AnimationMode.allCases.map { $0.rawValue }, ["automatic", "compensated", "image", "highlight"])
        XCTAssertEqual(AnimationMode.automatic.route(theme: true), .highlight)
        XCTAssertEqual(AnimationMode.image.route(theme: false), .highlight)
        XCTAssertEqual(AnimationMode.image.route(theme: true), .image)
        XCTAssertEqual(AnimationMode.highlight.route(theme: true), .highlight)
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

extension AnimationTests {
    func testFeedbackToggleKeepsCompensationSession() {
        for feedback in [true, false, true] {
            XCTAssertEqual(AnimationMode.compensated.sessionMode(theme: true, feedback: feedback), .compensated)
        }
        XCTAssertEqual(AnimationMode.image.sessionMode(theme: true, feedback: false), .highlight)
        XCTAssertEqual(AnimationMode.compensated.sessionMode(theme: false, feedback: false), .highlight)
    }

    func testCompensationIsOptInAndRequiresTheme() throws {
        XCTAssertEqual(AnimationMode.compensated.route(theme: false), .highlight)
        XCTAssertEqual(AnimationMode.compensated.route(theme: true), .compensated)
        XCTAssertThrowsError(try session().compensate(100, matched: true))
        XCTAssertTrue(writes.isEmpty)
    }

    func testCompensatedPressReboundAndLeavingTheme() throws {
        scale = 1
        let active = try session(.float32)
        for percent in [100, 99, 95, 90, 90, 105, 100] {
            try active.compensate(percent, matched: true)
            XCTAssertEqual(scale * 0.9, Double(percent) / 100, accuracy: 0.000001)
            XCTAssertGreaterThanOrEqual(scale, 1)
        }
        try active.compensate(100, matched: false)
        XCTAssertEqual(scale, 1)
        XCTAssertEqual(writes.count, 7)
        XCTAssertFalse(FileManager.default.fileExists(atPath: file.path))
        try active.compensate(100, matched: true)
        try active.restore()
        XCTAssertEqual(scale, 1)
    }

    func testCompensatedRecoveryAndExternalChange() throws {
        scale = 1
        try session(.float32).compensate(105, matched: true)
        XCTAssertGreaterThan(scale, 1.16)
        let next = try session(.float32)
        XCTAssertEqual(scale, 1)
        try next.compensate(100, matched: true)
        scale = 1.75
        XCTAssertThrowsError(try next.compensate(90, matched: true))
        try next.restore()
        XCTAssertEqual(scale, 1.75)
    }
}
