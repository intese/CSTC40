import AppKit

final class App: NSObject, NSApplicationDelegate {
    let hid = RawHID()
    lazy var via = VIA(hid: hid)
    let engine = LayerEngine()
    lazy var overlay = OverlayController(rows: via.rows, cols: via.cols)
    let defaults = UserDefaults.standard
    var statusItem: NSStatusItem!
    var statusLine: NSMenuItem!
    var alwaysItem: NSMenuItem!
    var moveItem: NSMenuItem!
    var scaleMenu: NSMenu!
    var alwaysShow = false
    var mergeable = [Bool]()
    var lastReload = Date()
    var demoLayer: Int?

    func applicationDidFinishLaunching(_ n: Notification) {
        alwaysShow = defaults.bool(forKey: "alwaysShow")
        if defaults.object(forKey: "opacity") != nil { overlay.opacity = CGFloat(defaults.double(forKey: "opacity")) }
        if let p = defaults.string(forKey: "position"), let pos = OverlayPosition(rawValue: p) { overlay.position = pos }
        if defaults.object(forKey: "scale") != nil { overlay.setScale(CGFloat(defaults.double(forKey: "scale"))) }
        if let a = defaults.array(forKey: "customOrigin") as? [Double], a.count == 2 { overlay.customOrigin = NSPoint(x: a[0], y: a[1]) }
        for a in CommandLine.arguments where a.hasPrefix("--demo=") { demoLayer = Int(a.dropFirst(7)) }
        buildMenu()

        hid.onConnect = { [weak self] in self?.connected() }
        hid.onDisconnect = { [weak self] in
            self?.setStatus("Tastatur getrennt")
            self?.overlay.setVisible(false)
        }
        via.onMatrix = { [weak self] m in self?.matrix(m) }
        hid.start()
        if hid.permissionDenied { setStatus("⚠️ Berechtigung fehlt: Eingabeüberwachung") }
        else if !hid.isConnected { setStatus("Warte auf CSTC40 …") }

        let t = Timer(timeInterval: 0.03, repeats: true) { [weak self] _ in self?.tick() }
        RunLoop.main.add(t, forMode: .common)
    }

    func connected() {
        guard via.loadKeymap() else { setStatus("⚠️ VIA-Keymap nicht lesbar"); return }
        lastReload = Date()
        // Breite Tasten: KC_NO im Basis-Layer (sonst KC_NO/KC_TRNS) direkt neben einer Taste = Fortsetzung (z. B. 2u-Leertaste)
        mergeable = (0..<(via.rows * via.cols)).map { i in
            i % via.cols > 0 && via.keymap[0][i] == 0 && via.keymap.allSatisfy { $0[i] == 0 || $0[i] == LayerEngine.transparent }
        }
        setStatus("Verbunden · VIA v\(via.protocolVersion) · \(via.layerCount) Layer")
        if CommandLine.arguments.contains("--dump") { dump(); exit(0) }
        if let d = demoLayer { engine.toggledMask = 1 << UInt32(d) }
        refresh()
    }

    func tick() {
        via.pollMatrix()
        // Keymap regelmäßig neu lesen, damit Änderungen in VIA ohne Neustart übernommen werden
        if hid.isConnected, engine.pressed.isEmpty, Date().timeIntervalSince(lastReload) > 15 { connected() }
    }

    func matrix(_ m: [UInt16]) {
        guard !via.keymap.isEmpty else { return }
        if engine.update(matrix: m, cols: via.cols, keymap: via.keymap) { refresh() }
    }

    func refresh() {
        guard !via.keymap.isEmpty else { return }
        let top = engine.topLayer
        var model = OverlayModel(title: top == engine.defaultLayer ? "Layer \(top) · Basis" : "Layer \(top)", rows: via.rows, cols: via.cols)
        let base = engine.defaultLayer
        let shift = engine.shiftHeld || CommandLine.arguments.contains("--shift")
        for i in 0..<(via.rows * via.cols) {
            var cap = Cap()
            let r = engine.resolve(i, keymap: via.keymap)
            cap.label = Keycodes.label(r.keycode, shift: shift)
            cap.dim = r.layer == base && top != base
            if let kc = engine.pressed[i] {
                cap.pressed = true
                cap.layerKey = LayerEngine.action(kc) != nil
            }
            model.caps.append(cap)
        }
        for i in stride(from: model.caps.count - 1, through: 0, by: -1) where mergeable[i] {
            model.caps[i].hidden = true
            model.caps[i - 1].span += model.caps[i].span
        }
        overlay.update(model)
        if let a = CommandLine.arguments.first(where: { $0.hasPrefix("--png=") }) { overlay.snapshot(to: String(a.dropFirst(6))); exit(0) }
        overlay.setVisible(alwaysShow || top != engine.defaultLayer || demoLayer != nil)
    }

    func dump() {
        for l in 0..<via.layerCount {
            print("Layer \(l):")
            for r in 0..<via.rows {
                print("  " + (0..<via.cols).map { c in
                    let l = Keycodes.label(via.keymap[l][r * via.cols + c])
                    return (l.main + (l.sub.isEmpty ? "" : "/" + l.sub)).padding(toLength: 8, withPad: " ", startingAt: 0)
                }.joined())
            }
        }
    }

    // MARK: Menü
    func setStatus(_ s: String) { statusLine?.title = s }

    func buildMenu() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        statusItem.button?.title = "⌨︎"
        let menu = NSMenu()
        statusLine = NSMenuItem(title: "…", action: nil, keyEquivalent: ""); statusLine.isEnabled = false
        menu.addItem(statusLine)
        menu.addItem(.separator())
        alwaysItem = NSMenuItem(title: "Immer anzeigen", action: #selector(toggleAlways), keyEquivalent: "")
        alwaysItem.state = alwaysShow ? .on : .off
        menu.addItem(alwaysItem)
        let op = NSMenuItem(title: "Deckkraft", action: nil, keyEquivalent: "")
        let opMenu = NSMenu()
        for v in [30, 50, 70, 80, 90, 100] {
            let it = NSMenuItem(title: "\(v) %", action: #selector(setOpacity(_:)), keyEquivalent: ""); it.tag = v
            it.state = abs(overlay.opacity * 100 - CGFloat(v)) < 0.5 ? .on : .off
            opMenu.addItem(it)
        }
        op.submenu = opMenu; menu.addItem(op)
        let sc = NSMenuItem(title: "Größe", action: nil, keyEquivalent: "")
        scaleMenu = NSMenu()
        for v in [60, 80, 100, 125, 150, 200] {
            let it = NSMenuItem(title: "\(v) %", action: #selector(setScale(_:)), keyEquivalent: ""); it.tag = v
            it.state = abs(overlay.scale * 100 - CGFloat(v)) < 0.5 ? .on : .off
            scaleMenu.addItem(it)
        }
        sc.submenu = scaleMenu; menu.addItem(sc)
        let po = NSMenuItem(title: "Position", action: nil, keyEquivalent: "")
        let poMenu = NSMenu()
        for p in OverlayPosition.allCases {
            poMenu.addItem(NSMenuItem(title: p.rawValue, action: #selector(setPosition(_:)), keyEquivalent: ""))
        }
        po.submenu = poMenu; menu.addItem(po)
        moveItem = NSMenuItem(title: "Overlay verschieben", action: #selector(toggleMove), keyEquivalent: "m")
        menu.addItem(moveItem)
        menu.addItem(NSMenuItem(title: "Keymap neu laden", action: #selector(reload), keyEquivalent: "r"))
        menu.addItem(.separator())
        menu.addItem(NSMenuItem(title: "Beenden", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))
        for i in menu.items where i.action != nil && i.target == nil && i.action != #selector(NSApplication.terminate(_:)) { i.target = self }
        for sub in [opMenu, poMenu, scaleMenu!] { for i in sub.items { i.target = self } }
        statusItem.menu = menu
    }

    @objc func toggleAlways() {
        alwaysShow.toggle(); alwaysItem.state = alwaysShow ? .on : .off
        defaults.set(alwaysShow, forKey: "alwaysShow"); refresh()
    }
    @objc func setOpacity(_ s: NSMenuItem) {
        overlay.opacity = CGFloat(s.tag) / 100; defaults.set(Double(s.tag) / 100, forKey: "opacity")
        for i in s.menu?.items ?? [] { i.state = i.tag == s.tag ? .on : .off }
    }
    @objc func setScale(_ s: NSMenuItem) {
        if let o = overlay.setScale(CGFloat(s.tag) / 100) { defaults.set([Double(o.x), Double(o.y)], forKey: "customOrigin") }
        defaults.set(Double(s.tag) / 100, forKey: "scale")
        for i in scaleMenu.items { i.state = i.tag == s.tag ? .on : .off }
    }
    @objc func setPosition(_ s: NSMenuItem) {
        if let p = OverlayPosition(rawValue: s.title) {
            overlay.customOrigin = nil; defaults.removeObject(forKey: "customOrigin")
            overlay.position = p; defaults.set(p.rawValue, forKey: "position")
        }
    }
    @objc func toggleMove() {
        let on = !overlay.moving
        if let o = overlay.setMoving(on) { defaults.set([Double(o.x), Double(o.y)], forKey: "customOrigin") }
        moveItem.state = on ? .on : .off
        moveItem.title = on ? "Verschieben beenden" : "Overlay verschieben"
        if !on { refresh() }
    }
    @objc func reload() { if hid.isConnected { connected() } }
}

let app = NSApplication.shared
let delegate = App()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
