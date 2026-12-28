import AppKit
import Feedback
import XCTest
@testable import Mochira

final class MochiraTests: XCTestCase {
    @MainActor func testPassivePanel() async {
        _ = NSApplication.shared
        let overlay = Overlay()
        XCTAssertTrue(overlay.ignoresMouseEvents)
        XCTAssertFalse(overlay.canBecomeKey)
        XCTAssertTrue(overlay.styleMask.contains(.nonactivatingPanel))
    }

    @MainActor func testCursorPixelsAndHotspot() async throws {
        _ = NSApplication.shared
        let mask = CursorMask()
        var pulse = Pulse()
        XCTAssertEqual(advance(&pulse, 1, 0), 1)
        XCTAssertEqual(advance(&pulse, 3, 100), 1)
        XCTAssertEqual(advance(&pulse, 2, 5000), 1)
        XCTAssertEqual(pulse.scale, 0.9)
        for cursor in [NSCursor.arrow, .iBeam, .pointingHand] {
            XCTAssertTrue(mask.update(cursor))
            let padding = (mask.size.height - cursor.image.size.height) / 2
            XCTAssertEqual(mask.offset.y, cursor.hotSpot.y - cursor.image.size.height - padding)
            let image = try XCTUnwrap(mask.frame(&pulse))
            let bitmap = try XCTUnwrap(NSBitmapImageRep(data: XCTUnwrap(image.tiffRepresentation)))
            var pink = 0
            for y in 0..<bitmap.pixelsHigh {
                for x in 0..<bitmap.pixelsWide {
                    if let color = bitmap.colorAt(x: x, y: y), color.alphaComponent > 0.2,
                       color.redComponent > 0.95, color.greenComponent < 0.5 { pink += 1 }
                }
            }
            XCTAssertGreaterThan(pink, 0)
        }
        XCTAssertEqual(advance(&pulse, 0, 5010), 1)
        XCTAssertEqual(advance(&pulse, 0, 5510), 0)
    }
}
