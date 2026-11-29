import XCTest
import AppKit
@testable import GlobalCaretMac

final class AnimationTests: XCTestCase {
    func testPaintedFramesDuringMovementInsertionAndRest() throws {
        let style = OverlayStyle(rainbow: false, trail: true)
        var scene = CaretScene()
        func frame(_ time: Double, _ name: String) throws -> NSBitmapImageRep {
            scene.advance(time)
            let bitmap = try XCTUnwrap(NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 180,
                pixelsHigh: 120, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true,
                isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0))
            let context = try XCTUnwrap(NSGraphicsContext(bitmapImageRep: bitmap))
            NSGraphicsContext.saveGraphicsState()
            NSGraphicsContext.current = context
            context.cgContext.clear(CGRect(x: 0, y: 0, width: 180, height: 120))
            scene.draw(now: time, style: style)
            NSGraphicsContext.restoreGraphicsState()
            if let folder = ProcessInfo.processInfo.environment["MOTION_FRAMES"] {
                let data = try XCTUnwrap(bitmap.representation(using: .png, properties: [:]))
                try data.write(to: URL(fileURLWithPath: folder).appendingPathComponent(name + ".png"))
            }
            return bitmap
        }
        func pixels(_ image: NSBitmapImageRep, inX columns: Range<Int>) -> Int {
            columns.reduce(0) { total, x in
                total + (0..<120).filter { (image.colorAt(x: x, y: $0)?.alphaComponent ?? 0) > 0.08 }.count
            }
        }
        scene.move(CaretPosition(x: 32, y: 36, height: 20), insertion: false, now: 0)
        scene.move(CaretPosition(x: 92, y: 36, height: 20), insertion: false, now: 1)
        let ribbon = try frame(1.04, "move")
        XCTAssertGreaterThan(pixels(ribbon, inX: 54..<78), 90)
        let rest = try frame(1.3, "settled")
        XCTAssertEqual(pixels(rest, inX: 54..<78), 0)
        scene.move(CaretPosition(x: 100, y: 36, height: 20), insertion: true, now: 2)
        let burst = try frame(2.2, "insert")
        XCTAssertGreaterThan(pixels(burst, inX: 115..<150), 5)
        XCTAssertEqual(pixels(try frame(2.55, "idle"), inX: 115..<150), 0)
    }
}
