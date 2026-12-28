import Foundation
import XCTest
@testable import Mochira

final class RestorationTests: XCTestCase {
    func testExclusiveLock() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: dir) }
        let first = try SessionLock(directory: dir)
        try withExtendedLifetime(first) {
            XCTAssertThrowsError(try SessionLock(directory: dir))
        }
    }

    func testReleaseOnClose() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: dir) }
        var owner: SessionLock? = try SessionLock(directory: dir)
        XCTAssertNotNil(owner)
        owner = nil
        XCTAssertNoThrow(try SessionLock(directory: dir))
    }

    func testPartialApplicationRestoresObservedMismatch() throws {
        var values = ["arrow": 1, "text": 2]
        let journal = Restoration<Int>(read: { values[$0] }, write: {
            values[$0] = $1 == 20 ? 21 : $1
        }, matches: ==)
        try journal.install("arrow", original: 1, image: 10)
        XCTAssertThrowsError(try journal.install("text", original: 2, image: 20))
        try journal.restore()
        XCTAssertEqual(values, ["arrow": 1, "text": 2])
        XCTAssertFalse(journal.active)
    }

    func testWriteThrowsAfterChangingRegistry() throws {
        var value = 1
        let journal = Restoration<Int>(read: { _ in value }, write: { _, image in
            value = image
            if image == 2 { throw ThemeError.unavailable }
        }, matches: ==)
        XCTAssertThrowsError(try journal.install("arrow", original: 1, image: 2))
        try journal.restore()
        XCTAssertEqual(value, 1)
    }

    func testRetryAfterFailedRestoreAndRespectExternalChange() throws {
        var values = ["arrow": 1, "text": 2]
        var failing = true
        let journal = Restoration<Int>(read: { values[$0] }, write: { name, value in
            if failing && value == 1 { throw ThemeError.unavailable }
            values[name] = value
        }, matches: ==)
        try journal.install("arrow", original: 1, image: 10)
        try journal.install("arrow", original: 10, image: 9)
        try journal.install("text", original: 2, image: 20)
        values["text"] = 99
        XCTAssertThrowsError(try journal.restore())
        XCTAssertTrue(journal.active)
        failing = false
        try journal.restore()
        XCTAssertEqual(values, ["arrow": 1, "text": 99])
        XCTAssertFalse(journal.active)
    }

    func testNoReadbackRetainsUnresolvedBackup() throws {
        var value: Int? = 1
        let journal = Restoration<Int>(read: { _ in value }, write: { _, image in
            value = image == 2 ? nil : image
        }, matches: ==)
        XCTAssertThrowsError(try journal.install("arrow", original: 1, image: 2))
        value = 3
        XCTAssertThrowsError(try journal.restore())
        XCTAssertTrue(journal.active)
        XCTAssertEqual(value, 3)
        value = 2
        try journal.restore()
        XCTAssertEqual(value, 1)
    }

    // A short-lived stand-in exercises the real pipes without using WindowServer.
    private func helper(_ script: String, action: (ThemeSession) -> Void = { _ in },
                        check: @escaping (Error?) -> Void) throws {
        let path = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: path) }
        try ("#!/bin/sh\n" + script + "\n").write(to: path, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: path.path)
        let done = expectation(description: "helper completion")
        let session = try ThemeSession(points: 24, executable: path, startTimeout: 0.5,
                                       stopTimeout: 0.4) { error in
            check(error)
            done.fulfill()
        }
        action(session)
        withExtendedLifetime(session) { wait(for: [done], timeout: 3) }
    }

    func testOrderlyEOF() throws {
        try helper("printf '\\001'; cat >/dev/null", action: { $0.stop() }) { XCTAssertNil($0) }
    }

    func testUnexpectedExitIsReported() throws {
        try helper("printf '\\001'; exit 0") { XCTAssertNotNil($0) }
    }

    func testLatestScaleWinsDuringStartup() throws {
        // Decimal 100 is ASCII "d". A matching child waits for the parent
        // to close stdin and exits normally; any stale frame fails the test.
        let script = """
        printf '\\001'
        test "$(dd bs=1 count=1 2>/dev/null)" = d || exit 1
        cat >/dev/null
        """
        try helper(script, action: { session in
            session.scale(90)
            session.scale(100)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { session.stop() }
        }) { XCTAssertNil($0) }
    }

    func testBlockedWriterDoesNotHangShutdown() throws {
        try helper("printf '\\001'; sleep 2", action: { session in
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                // Exceed the pipe capacity while the child ignores stdin.
                for _ in 0..<200_000 { session.scale(90) }
                session.scale(100)
            }
        }) { error in
            guard case ThemeError.timeout? = error as? ThemeError else {
                return XCTFail("Expected a bounded shutdown")
            }
        }
    }

    func testStalledHelperTimesOut() throws {
        try helper("sleep 2") { error in
            guard case ThemeError.timeout? = error as? ThemeError else {
                return XCTFail("Expected timeout")
            }
        }
    }
}
