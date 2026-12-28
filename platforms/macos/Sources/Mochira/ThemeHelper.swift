import AppKit

extension ThemeSession {
    static func run(points: Int) throws {
        let support = try FileManager.default.url(for: .applicationSupportDirectory,
            in: .userDomainMask, appropriateFor: nil, create: true)
        let lock = try SessionLock(directory: support.appendingPathComponent("io.github.dm192.Mochira"))
        defer { withExtendedLifetime(lock) {} }
        let theme = try CursorTheme(registry: CursorRegistry(), global: true)
        do {
            try theme.apply(CursorCatalog.load(), points: points)
            try FileHandle.standardOutput.write(contentsOf: Data([1]))
            // Read the latest scale from each batch. When the parent exits,
            // including on a crash, EOF takes the same restoration path.
            while let percent = FileHandle.standardInput.availableData.last {
                try autoreleasepool {
                    let reps = NSCursor.currentSystem?.image.representations as? [NSBitmapImageRep]
                    let image = reps?.first(where: { $0.pixelsWide == points })?.cgImage
                    try theme.scale(Int(percent), current: image)
                }
            }
        } catch {
            try restore(theme)
            throw error
        }
        try restore(theme)
    }

    private static func restore(_ theme: CursorTheme) throws {
        // A failed read after wake can be transient. Only unresolved roles
        // remain in the journal, and the lock spans every retry.
        for delay in [0.05, 0.2] {
            do { try theme.restore(); return }
            catch { Thread.sleep(forTimeInterval: delay) }
        }
        try theme.restore()
    }
}
