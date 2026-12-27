import AppKit

// The helper owns the originals in memory. EOF also arrives when the menu app
// crashes, so restoration does not depend on applicationShouldTerminate running.
final class ThemeSession {
    private let process = Process()
    private let input = Pipe()
    private let output = Pipe()
    private var lastScale = 100

    init(points: Int) throws {
        process.executableURL = Bundle.main.executableURL
        process.arguments = ["--theme-session", String(points)]
        process.standardInput = input
        process.standardOutput = output
        try process.run()
        let response = output.fileHandleForReading.availableData
        guard response == Data([1]) else {
            throw ThemeError.registration(String(decoding: response, as: UTF8.self))
        }
    }

    func scale(_ percent: Int) {
        guard lastScale != percent || percent != 100 else { return }
        lastScale = percent
        try? input.fileHandleForWriting.write(contentsOf: Data([UInt8(percent)]))
    }

    func stop() throws {
        try input.fileHandleForWriting.close()
        process.waitUntilExit()
        guard process.terminationStatus == 0 else { throw ThemeError.unavailable }
    }

    static func run(points: Int) throws {
        let theme = try CursorTheme(registry: CursorRegistry(), global: true)
        try theme.apply(CursorCatalog.load(), points: points)
        do {
            try FileHandle.standardOutput.write(contentsOf: Data([1]))
            while let percent = FileHandle.standardInput.availableData.last {
                try autoreleasepool {
                    let reps = NSCursor.currentSystem?.image.representations as? [NSBitmapImageRep]
                    let image = reps?.first(where: { $0.pixelsWide == points })?.cgImage
                    try theme.scale(Int(percent), current: image)
                }
            }
        } catch {
            try theme.restore()
            throw error
        }
        try theme.restore()
    }
}
