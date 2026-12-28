import Foundation
import Darwin

// CGS declarations in third-party headers disagree on the scalar ABI.
// Symbol presence alone cannot establish a safe calling convention.
enum NativeScale {
    static let journal = "scale-recovery.plist"

    static func connect(directory: URL, abi: ScaleABI) throws -> ScaleSession {
        let symbols = UnsafeMutableRawPointer(bitPattern: -2)
        guard let connection = dlsym(symbols, "CGSMainConnectionID"),
              let getter = dlsym(symbols, "CGSGetCursorScale"),
              let setter = dlsym(symbols, "CGSSetCursorScale") else { throw ThemeError.unavailable }
        let id = unsafeBitCast(connection, to: (@convention(c) () -> Int32).self)()
        let file = directory.appendingPathComponent(journal)
        switch abi {
        case .float32:
            typealias Get = @convention(c) (Int32, UnsafeMutablePointer<Float>) -> Int32
            typealias SetScale = @convention(c) (Int32, Float) -> Int32
            let get = unsafeBitCast(getter, to: Get.self)
            let setScale = unsafeBitCast(setter, to: SetScale.self)
            return try ScaleSession(file: file, abi: abi, read: {
                var value = Float.nan
                guard get(id, &value) == 0 else { throw ThemeError.unavailable }
                return Double(value)
            }, write: { value in
                guard setScale(id, Float(value)) == 0 else { throw ThemeError.unavailable }
            })
        case .float64:
            typealias Get = @convention(c) (Int32, UnsafeMutablePointer<Double>) -> Int32
            typealias SetScale = @convention(c) (Int32, Double) -> Int32
            let get = unsafeBitCast(getter, to: Get.self)
            let setScale = unsafeBitCast(setter, to: SetScale.self)
            return try ScaleSession(file: file, abi: abi, read: {
                var value = Double.nan
                guard get(id, &value) == 0 else { throw ThemeError.unavailable }
                return value
            }, write: { value in
                guard setScale(id, value) == 0 else { throw ThemeError.unavailable }
            })
        }
    }
}
