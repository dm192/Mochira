import Foundation
#if canImport(Darwin)
import Darwin
#endif

enum AnimationMode: String, CaseIterable {
    case automatic, compensated, image, highlight

    static func saved(_ raw: String?, legacyShrink: Bool?) -> Self {
        if raw == "native" { return .automatic }
        if let raw, let mode = Self(rawValue: raw) { return mode }
        return legacyShrink == false ? .highlight : .automatic
    }

    // Inverse scaling defines the resting size of the theme. Turning off
    // click observation must not replace that theme with full-size artwork.
    func sessionMode(theme: Bool, feedback: Bool) -> Self {
        if theme && self == .compensated { return self }
        return feedback ? self : .highlight
    }

    func route(theme: Bool) -> Self {
        guard theme else { return .highlight }
        switch self {
        case .compensated, .image: return self
        case .automatic, .highlight: return .highlight
        }
    }
}

enum ScaleABI: String { case float32, float64 }

enum AnimationSupport {
    // The probe confirmed Float32 read/write on this build. Opt-in only:
    // readback alone does not qualify a system for automatic animation.
    static let compensationABI: ScaleABI? = platform == "26B123/arm64" ? .float32 : nil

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
                  [saved.last, saved.target].allSatisfy({ (0.89...1.17).contains($0 / saved.base) })
            else { throw ThemeError.invalid }
            record = saved
            base = saved.base
            try restore()
        } catch CocoaError.fileReadNoSuchFile {}
    }

    // A 90% sprite at 100/90 scale retains its normal visual size. Restore
    // the original system factor for non-theme pointers and at full press.
    func compensate(_ percent: Int, matched: Bool) throws {
        guard base == 1 else { throw ThemeError.unavailable }
        try apply(matched ? percent : 90, denominator: 90)
    }

    func apply(_ percent: Int) throws {
        try apply(percent, denominator: 100)
    }

    private func apply(_ percent: Int, denominator: Int) throws {
        guard !stopped, (90...105).contains(percent) else { throw ThemeError.unavailable }
        let live = try read()
        guard live.isFinite, live > 0 else { throw ThemeError.invalid }
        guard live == (record?.target ?? base) else {
            stopped = true
            try clear()
            throw ThemeError.unavailable
        }
        let target = percent == denominator ? base : normalize(base * Double(percent) / Double(denominator))
        guard target.isFinite, target > 0 else { throw ThemeError.invalid }
        if live == target { return }
        let next = Record(base: base, last: live, target: target)
        try PropertyListEncoder().encode(next).write(to: file, options: .atomic)
        record = next
        do {
            try write(target)
            guard try read() == target else { throw ThemeError.unavailable }
            if target == base { try clear() }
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
    case highlight = 1, image = 3, unmatched, failed, compensated, matching
}
