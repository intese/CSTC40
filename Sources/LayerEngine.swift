import Foundation

enum LayerAction { case momentary(Int), toggle(Int), to(Int), setDefault(Int) }

/// Bildet die QMK-Layerlogik nach (VIA liefert keinen "aktiven Layer"-Wert).
final class LayerEngine {
    static let transparent: UInt16 = 0x0001

    var defaultLayer = 0
    var toggledMask: UInt32 = 0
    /// gedrückte Tasten (Index = row*cols+col) -> Keycode zum Zeitpunkt des Drückens
    private(set) var pressed: [Int: UInt16] = [:]

    static func action(_ kc: UInt16) -> LayerAction? {
        switch kc {
        case 0x4000...0x4FFF: return .momentary(Int((kc >> 8) & 0xF))   // LT
        case 0x5200...0x521F: return .to(Int(kc & 0x1F))                // TO
        case 0x5220...0x523F: return .momentary(Int(kc & 0x1F))         // MO
        case 0x5240...0x525F: return .setDefault(Int(kc & 0x1F))        // DF
        case 0x5260...0x527F: return .toggle(Int(kc & 0x1F))            // TG
        case 0x5280...0x529F: return .momentary(Int(kc & 0x1F))         // OSL (solange gehalten)
        case 0x52C0...0x52DF: return .momentary(Int(kc & 0x1F))         // TT (Halten)
        case 0x5900...0x59FF: return .momentary(Int((kc >> 5) & 0xF))   // LM
        default: return nil
        }
    }

    var momentaryMask: UInt32 {
        var m: UInt32 = 0
        for kc in pressed.values { if case .momentary(let n)? = Self.action(kc) { m |= 1 << UInt32(n) } }
        return m
    }
    /// true, solange eine Shift-Taste (links/rechts) gehalten wird.
    var shiftHeld: Bool { pressed.values.contains { $0 == 0xE1 || $0 == 0xE5 } }
    var activeMask: UInt32 { (1 << UInt32(defaultLayer)) | toggledMask | momentaryMask }
    var topLayer: Int { 31 - activeMask.leadingZeroBitCount }

    /// Aktualisiert den Zustand aus der Matrix. Gibt true zurück, wenn sich etwas geändert hat.
    @discardableResult
    func update(matrix: [UInt16], cols: Int, keymap: [[UInt16]]) -> Bool {
        var now = Set<Int>()
        for (row, bits) in matrix.enumerated() {
            for c in 0..<cols where bits & (1 << UInt16(c)) != 0 { now.insert(row * cols + c) }
        }
        let before = (activeMask, Set(pressed.keys))
        for idx in pressed.keys where !now.contains(idx) { pressed[idx] = nil }
        for idx in now.sorted() where pressed[idx] == nil {
            let kc = resolve(idx, keymap: keymap).keycode
            pressed[idx] = kc
            switch Self.action(kc) {
            case .toggle(let n)?: toggledMask ^= 1 << UInt32(n)
            case .to(let n)?: toggledMask = n == 0 ? 0 : 1 << UInt32(n)
            case .setDefault(let n)?: defaultLayer = n
            default: break
            }
        }
        return before.0 != activeMask || before.1 != Set(pressed.keys)
    }

    /// Wirksamer Keycode einer Taste (KC_TRNS fällt auf tiefere aktive Layer durch).
    func resolve(_ idx: Int, keymap: [[UInt16]]) -> (keycode: UInt16, layer: Int) {
        let mask = activeMask
        for l in stride(from: min(31, keymap.count - 1), through: 0, by: -1) where mask & (1 << UInt32(l)) != 0 {
            let kc = keymap[l][idx]
            if kc != Self.transparent { return (kc, l) }
        }
        return (0, 0)
    }
}
