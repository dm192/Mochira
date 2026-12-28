import Foundation
#if canImport(Darwin)
import Darwin
#endif

enum AnimationMode: String, CaseIterable {
    case automatic, native, image, highlight

    static func saved(_ raw: String?, legacyShrink: Bool?) -> Self {
        if let raw, let mode = Self(rawValue: raw) { return mode }
        return legacyShrink == false ? .highlight : .automatic
    }

    // Automatic mode requires visual and input verification. Image scaling
    // can still be explicitly selected to test the bundled static cursors.
    func route(theme: Bool, native: Bool, verifiedImage: Bool) -> Self {
        if self == .highlight { return .highlight }
        if self != .image && native { return .native }
        if theme && (self == .image || verifiedImage) { return .image }
        return .highlight
    }
}

enum ScaleABI: String { case float32, float64 }

struct AnimationSupport {
    let native: ScaleABI?
    let image: Bool

    // Only add exact OS build/architecture combinations after the isolated
    // probe, visual drag tests, input comparisons and recovery checks pass.
    static let verified: [String: AnimationSupport] = [:]
    static var current: AnimationSupport {
        verified[platform] ?? AnimationSupport(native: nil, image: false)
    }
    static var platform: String {
        #if arch(arm64)
        let arch = "arm64"
        #elseif arch(x86_64)
        let arch = "x86_64"
        #else
        let arch = "unsupported"
        #endif
        // ProcessInfo's human-readable version string varies by language.
        #if canImport(Darwin)
        var buffer = [CChar](repeating: 0, count: 128)
        var length = buffer.count
        guard sysctlbyname("kern.osversion", &buffer, &length, nil, 0) == 0,
              length > 1, length <= buffer.count, buffer[length - 1] == 0 else { return "unknown" }
        return String(cString: buffer) + "/" + arch
        #else
        return "unsupported"
        #endif
    }
}

// All scalar writes happen in the helper. Keep the last and attempted
// values so an interrupted write can be recovered without claiming a later
// accessibility change by the user.
final class ScaleSession {
    struct Record: Codable {
        let base: Double
        let last: Double
        let target: Double
    }
    private let file: URL
    private let read: () throws -> Double
    private let write: (Double) throws -> Void
    private let normalize: (Double) -> Double
    private var record: Record?
    private(set) var base: Double
    private(set) var stopped = false

    init(file: URL, abi: ScaleABI, read: @escaping () throws -> Double,
         write: @escaping (Double) throws -> Void) throws {
        self.file = file
        self.read = read
        self.write = write
        normalize = { abi == .float32 ? Double(Float($0)) : $0 }
        base = try read()
        guard base.isFinite, base > 0 else { throw ThemeError.invalid }
        do {
            let saved = try PropertyListDecoder().decode(Record.self, from: Data(contentsOf: file))
            guard [saved.base, saved.last, saved.target].allSatisfy({ $0.isFinite && $0 > 0 }),
                  [saved.last, saved.target].allSatisfy({ (0.89...1.06).contains($0 / saved.base) })
            else { throw ThemeError.invalid }
            record = saved
            base = saved.base
            try restore()
        } catch CocoaError.fileReadNoSuchFile {}
    }

    func apply(_ percent: Int) throws {
        guard !stopped, (90...105).contains(percent) else { throw ThemeError.unavailable }
        let live = try read()
        guard live.isFinite, live > 0 else { throw ThemeError.invalid }
        guard live == (record?.target ?? base) else {
            stopped = true
            try clear()
            throw ThemeError.unavailable
        }
        let target = percent == 100 ? base : normalize(base * Double(percent) / 100)
        guard target.isFinite, target > 0 else { throw ThemeError.invalid }
        if live == target { return }
        let next = Record(base: base, last: live, target: target)
        try PropertyListEncoder().encode(next).write(to: file, options: .atomic)
        record = next
        do {
            try write(target)
            guard try read() == target else { throw ThemeError.unavailable }
            if percent == 100 { try clear() }
        } catch {
            stopped = true
            try restore()
            throw error
        }
    }

    func restore() throws {
        guard let record else { return }
        let live = try read()
        guard live.isFinite, live > 0 else { throw ThemeError.invalid }
        if live != record.base {
            guard live == record.last || live == record.target else {
                stopped = true
                try clear()
                throw ThemeError.unavailable
            }
            try write(record.base)
            guard try read() == record.base else { throw ThemeError.unavailable }
        }
        try clear()
    }

    private func clear() throws {
        if record != nil { try FileManager.default.removeItem(at: file) }
        record = nil
    }
}

// Single-byte helper responses. The first response doubles as the ready
// signal. Later messages are sent only when the effective path changes.
enum AnimationStatus: UInt8 {
    case highlight = 1, native, image, unmatched, failed
}
