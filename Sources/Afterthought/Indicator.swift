import AppKit

/// Small floating pill with bouncing bars at the bottom of the screen while Afterthought listens.
final class Indicator {
    private let panel: NSPanel
    private let bars: [CALayer]

    init() {
        let size = NSSize(width: 64, height: 28)
        panel = NSPanel(contentRect: NSRect(origin: .zero, size: size),
                        styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.level = .statusBar
        panel.ignoresMouseEvents = true // never steals focus or clicks from the field you're typing in
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]

        let view = NSView(frame: NSRect(origin: .zero, size: size))
        view.wantsLayer = true
        view.layer?.backgroundColor = NSColor.black.withAlphaComponent(0.8).cgColor
        view.layer?.cornerRadius = size.height / 2
        panel.contentView = view

        bars = (0..<5).map { i in
            let bar = CALayer()
            bar.backgroundColor = NSColor.systemRed.cgColor
            bar.cornerRadius = 1.5
            bar.frame = CGRect(x: 18.5 + CGFloat(i) * 6, y: 7, width: 3, height: 14)
            view.layer?.addSublayer(bar)
            return bar
        }
    }

    func show() {
        if let frame = NSScreen.main?.visibleFrame {
            panel.setFrameOrigin(NSPoint(x: frame.midX - panel.frame.width / 2, y: frame.minY + 40))
        }
        for (i, bar) in bars.enumerated() {
            let bounce = CABasicAnimation(keyPath: "transform.scale.y")
            bounce.fromValue = 0.3
            bounce.toValue = 1.0
            bounce.duration = 0.35
            bounce.autoreverses = true
            bounce.repeatCount = .infinity
            bounce.beginTime = CACurrentMediaTime() + Double(i) * 0.07 // staggered, looks like a waveform
            bounce.fillMode = .backwards
            bar.add(bounce, forKey: "bounce")
        }
        panel.orderFrontRegardless()
    }

    func hide() {
        panel.orderOut(nil)
        bars.forEach { $0.removeAllAnimations() }
    }
}
