import AppKit

extension ThemeSession {
    static func run(points: Int, mode: AnimationMode) throws {
        let directory = try SessionLock.supportDirectory()
        let lock = try SessionLock(directory: directory)
        let file = directory.appendingPathComponent("recovery-v1.plist")
        defer { withExtendedLifetime(lock) {} }
        let theme = points > 0 ? try CursorTheme(registry: CursorRegistry(), global: true) : nil
        try theme?.recover(at: file)

        let capabilities = AnimationSupport.current
        var native: ScaleSession?
        var route = mode.route(theme: theme != nil, native: capabilities.native != nil,
                               verifiedImage: capabilities.image)
        let requestedNative = route == .native
        // Recover a previous interrupted write even after a mode change.
        // Never guess the ABI if a system update invalidated verification.
        let pending = directory.appendingPathComponent(NativeScale.journal)
        if FileManager.default.fileExists(atPath: pending.path) {
            guard let abi = capabilities.native else { throw ThemeError.unavailable }
            native = try NativeScale.connect(directory: directory, abi: abi)
        } else if route == .native, let abi = capabilities.native {
            native = try? NativeScale.connect(directory: directory, abi: abi)
            if native == nil {
                route = mode.route(theme: theme != nil, native: false, verifiedImage: capabilities.image)
            }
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
                try theme.apply(catalog, points: points)
            }
            switch route {
            case .native: try report(.native)
            case .image: try report(.image)
            case .highlight: try report(requestedNative ? .failed : .highlight)
            case .automatic: throw ThemeError.invalid
            }
            // EOF on a parent crash takes the normal restoration path.
            while let percent = FileHandle.standardInput.availableData.last {
                try autoreleasepool {
                    switch route {
                    case .native:
                        do { try native?.apply(Int(percent)) }
                        catch {
                            // Never layer another scaling method over a failed
                            // write or fight the user's new accessibility size.
                            try native?.restore()
                            route = .highlight
                            try report(.failed)
                        }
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
                    case .highlight, .automatic: break
                    }
                }
            }
        } catch {
            let cleanup = Result { try native?.restore() }
            try theme?.finish(at: file)
            _ = try cleanup.get()
            throw error
        }
        let cleanup = Result { try native?.restore() }
        try theme?.finish(at: file)
        _ = try cleanup.get()
    }
}
