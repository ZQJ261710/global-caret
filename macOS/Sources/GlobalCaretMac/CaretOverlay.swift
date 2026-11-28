import AppKit

struct OverlayStyle {
    var rainbow: Bool
    var trail: Bool
}

private final class CaretView: NSView {
    var caret = CGRect.zero
    var trail = CGPoint.zero
    var phase: CGFloat = 0
    var style = OverlayStyle(rainbow: true, trail: true)

    override var isOpaque: Bool { false }

    override func draw(_ dirtyRect: NSRect) {
        guard caret.height > 0 else { return }
        let first = color(at: phase)
        let second = color(at: phase + 0.32)
        let third = color(at: phase + 0.64)

        if style.trail && hypot(trail.x - caret.midX, trail.y - caret.midY) > 2 {
            let line = NSBezierPath()
            line.move(to: trail)
            line.line(to: CGPoint(x: caret.midX, y: caret.midY))
            line.lineWidth = 2.5
            line.lineCapStyle = .round
            first.withAlphaComponent(0.45).setStroke()
            line.stroke()
        }

        let halo = NSBezierPath(roundedRect: caret.insetBy(dx: -4, dy: -3), xRadius: 5, yRadius: 5)
        first.withAlphaComponent(0.18).setFill()
        halo.fill()

        let body = NSBezierPath(roundedRect: caret, xRadius: 1.5, yRadius: 1.5)
        NSGraphicsContext.saveGraphicsState()
        body.addClip()
        let thirdHeight = caret.height / 3
        first.setFill()
        NSBezierPath(rect: CGRect(x: caret.minX, y: caret.minY + 2 * thirdHeight,
                                  width: caret.width, height: thirdHeight)).fill()
        second.setFill()
        NSBezierPath(rect: CGRect(x: caret.minX, y: caret.minY + thirdHeight,
                                  width: caret.width, height: thirdHeight)).fill()
        third.setFill()
        NSBezierPath(rect: CGRect(x: caret.minX, y: caret.minY,
                                  width: caret.width, height: thirdHeight)).fill()
        NSGraphicsContext.restoreGraphicsState()
    }

    private func color(at hue: CGFloat) -> NSColor {
        if !style.rainbow { return NSColor(calibratedRed: 0.2, green: 0.86, blue: 1, alpha: 1) }
        let normalized = hue - floor(hue)
        return NSColor(calibratedHue: normalized, saturation: 0.8, brightness: 1, alpha: 1)
    }
}

final class CaretOverlay {
    private let panel: NSPanel
    private let view = CaretView(frame: .zero)
    private var animation: Timer?
    private var target: CaretPosition?
    private var trail = CGPoint.zero
    private var lastTarget: CaretPosition?
    private let started = Date()
    var style = OverlayStyle(rainbow: true, trail: true) {
        didSet { view.style = style; view.needsDisplay = true }
    }
    var isVisible: Bool { target != nil }

    init() {
        panel = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel],
                        backing: .buffered, defer: false)
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hasShadow = false
        panel.ignoresMouseEvents = true
        panel.hidesOnDeactivate = false
        panel.level = .statusBar
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.contentView = view
        view.style = style
    }

    func show(at position: CaretPosition) {
        if let lastTarget, abs(position.x - lastTarget.x) > 250 || abs(position.y - lastTarget.y) > 120 {
            trail = CGPoint(x: position.x, y: position.y + position.height / 2)
        } else if lastTarget == nil {
            trail = CGPoint(x: position.x, y: position.y + position.height / 2)
        }
        lastTarget = position
        target = position
        if animation == nil {
            animation = Timer.scheduledTimer(withTimeInterval: 1.0 / 60.0, repeats: true) { [weak self] _ in
                self?.tick()
            }
            panel.orderFrontRegardless()
        }
        tick()
    }

    func hide() {
        target = nil
        lastTarget = nil
        animation?.invalidate()
        animation = nil
        panel.orderOut(nil)
    }

    private func tick() {
        guard let target else { return }
        let center = CGPoint(x: target.x, y: target.y + target.height / 2)
        if style.trail {
            trail.x += (center.x - trail.x) * 0.3
            trail.y += (center.y - trail.y) * 0.3
        } else { trail = center }

        let left = floor(min(target.x, trail.x) - 24)
        let bottom = floor(min(target.y, trail.y) - 24)
        let right = ceil(max(target.x + 6, trail.x) + 24)
        let top = ceil(max(target.y + target.height, trail.y) + 24)
        let frame = CGRect(x: left, y: bottom, width: right - left, height: top - bottom)
        if panel.frame != frame { panel.setFrame(frame, display: false) }
        view.caret = CGRect(x: target.x - left, y: target.y - bottom,
                            width: 5, height: target.height)
        view.trail = CGPoint(x: trail.x - left, y: trail.y - bottom)
        view.phase = CGFloat(Date().timeIntervalSince(started) * 0.12)
        view.needsDisplay = true
    }
}
