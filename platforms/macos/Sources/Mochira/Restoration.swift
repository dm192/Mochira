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

// The registry can report success and still return a different image.
// Record the actual result before checking it against the requested one.
// Keeping this independent of AppKit lets tests simulate partial failures.
final class Restoration<Value> {
    private struct Entry {
        let original: Value
        var requested: Value
        var observed: Value?
    }
    private var entries: [String: Entry] = [:]
    private let read: (String) -> Value?
    private let write: (String, Value) throws -> Void
    private let matches: (Value, Value) -> Bool

    init(read: @escaping (String) -> Value?, write: @escaping (String, Value) throws -> Void,
         matches: @escaping (Value, Value) -> Bool) {
        self.read = read
        self.write = write
        self.matches = matches
    }

    var active: Bool { !entries.isEmpty }

    func install(_ name: String, original: Value, image: Value) throws {
        let previous = entries[name]
        // Don't overwrite a theme installed since the preflight snapshot.
        guard let live = read(name), matches(live, previous?.observed ?? original) else {
            throw ThemeError.registration(name)
        }
        do {
            try write(name, image)
        } catch {
            // A failed call can still leave the requested value installed.
            // Never claim an unrelated image on a failed write.
            if let current = read(name), matches(current, image) {
                entries[name] = Entry(original: previous?.original ?? original,
                                      requested: image, observed: current)
            }
            throw error
        }
        let actual = read(name)
        entries[name] = Entry(original: previous?.original ?? original, requested: image, observed: actual)
        guard let actual, matches(actual, image) else { throw ThemeError.registration(name) }
    }

    func restore() throws {
        for (name, entry) in entries {
            guard let current = read(name) else { continue }
            if matches(current, entry.original) {
                entries.removeValue(forKey: name)
                continue
            }
            if let observed = entry.observed {
                // A later external change takes precedence over our backup.
                if !matches(current, observed) {
                    entries.removeValue(forKey: name)
                    continue
                }
            } else if !matches(current, entry.requested) {
                // No reliable post-write snapshot. Keep the unresolved backup
                // and report failure instead of replacing an unknown theme.
                continue
            }
            do {
                try write(name, entry.original)
                let actual = read(name)
                if let actual { entries[name]?.observed = actual }
                guard let actual, matches(actual, entry.original) else { continue }
                entries.removeValue(forKey: name)
            } catch {
                // Continue restoring the remaining roles even if one fails.
                continue
            }
        }
        if let failed = entries.keys.sorted().first { throw ThemeError.registration(failed) }
    }
}
