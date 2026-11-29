import AppKit
import QuartzCore

struct OverlayStyle {
    var rainbow: Bool
    var trail: Bool
}

// Positions and birth times stay in screen coordinates until the final draw.
struct CaretScene {
    struct Stop { let point: CGPoint; let time: Double }
    struct Burst { let point: CGPoint; let time: Double }
    var stops: [Stop] = []
    var bursts: [Burst] = []
    var caret = CGRect.zero
    static let tailDuration = 0.24
    static let sparkDuration = 0.5

    mutating func move(_ p: CaretPosition, insertion: Bool, now: Double) {
        let next = CGRect(x: p.x, y: p.y, width: 5, height: p.height)
        let head = CGPoint(x: next.midX, y: next.midY)
        if !caret.isEmpty && caret != next {
            let previous = CGPoint(x: caret.midX, y: caret.midY)
            if hypot(previous.x - head.x, previous.y - head.y) > 350 {
                stops.removeAll()
                bursts.removeAll()
            } else {
                stops.append(Stop(point: previous, time: now))
            }
        }
        caret = next
        if insertion { bursts.append(Burst(point: head, time: now)) }
    }

    mutating func advance(_ now: Double) {
        stops.removeAll { now - $0.time >= Self.tailDuration }
        bursts.removeAll { now - $0.time >= Self.sparkDuration }
    }

    func ribbon(now: Double) -> [CGPoint] {
        let head = CGPoint(x: caret.midX, y: caret.midY)
        return stops.enumerated().map { i, stop in
            let next = i + 1 < stops.count ? stops[i + 1].point : head
            let u = min(1, max(0, (now - stop.time) / Self.tailDuration))
            return CGPoint(x: stop.point.x + (next.x - stop.point.x) * u,
                           y: stop.point.y + (next.y - stop.point.y) * u)
        } + [head]
    }

    func frame(style: OverlayStyle) -> CGRect {
        var box = caret.insetBy(dx: -8, dy: -8)
        if style.trail {
            for stop in stops {
                box = box.union(CGRect(origin: stop.point, size: .zero).insetBy(dx: -8, dy: -caret.height))
            }
        }
        for burst in bursts {
            box = box.union(CGRect(origin: burst.point, size: .zero).insetBy(dx: -90, dy: -90))
        }
        return box.integral
    }

    func draw(now: Double, style: OverlayStyle) {
        let hue = (now * 0.28).truncatingRemainder(dividingBy: 1)
        func tint(_ offset: Double) -> NSColor {
            NSColor(calibratedHue: style.rainbow ? (hue + offset).truncatingRemainder(dividingBy: 1) : 0.53,
                    saturation: 0.82, brightness: 1, alpha: 1)
        }
        if style.trail && !stops.isEmpty {
            let points = ribbon(now: now)
            let band = NSBezierPath()
            for (i, p) in points.enumerated() {
                let thickness = caret.height * (0.12 + 0.32 * CGFloat(i) / CGFloat(points.count - 1))
                let upper = CGPoint(x: p.x, y: p.y + thickness)
                if i == 0 { band.move(to: upper) } else { band.line(to: upper) }
            }
            for (i, p) in points.enumerated().reversed() {
                let thickness = caret.height * (0.12 + 0.32 * CGFloat(i) / CGFloat(points.count - 1))
                band.line(to: CGPoint(x: p.x, y: p.y - thickness))
            }
            band.close()
            tint(0.1).withAlphaComponent(0.72).setFill()
            band.fill()
        }
        for burst in bursts {
            let age = now - burst.time
            for i in 0..<8 {
                let angle = .pi * (0.09 + 0.82 * Double(i) / 7)
                let speed = Double(115 + i % 3 * 25)
                let x = burst.point.x + cos(angle) * speed * age
                let y = burst.point.y + sin(angle) * speed * age - 150 * age * age
                let fade = max(0, 1 - age / Self.sparkDuration)
                tint(Double(i) / 8).withAlphaComponent(fade).setFill()
                NSBezierPath(ovalIn: CGRect(x: x - 2, y: y - 2, width: 4, height: 4)).fill()
            }
        }
        tint(0).withAlphaComponent(0.18).setFill()
        NSBezierPath(roundedRect: caret.insetBy(dx: -3, dy: -2), xRadius: 4, yRadius: 4).fill()
        let body = NSBezierPath(roundedRect: caret, xRadius: 1.5, yRadius: 1.5)
        NSGradient(colors: [tint(0), tint(0.23), tint(0.5)])?.draw(in: body, angle: 90)
    }
}

private final class CaretView: NSView {
    var scene = CaretScene()
    var origin = CGPoint.zero
    var now = 0.0
    var style = OverlayStyle(rainbow: true, trail: true)
    override func draw(_ dirtyRect: NSRect) {
        guard let context = NSGraphicsContext.current?.cgContext else { return }
        context.clear(dirtyRect)
        context.saveGState()
        context.translateBy(x: -origin.x, y: -origin.y)
        scene.draw(now: now, style: style)
        context.restoreGState()
    }
}

final class CaretOverlay {
    private let view = CaretView()
    private let panel = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel],
                                backing: .buffered, defer: false)
    private var timer: Timer?
    var style = OverlayStyle(rainbow: true, trail: true)
    var isVisible: Bool { timer != nil }

    init() {
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.ignoresMouseEvents = true
        panel.hidesOnDeactivate = false
        panel.level = .statusBar
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.contentView = view
    }

    func show(at p: CaretPosition, insertion: Bool) {
        view.scene.move(p, insertion: insertion, now: CACurrentMediaTime())
        guard timer == nil else { return }
        tick()
        panel.orderFrontRegardless()
        let clock = Timer(timeInterval: 1 / 60, repeats: true) { [weak self] _ in self?.tick() }
        RunLoop.main.add(clock, forMode: .common)
        timer = clock
    }

    func hide() {
        guard timer != nil else { return }
        timer?.invalidate()
        timer = nil
        panel.orderOut(nil)
        view.scene = CaretScene()
    }

    private func tick() {
        view.now = CACurrentMediaTime()
        view.scene.advance(view.now)
        let box = view.scene.frame(style: style)
        if box != panel.frame { panel.setFrame(box, display: false) }
        view.origin = box.origin
        view.style = style
        view.needsDisplay = true
    }
}
