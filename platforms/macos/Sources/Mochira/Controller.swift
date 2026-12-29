import Foundation
import Darwin

/// The legacy menu app keeps its own bundle identifier and standalone flow.
enum DesktopService {
    static let active = Bundle.main.bundleIdentifier == "io.github.dm192.Mochira.Service"
    static let community = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent("Library/Application Support/mochira/community.plist")
    static var catalog: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Application Support/io.github.dm192.Mochira/Cursors.plist")
    }

    static func migrate() {
        let store = UserDefaults.standard
        guard active, !store.bool(forKey: "migrated") else { return }
        let previous = store.persistentDomain(forName: "io.github.dm192.Mochira") ?? [:]
        // Do not reactivate an old global theme just by opening a preview.
        for key in ["size", "feedback", "intensity", "speed", "rgb", "animationMode", "shrink", "language"] {
            if let value = previous[key] { store.set(value, forKey: key) }
        }
        store.set(true, forKey: "migrated")
    }
}

final class Controller {
    typealias Object = [String: Any]
    private let queue = DispatchQueue(label: "io.github.dm192.Mochira.commands")
    private let path = FileManager.default.temporaryDirectory.appendingPathComponent("mochira-v1.sock").path
    private var source: DispatchSourceRead?
    private let lock: SessionLock

    init(handler: @escaping (String, Object) throws -> Object) throws {
        // Acquire the service lock before unlinking a stale endpoint. The
        // theme worker has a separate lock and can outlive a crashed parent.
        lock = try SessionLock(directory: DesktopService.catalog.deletingLastPathComponent()
            .appendingPathComponent("service"))
        var address = sockaddr_un()
        address.sun_family = sa_family_t(AF_UNIX)
        address.sun_len = UInt8(MemoryLayout<sockaddr_un>.size)
        let bytes = Array(path.utf8CString)
        guard bytes.count <= MemoryLayout.size(ofValue: address.sun_path) else { throw ThemeError.invalid }
        withUnsafeMutableBytes(of: &address.sun_path) { buffer in
            bytes.withUnsafeBytes { buffer.copyBytes(from: $0) }
        }
        let fd = socket(AF_UNIX, SOCK_STREAM, 0)
        guard fd >= 0 else { throw ThemeError.unavailable }
        unlink(path)
        let result = withUnsafePointer(to: &address) { ptr in
            ptr.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                bind(fd, $0, socklen_t(MemoryLayout<sockaddr_un>.size))
            }
        }
        guard result == 0, chmod(path, 0o600) == 0, listen(fd, 4) == 0 else {
            close(fd)
            throw ThemeError.unavailable
        }
        let reader = DispatchSource.makeReadSource(fileDescriptor: fd, queue: queue)
        reader.setEventHandler {
            let peer = accept(fd, nil, nil)
            guard peer >= 0 else { return }
            defer { close(peer) }
            var uid: uid_t = 0, gid: gid_t = 0
            guard getpeereid(peer, &uid, &gid) == 0, uid == getuid() else { return }
            var timeout = timeval(tv_sec: 2, tv_usec: 0)
            let length = socklen_t(MemoryLayout<timeval>.size)
            setsockopt(peer, SOL_SOCKET, SO_RCVTIMEO, &timeout, length)
            setsockopt(peer, SOL_SOCKET, SO_SNDTIMEO, &timeout, length)
            var data = Data()
            var buffer = [UInt8](repeating: 0, count: 1024)
            while data.count < 4096 {
                let count = read(peer, &buffer, buffer.count)
                guard count > 0 else { return }
                data.append(contentsOf: buffer.prefix(count))
                if data.last == 10 { break }
            }
            guard data.count <= 4096, data.last == 10,
                  let message = try? JSONSerialization.jsonObject(with: data) as? Object,
                  let id = message["id"] as? Int, let op = message["op"] as? String,
                  let args = message["args"] as? Object else { return }
            var reply: Object = ["v": 1, "id": id]
            do {
                guard message["v"] as? Int == 1 else { throw ThemeError.invalid }
                reply["result"] = try DispatchQueue.main.sync { try handler(op, args) }
            } catch { reply["error"] = String(describing: error) }
            if var encoded = try? JSONSerialization.data(withJSONObject: reply) {
                encoded.append(10)
                try? FileHandle(fileDescriptor: peer, closeOnDealloc: false).write(contentsOf: encoded)
            }
        }
        reader.setCancelHandler { close(fd) }
        source = reader
        reader.resume()
    }

    deinit {
        source?.cancel()
        unlink(path)
    }
}
