import AppKit

extension ThemeSession {
    static func run(points: Int) throws {
        let support = try FileManager.default.url(for: .applicationSupportDirectory,
            in: .userDomainMask, appropriateFor: nil, create: true)
        let directory = support.appendingPathComponent("io.github.dm192.Mochira")
        let lock = try SessionLock(directory: directory)
        let file = directory.appendingPathComponent("recovery-v1.plist")
        defer { withExtendedLifetime(lock) {} }
        let theme = try CursorTheme(registry: CursorRegistry(), global: true)
        // Keep recovery outside the new session's cleanup handler. A decode
        // failure must leave the old journal untouched.
        try theme.recover(at: file)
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
            try theme.finish(at: file)
            throw error
        }
        try theme.finish(at: file)
    }
}
