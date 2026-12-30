import AppKit

extension ThemeSession {
    static func run(points: Int, mode: AnimationMode) throws {
        let directory = try SessionLock.supportDirectory()
        let lock = try SessionLock(directory: directory)
        let file = directory.appendingPathComponent("recovery-v1.plist")
        defer { withExtendedLifetime(lock) {} }
        let theme = points > 0 ? try CursorTheme(registry: CursorRegistry(), global: true) : nil
        try theme?.recover(at: file)

        var scale: ScaleSession?
        var route = mode.route(theme: theme != nil)
        let requestedCompensation = route == .compensated
        let pending = directory.appendingPathComponent(NativeScale.journal)
        if FileManager.default.fileExists(atPath: pending.path) {
            guard let abi = AnimationSupport.compensationABI else { throw ThemeError.unavailable }
            scale = try NativeScale.connect(directory: directory, abi: abi)
        }
        if requestedCompensation {
            if scale == nil, let abi = AnimationSupport.compensationABI {
                scale = try? NativeScale.connect(directory: directory, abi: abi)
            }
            if scale?.base != 1 { route = .highlight }
        }

        var last: AnimationStatus?
        func report(_ status: AnimationStatus) throws {
            guard status != last else { return }
            try FileHandle.standardOutput.write(contentsOf: Data([status.rawValue]))
            last = status
        }

        do {
            if let theme {
                let catalog = DesktopService.active
                    ? try PropertyListDecoder().decode(CursorCatalog.self, from: Data(contentsOf: UserDefaults.standard.bool(forKey: "communityCatalog") ? DesktopService.community : DesktopService.catalog))
                    : try CursorCatalog.load()
                try theme.apply(catalog, points: points, compensated: route == .compensated)
            }
            switch route {
            case .compensated:
                guard let scale, let theme else { throw ThemeError.unavailable }
                try runCompensation(theme: theme, scale: scale, report: report)
            case .image: try report(.image)
            case .highlight: try report(requestedCompensation ? .failed : .highlight)
            case .automatic: throw ThemeError.invalid
            }
            // EOF on a parent crash takes the normal restoration path.
            while route != .compensated, let percent = FileHandle.standardInput.availableData.last {
                try autoreleasepool {
                    switch route {
                    case .image:
                        guard let theme else { return }
                        // The neutral frame releases all pressed roles. Keep
                        // the last mismatch visible until a cursor matches.
                        if percent == 100 {
                            _ = try theme.scale(100, current: [], hot: .zero)
                            return
                        }
                        let cursor = NSCursor.currentSystem
                        let reps = cursor?.image.representations.compactMap {
                            rep -> CGImage? in
                            guard let bitmap = rep as? NSBitmapImageRep,
                                  (bitmap.value(forProperty: .frameCount) as? Int ?? 1) == 1
                            else { return nil }
                            return bitmap.cgImage
                        } ?? []
                        let matched = try theme.scale(Int(percent), current: reps, hot: cursor?.hotSpot ?? .zero)
                        try report(matched ? .image : .unmatched)
                    case .highlight, .automatic, .compensated: break
                    }
                }
            }
        } catch {
            let cleanup = Result { try scale?.restore() }
            try theme?.finish(at: file)
            _ = try cleanup.get()
            throw error
        }
        let cleanup = Result { try scale?.restore() }
        try theme?.finish(at: file)
        _ = try cleanup.get()
    }

    // Input arrives only during a click. Poll while idle as well, so leaving a
    // themed cursor for an app-drawn one releases the system-wide multiplier.
    private static func runCompensation(theme: CursorTheme, scale: ScaleSession,
                                        report: (AnimationStatus) throws -> Void) throws {
        var input = pollfd(fd: STDIN_FILENO, events: Int16(POLLIN), revents: 0)
        var percent = 100
        let warmUntil = ProcessInfo.processInfo.systemUptime + 1
        while true {
            let state = autoreleasepool { theme.classify(NSCursor.currentSystem) }
            // A stale or unknown image immediately releases the multiplier.
            // The reader stays live, including while feedback is switched off.
            try scale.compensate(percent, matched: state == .compensated)
            let warming = ProcessInfo.processInfo.systemUptime < warmUntil && state != .compensated
            try report(warming ? .matching : state)
            let count = poll(&input, 1, warming ? 10 : 40)
            if count == 0 || (count < 0 && errno == EINTR) { continue }
            guard count > 0 else { throw ThemeError.unavailable }
            guard let latest = FileHandle.standardInput.availableData.last else { return }
            percent = Int(latest)
        }
    }
}
