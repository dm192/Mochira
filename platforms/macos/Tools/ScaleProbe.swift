import AppKit

// Standalone lab tool. Never link this opt-in path into the menu app.
@main struct ScaleProbe {
    @MainActor static func main() throws {
        let args = CommandLine.arguments
        guard args.count == 4, args[1] == "--isolated", args[2] == "--confirmed-abi",
              let abi = ScaleABI(rawValue: args[3]) else {
            print("Requires --isolated --confirmed-abi <float32|float64> after independent ABI verification")
            exit(2)
        }
        _ = NSApplication.shared
        let directory = try SessionLock.supportDirectory()
        let lock = try SessionLock(directory: directory)
        defer { withExtendedLifetime(lock) {} }
        let scale = try NativeScale.connect(directory: directory, abi: abi)
        print(AnimationSupport.platform, abi.rawValue, "baseline", scale.base)
        do {
            for percent in [100, 95, 90, 100] {
                try scale.apply(percent)
                print("Readback passed at \(percent)%. Check visible bounds and hotspot separately.")
                Thread.sleep(forTimeInterval: 1.5)
            }
        } catch {
            try scale.restore()
            throw error
        }
        try scale.restore()
    }
}
