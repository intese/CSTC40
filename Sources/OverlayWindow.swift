import AppKit

struct Cap {
    var label = KeyLabel(main: "")
    var pressed = false
    var layerKey = false   // gehaltene Layer-Taste
    var dim = false        // fällt auf den Basis-Layer durch
    var hidden = false     // wird von der vorherigen (breiten) Taste abgedeckt
    var span = 1
}

struct OverlayModel {
    var title = ""
    var rows = 4, cols = 12
    var caps = [Cap]()
}

final class OverlayView: NSView {
    var model = OverlayModel() { didSet { needsDisplay = true } }
    static let unit: CGFloat = 54, gap: CGFloat = 6, pad: CGFloat = 18, titleH: CGFloat = 26

    override var isFlipped: Bool { true }

    static func size(rows: Int, cols: Int) -> NSSize {
        NSSize(width: CGFloat(cols) * (unit + gap) - gap + 2 * pad,
               height: CGFloat(rows) * (unit + gap) - gap + 2 * pad + titleH)
    }

    private func draw(_ text: String, in rect: NSRect, size: CGFloat, weight: NSFont.Weight, alpha: CGFloat) {
        guard !text.isEmpty else { return }
        let p = NSMutableParagraphStyle(); p.alignment = .center; p.lineBreakMode = .byClipping
        let attrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: size, weight: weight),
            .foregroundColor: NSColor.white.withAlphaComponent(alpha),
            .paragraphStyle: p,
        ]
        let h = (text as NSString).size(withAttributes: attrs).height
        (text as NSString).draw(in: NSRect(x: rect.minX, y: rect.midY - h / 2, width: rect.width, height: h), withAttributes: attrs)
    }

    override func draw(_ dirtyRect: NSRect) {
        let u = Self.unit, g = Self.gap, pad = Self.pad
        draw(model.title, in: NSRect(x: pad, y: 8, width: bounds.width - 2 * pad, height: 20), size: 13, weight: .semibold, alpha: 0.9)
        guard model.caps.count >= model.rows * model.cols else { return }
        for r in 0..<model.rows {
            for c in 0..<model.cols {
                let cap = model.caps[r * model.cols + c]
                if cap.hidden { continue }
                let w = CGFloat(cap.span) * u + CGFloat(cap.span - 1) * g
                let rect = NSRect(x: pad + CGFloat(c) * (u + g), y: pad + Self.titleH + CGFloat(r) * (u + g), width: w, height: u)
                let fill: NSColor
                if cap.pressed { fill = (cap.layerKey ? NSColor.systemOrange : NSColor.systemBlue).withAlphaComponent(0.85) }
                else { fill = NSColor.white.withAlphaComponent(cap.dim ? 0.05 : 0.14) }
                fill.setFill()
                NSBezierPath(roundedRect: rect, xRadius: 9, yRadius: 9).fill()
                let a: CGFloat = cap.dim && !cap.pressed ? 0.4 : 1
                let main = cap.label.main
                let big = main.count <= 2
                draw(main, in: rect.insetBy(dx: 2, dy: 0).offsetBy(dx: 0, dy: cap.label.sub.isEmpty ? 0 : -4),
                     size: big ? 21 : 13, weight: .medium, alpha: a)
                draw(cap.label.sub, in: NSRect(x: rect.minX, y: rect.maxY - 17, width: rect.width, height: 12), size: 9, weight: .regular, alpha: a * 0.8)
            }
        }
    }
}

enum OverlayPosition: String, CaseIterable {
    case bottomCenter = "Unten Mitte", topCenter = "Oben Mitte", bottomLeft = "Unten links", bottomRight = "Unten rechts"
}

final class OverlayController {
    private let panel: NSPanel
    private let view = OverlayView()
    private let fx: NSVisualEffectView
    private let baseSize: NSSize
    private(set) var scale: CGFloat = 1
    private var visible = false
    private var showTimer: Timer?
    var opacity: CGFloat = 0.8 { didSet { if visible { panel.alphaValue = opacity } } }
    var position: OverlayPosition = .bottomCenter { didSet { place() } }
    /// Frei gewählte Position (überschreibt `position`, bis eine feste Position gewählt wird).
    var customOrigin: NSPoint?
    private(set) var moving = false

    /// Verschiebe-Modus: Panel bleibt sichtbar, nimmt Mausereignisse an und lässt sich per Ziehen bewegen.
    /// Beim Beenden wird die Position in `customOrigin` übernommen und zurückgegeben.
    @discardableResult
    func setMoving(_ on: Bool) -> NSPoint? {
        guard on != moving else { return nil }
        moving = on
        panel.ignoresMouseEvents = !on
        panel.isMovableByWindowBackground = on
        if on { setVisible(true, delay: 0); return nil }
        customOrigin = panel.frame.origin
        return customOrigin
    }

    init(rows: Int, cols: Int) {
        let size = OverlayView.size(rows: rows, cols: cols)
        panel = NSPanel(contentRect: NSRect(origin: .zero, size: size), styleMask: [.borderless, .nonactivatingPanel],
                        backing: .buffered, defer: false)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.level = .screenSaver
        panel.ignoresMouseEvents = true
        panel.hidesOnDeactivate = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        baseSize = size
        fx = NSVisualEffectView(frame: NSRect(origin: .zero, size: size))
        fx.material = .hudWindow
        fx.blendingMode = .behindWindow
        fx.state = .active
        fx.appearance = NSAppearance(named: .darkAqua)
        fx.wantsLayer = true
        fx.layer?.cornerRadius = 18
        fx.layer?.masksToBounds = true
        view.frame = fx.bounds
        view.autoresizingMask = [.width, .height]
        fx.addSubview(view)
        panel.contentView = fx
        panel.alphaValue = 0
    }

    func update(_ model: OverlayModel) { view.model = model }

    /// Größe ändern (1 = 100 %). Das Panel behält seine Mitte; bei freier Position wird die neue Ecke zurückgegeben.
    @discardableResult
    func setScale(_ s: CGFloat) -> NSPoint? {
        scale = s
        let old = panel.frame
        let size = NSSize(width: baseSize.width * s, height: baseSize.height * s)
        panel.setFrame(NSRect(x: old.midX - size.width / 2, y: old.midY - size.height / 2, width: size.width, height: size.height), display: true)
        fx.frame = NSRect(origin: .zero, size: size)
        view.frame = fx.bounds
        view.bounds = NSRect(origin: .zero, size: baseSize)   // Zeichnen in Basiskoordinaten, AppKit skaliert
        fx.layer?.cornerRadius = 18 * s
        view.needsDisplay = true
        guard customOrigin != nil else { place(); return nil }
        customOrigin = panel.frame.origin
        return customOrigin
    }

    /// Debug: Ansicht auf dunklem Hintergrund als PNG speichern.
    func snapshot(to path: String) {
        let size = view.bounds.size
        let img = NSImage(size: size)
        img.lockFocus()
        NSColor(white: 0.12, alpha: 1).setFill(); NSRect(origin: .zero, size: size).fill()
        view.displayIgnoringOpacity(view.bounds, in: NSGraphicsContext.current!)
        img.unlockFocus()
        if let t = img.tiffRepresentation, let rep = NSBitmapImageRep(data: t), let png = rep.representation(using: .png, properties: [:]) {
            try? png.write(to: URL(fileURLWithPath: path))
        }
    }

    /// Einblenden leicht verzögert (verhindert Flackern bei kurzen Tipp-Tastendrücken auf Layer-Tap-Tasten).
    func setVisible(_ want: Bool, delay: TimeInterval = 0.12) {
        if want {
            guard !visible, showTimer == nil else { return }
            showTimer = Timer.scheduledTimer(withTimeInterval: max(delay, 0.001), repeats: false) { [weak self] _ in
                guard let self else { return }
                self.showTimer = nil
                self.visible = true
                self.place()
                self.panel.orderFrontRegardless()
                NSAnimationContext.runAnimationGroup { $0.duration = 0.12; self.panel.animator().alphaValue = self.opacity }
            }
        } else {
            guard !moving else { return }
            showTimer?.invalidate(); showTimer = nil
            guard visible else { return }
            visible = false
            NSAnimationContext.runAnimationGroup({ $0.duration = 0.15; self.panel.animator().alphaValue = 0 },
                                                 completionHandler: { [weak self] in
                if let self, !self.visible { self.panel.orderOut(nil) }
            })
        }
    }

    private func place() {
        if let o = customOrigin, NSScreen.screens.contains(where: { $0.frame.intersects(NSRect(origin: o, size: panel.frame.size)) }) {
            panel.setFrameOrigin(o); return
        }
        let screen = NSScreen.main ?? NSScreen.screens[0]
        let f = screen.visibleFrame, s = panel.frame.size, m: CGFloat = 24
        let origin: NSPoint
        switch position {
        case .bottomCenter: origin = NSPoint(x: f.midX - s.width / 2, y: f.minY + m)
        case .topCenter: origin = NSPoint(x: f.midX - s.width / 2, y: f.maxY - s.height - m)
        case .bottomLeft: origin = NSPoint(x: f.minX + m, y: f.minY + m)
        case .bottomRight: origin = NSPoint(x: f.maxX - s.width - m, y: f.minY + m)
        }
        panel.setFrameOrigin(origin)
    }
}
