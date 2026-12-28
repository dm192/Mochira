import Foundation
#if canImport(Darwin)
import Darwin
#else
import Glibc
#endif

enum ThemeError: Error {
    case invalid, unavailable, busy, timeout, registration(String)
}

// The helper, not the menu app, owns the lock. A parent crash closes the
// control pipe but must not let a new helper snapshot a half-restored theme.
final class SessionLock {
    private let descriptor: Int32

    static func supportDirectory() throws -> URL {
        let support = try FileManager.default.url(for: .applicationSupportDirectory,
            in: .userDomainMask, appropriateFor: nil, create: true)
        return support.appendingPathComponent("io.github.dm192.Mochira")
    }

    init(directory: URL) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true,
                                                attributes: [.posixPermissions: 0o700])
        let path = directory.appendingPathComponent("theme.lock").path
        let fd = open(path, O_CREAT | O_RDWR | O_CLOEXEC | O_NOFOLLOW, 0o600)
        guard fd >= 0 else { throw ThemeError.unavailable }
        guard flock(fd, LOCK_EX | LOCK_NB) == 0 else {
            let code = errno
            close(fd)
            throw code == EWOULDBLOCK ? ThemeError.busy : ThemeError.unavailable
        }
        descriptor = fd
    }

    // Never unlink the lock file. Another opener could lock a different inode.
    deinit { close(descriptor) }
}

// A write can change the registry even if it throws. Both installation and
// restoration must check the post-attempt state before interpreting errors.
final class Restoration<Value: Codable> {
    private enum State: Codable {
        case observed(Value)
        // Without a readback we can only recognize the last known image or
        // our intended replacement. A third image requires later recovery.
        case unresolved(before: Value, requested: Value)
    }

    private struct Entry: Codable {
        let original: Value
        let state: State
    }

    private var entries: [String: Entry] = [:]
    private let read: (String) -> Value?
    private let write: (String, Value) throws -> Void
    private let matches: (Value, Value) -> Bool
    private var recovering = false
    private var externalChange = false

    init(read: @escaping (String) -> Value?, write: @escaping (String, Value) throws -> Void,
         matches: @escaping (Value, Value) -> Bool) {
        self.read = read
        self.write = write
        self.matches = matches
    }

    var active: Bool { !entries.isEmpty }

    private func attempt(_ name: String, original: Value, before: Value, image: Value) throws {
        let result = Result { try write(name, image) }
        let actual = read(name)
        let state = actual.map(State.observed) ?? .unresolved(before: before, requested: image)
        entries[name] = Entry(original: original, state: state)
        try result.get()
        guard let actual, matches(actual, image) else { throw ThemeError.registration(name) }
    }

    func install(_ name: String, original: Value, image: Value) throws {
        guard !recovering, let live = read(name) else { throw ThemeError.registration(name) }
        if let previous = entries[name] {
            guard case .observed(let owned) = previous.state, matches(live, owned) else {
                throw ThemeError.registration(name)
            }
        } else if !matches(live, original) {
            throw ThemeError.registration(name)
        }
        try attempt(name, original: entries[name]?.original ?? original, before: live, image: image)
    }

    func restore() throws {
        for (name, entry) in entries {
            guard let current = read(name) else { continue }
            if matches(current, entry.original) {
                entries.removeValue(forKey: name)
                continue
            }
            switch entry.state {
            case .observed(let owned):
                // Another manager replaced our last verified image. Respect it.
                guard matches(current, owned) else {
                    externalChange = true
                    entries.removeValue(forKey: name)
                    continue
                }
            case .unresolved(let before, let requested):
                guard matches(current, before) || matches(current, requested) else { continue }
            }
            do {
                try attempt(name, original: entry.original, before: current, image: entry.original)
                entries.removeValue(forKey: name)
            } catch {
                // The attempt updated the journal. Keep restoring other roles.
                continue
            }
        }
        if let failed = entries.keys.sorted().first { throw ThemeError.registration(failed) }
    }

    // Called under SessionLock, before taking any new baseline. A corrupt or
    // unreadable journal must block activation just like a failed recovery.
    func recover(at file: URL, wait: (TimeInterval) -> Void = Thread.sleep(forTimeInterval:)) throws {
        guard !active else { throw ThemeError.busy }
        let data: Data
        do { data = try Data(contentsOf: file) }
        catch CocoaError.fileReadNoSuchFile { return }
        recovering = true
        entries = try PropertyListDecoder().decode([String: Entry].self, from: data)
        try finish(at: file, wait: wait)
        try FileManager.default.removeItem(at: file)
        // Don't immediately replace an external theme during automatic startup.
        guard !externalChange else { throw ThemeError.unavailable }
        recovering = false
    }

    // Only checkpoint outstanding failures. Persisting all representations
    // on every animation frame would put disk I/O on the cursor path.
    func finish(at file: URL, wait: (TimeInterval) -> Void = Thread.sleep(forTimeInterval:)) throws {
        for delay in [0.05, 0.2] {
            do { try restore(); return }
            catch { wait(delay) }
        }
        var delay = 1.0
        while true {
            do { try restore(); return }
            catch let failure {
                do {
                    let data = try PropertyListEncoder().encode(entries)
                    try data.write(to: file, options: .atomic)
                } catch {
                    // Disk failure: retain the only copy and the exclusive lock.
                    // The parent's bounded wait still lets the menu app exit.
                    wait(delay)
                    delay = min(30, delay * 2)
                    continue
                }
                throw failure
            }
        }
    }
}
