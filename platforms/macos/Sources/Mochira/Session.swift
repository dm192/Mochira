import Foundation
#if canImport(Darwin)
import Darwin
#else
import Glibc
#endif

// All state changes run on the main queue. A one-byte acknowledgement means
// the entire theme was verified. EOF on stdin asks the helper to restore.
final class ThemeSession {
    private let process = Process()
    private let input = Pipe()
    private let stopTimeout: TimeInterval
    private var ready = false
    private var stopping = false
    private var finished = false
    private var pending: UInt8?
    private var retryScheduled = false
    private var blockedSince: TimeInterval?
    private var failure: Error?
    private let completion: (Error?) -> Void

    init(points: Int, mode: AnimationMode = .highlight,
         status: @escaping (AnimationStatus) -> Void = { _ in },
         executable: URL? = Bundle.main.executableURL, arguments: [String]? = nil,
         startTimeout: TimeInterval = 10, stopTimeout: TimeInterval = 5,
         completion: @escaping (Error?) -> Void) throws {
        self.completion = completion
        self.stopTimeout = stopTimeout
        let output = Pipe()
        let fd = input.fileHandleForWriting.fileDescriptor
        let flags = fcntl(fd, F_GETFL)
        guard flags >= 0, fcntl(fd, F_SETFL, flags | O_NONBLOCK) == 0 else {
            throw ThemeError.unavailable
        }
        process.executableURL = executable
        process.arguments = arguments ?? ["--theme-session", String(points), mode.rawValue]
        process.standardInput = input
        process.standardOutput = output
        process.terminationHandler = { [weak self] child in
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                let normal = self.stopping && child.terminationStatus == 0
                self.finish(self.failure ?? (normal ? nil : ThemeError.unavailable))
            }
        }
        try process.run()
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let reader = output.fileHandleForReading
            var source = pollfd(fd: reader.fileDescriptor, events: Int16(POLLIN), revents: 0)
            // Poll periodically so a stalled helper cannot retain this worker
            // after the main queue's shutdown deadline.
            while self != nil {
                let count = poll(&source, 1, 500)
                if count == 0 || (count < 0 && errno == EINTR) { continue }
                guard count > 0, let data = try? reader.read(upToCount: 1),
                      let byte = data.first, let state = AnimationStatus(rawValue: byte) else {
                    DispatchQueue.main.async { [weak self] in
                        self?.stop(error: ThemeError.unavailable)
                    }
                    return
                }
                DispatchQueue.main.async { [weak self] in
                    guard let self, !self.stopping, !self.finished else { return }
                    self.ready = true
                    status(state)
                    self.flush()
                }
            }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + startTimeout) { [weak self] in
            guard let self, !self.ready, !self.stopping else { return }
            self.stop(error: ThemeError.timeout)
        }
    }

    func scale(_ percent: Int) {
        guard !stopping, !finished else { return }
        pending = UInt8(clamping: percent)
        if ready && !retryScheduled { flush() }
    }

    // Only the latest frame matters. If the pipe fills, retry even when
    // animation has stopped, so the final 100% frame is never lost.
    private func flush() {
        guard !stopping, !finished, var byte = pending else { return }
        if write(input.fileHandleForWriting.fileDescriptor, &byte, 1) == 1 {
            pending = nil
            blockedSince = nil
        } else if errno == EAGAIN || errno == EINTR {
            let now = ProcessInfo.processInfo.systemUptime
            if let blockedSince, now - blockedSince >= stopTimeout {
                stop(error: ThemeError.timeout)
                return
            }
            if blockedSince == nil { blockedSince = now }
            retryScheduled = true
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.016) { [weak self] in
                self?.retryScheduled = false
                self?.flush()
            }
        } else {
            stop(error: ThemeError.unavailable)
        }
    }

    func stop(error: Error? = nil) {
        guard !stopping, !finished else { return }
        stopping = true
        failure = error
        try? input.fileHandleForWriting.close()
        // Never kill a helper that still owns the only copy of the originals.
        DispatchQueue.main.asyncAfter(deadline: .now() + stopTimeout) { [weak self] in
            self?.finish(ThemeError.timeout)
        }
    }

    private func finish(_ error: Error?) {
        guard !finished else { return }
        finished = true
        completion(error)
    }
}
