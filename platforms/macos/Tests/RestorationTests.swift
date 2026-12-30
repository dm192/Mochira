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
    // Use a stable executable so macOS script launch checks do not race the IPC deadlines.
    private func helper(_ script: String, action: (ThemeSession) -> Void = { _ in },
                        status: @escaping (AnimationStatus) -> Void = { _ in },
                        check: @escaping (Error?) -> Void) throws {
        let done = expectation(description: "helper completion")
        let session = try ThemeSession(points: 24, status: status,
                                       executable: URL(fileURLWithPath: "/bin/sh"),
                                       arguments: ["-c", script], startTimeout: 0.5,
                                       stopTimeout: 0.4) { error in
            check(error)
            done.fulfill()
        }
        action(session)
        withExtendedLifetime(session) { wait(for: [done], timeout: 3) }
    }

    func testLiveRouteChanges() throws {
        var states: [AnimationStatus] = []
        weak var child: ThemeSession?
        try helper("printf '\\003\\004\\003'; cat >/dev/null", action: { child = $0 }, status: {
            states.append($0)
            if states.count == 3 { child?.stop() }
        }) { XCTAssertNil($0) }
        XCTAssertEqual(states, [.image, .unmatched, .image])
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
        printf '\\003'
        cat >/dev/null
        """
        weak var child: ThemeSession?
        try helper(script, action: { session in
            child = session
            session.scale(90)
            session.scale(100)
        }, status: { state in
            // Wait until the child confirms the final frame before closing its pipe.
            if state == .image { child?.stop() }
        }) { XCTAssertNil($0) }
    }

    func testBlockedWriterDoesNotHangShutdown() throws {
        weak var child: ThemeSession?
        var started = false
        try helper("printf '\\001'; sleep 2", action: { child = $0 }, status: { _ in
            // Before acknowledgement scale() coalesces all frames into one byte.
            guard let child else { return XCTFail("Missing ready session") }
            started = true
            for _ in 0..<200_000 { child.scale(90) }
            child.scale(100)
        }) { error in
            XCTAssertTrue(started)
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

extension RestorationTests {
    func testThrowingInstallLeavesUnexpectedImage() throws {
        var live = 1
        let journal = Restoration<Int>(read: { _ in live }, write: { _, target in
            if target == 2 {
                live = 3
                throw ThemeError.unavailable
            }
            live = target
        }, matches: ==)
        XCTAssertThrowsError(try journal.install("arrow", original: 1, image: 2))
        XCTAssertTrue(journal.active)
        try journal.restore()
        XCTAssertEqual(live, 1)
        XCTAssertFalse(journal.active)
    }

    func testThrowingRestoreTracksItsOwnMutation() throws {
        var live = 1
        let journal = Restoration<Int>(read: { _ in live }, write: { _, target in
            if live == 2 && target == 1 {
                live = 3
                throw ThemeError.unavailable
            }
            live = target
        }, matches: ==)
        try journal.install("arrow", original: 1, image: 2)
        XCTAssertThrowsError(try journal.restore())
        XCTAssertEqual(live, 3)
        XCTAssertTrue(journal.active)
        try journal.restore()
        XCTAssertEqual(live, 1)
    }

    private func withJournal(_ body: (URL) throws -> Void) throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false)
        defer { try? FileManager.default.removeItem(at: directory) }
        try body(directory.appendingPathComponent("recovery-v1.plist"))
    }

    func testFailedRecoveryBlocksNewBaselineAndSurvivesRestart() throws {
        try withJournal { file in
            var live = 1
            var fail = true
            func newSession() -> Restoration<Int> {
                Restoration(read: { _ in live }, write: { _, value in
                    if fail && value == 1 {
                        live += 1
                        throw ThemeError.unavailable
                    }
                    live = value
                }, matches: ==)
            }
            do {
                let first = newSession()
                try first.recover(at: file)
                try first.install("arrow", original: 1, image: 2)
                XCTAssertThrowsError(try first.finish(at: file, wait: { _ in }))
                XCTAssertEqual(live, 5)
            }
            let blocked = newSession()
            XCTAssertThrowsError(try blocked.recover(at: file, wait: { _ in }))
            XCTAssertEqual(live, 8)
            XCTAssertThrowsError(try blocked.install("arrow", original: 8, image: 9))
            fail = false
            let next = newSession()
            try next.recover(at: file)
            XCTAssertEqual(live, 1)
            XCTAssertFalse(FileManager.default.fileExists(atPath: file.path))
            try next.install("arrow", original: 1, image: 4)
            try next.restore()
            XCTAssertEqual(live, 1)
        }
    }

    func testExternalChangeDuringDowntimeWins() throws {
        try withJournal { file in
            var live = 1
            let journal = Restoration<Int>(read: { _ in live }, write: { _, target in
                if target == 1 { throw ThemeError.unavailable }
                live = target
            }, matches: ==)
            try journal.install("text", original: 1, image: 2)
            XCTAssertThrowsError(try journal.finish(at: file, wait: { _ in }))
            live = 99
            let next = Restoration<Int>(read: { _ in live }, write: { _, _ in XCTFail() }, matches: ==)
            XCTAssertThrowsError(try next.recover(at: file))
            XCTAssertEqual(live, 99)
            XCTAssertFalse(next.active)
            XCTAssertFalse(FileManager.default.fileExists(atPath: file.path))
        }
    }

    func testUncertainOwnershipSurvivesRestart() throws {
        try withJournal { file in
            var live: Int? = 1
            let first = Restoration<Int>(read: { _ in live }, write: { _, _ in
                live = nil
                throw ThemeError.unavailable
            }, matches: ==)
            XCTAssertThrowsError(try first.install("arrow", original: 1, image: 2))
            XCTAssertThrowsError(try first.finish(at: file, wait: { _ in }))
            live = 99
            let next = Restoration<Int>(read: { _ in live }, write: { _, _ in XCTFail() }, matches: ==)
            XCTAssertThrowsError(try next.recover(at: file, wait: { _ in }))
            XCTAssertTrue(next.active)
            XCTAssertEqual(live, 99)
            XCTAssertTrue(FileManager.default.fileExists(atPath: file.path))
        }
    }

    func testCorruptJournalBlocksActivation() throws {
        try withJournal { file in
            let bad = Data("incomplete".utf8)
            try bad.write(to: file)
            let next = Restoration<Int>(read: { _ in 1 }, write: { _, _ in XCTFail() }, matches: ==)
            XCTAssertThrowsError(try next.recover(at: file))
            XCTAssertThrowsError(try next.install("arrow", original: 1, image: 2))
            XCTAssertEqual(try Data(contentsOf: file), bad)
        }
    }

    func testFailedCheckpointKeepsLockUntilRecovery() throws {
        try withJournal { file in
            let dir = file.deletingLastPathComponent()
            let lock = try SessionLock(directory: dir)
            var live = 1
            var fail = true
            let journal = Restoration<Int>(read: { _ in live }, write: { _, target in
                if target == 1 && fail { throw ThemeError.unavailable }
                live = target
            }, matches: ==)
            try journal.install("arrow", original: 1, image: 2)
            try withExtendedLifetime(lock) {
                try journal.finish(at: file.appendingPathComponent("missing")) { delay in
                    if delay >= 1 {
                        XCTAssertTrue(journal.active)
                        do {
                            _ = try SessionLock(directory: dir)
                            XCTFail("Lost exclusive lock")
                        } catch {}
                        fail = false
                    }
                }
            }
            XCTAssertEqual(live, 1)
        }
    }
}
