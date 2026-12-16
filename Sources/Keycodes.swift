import Foundation
import Carbon.HIToolbox

struct KeyLabel { var main: String; var sub: String = "" }

enum Keycodes {
    // HID-Usage (0x04...0x38, 0x64) -> macOS Virtual Keycode (ANSI)
    private static let vk: [UInt16: UInt16] = {
        var m = [UInt16: UInt16]()
        let letters: [UInt16] = [0, 11, 8, 2, 14, 3, 5, 4, 34, 38, 40, 37, 46, 45, 31, 35, 12, 15, 1, 17, 32, 9, 13, 7, 16, 6]
        for (i, v) in letters.enumerated() { m[UInt16(0x04 + i)] = v }
        let digits: [UInt16] = [18, 19, 20, 21, 23, 22, 26, 28, 25, 29]
        for (i, v) in digits.enumerated() { m[UInt16(0x1E + i)] = v }
        m[0x2D] = 27; m[0x2E] = 24; m[0x2F] = 33; m[0x30] = 30; m[0x31] = 42; m[0x32] = 42
        m[0x33] = 41; m[0x34] = 39; m[0x35] = 50; m[0x36] = 43; m[0x37] = 47; m[0x38] = 44; m[0x64] = 10
        return m
    }()

    private static let named: [UInt16: String] = {
        var m: [UInt16: String] = [
            0x28: "⏎", 0x29: "Esc", 0x2A: "⌫", 0x2B: "⇥", 0x2C: "␣", 0x39: "⇪",
            0x46: "PrtSc", 0x47: "ScrLk", 0x48: "Pause", 0x49: "Ins", 0x4A: "Home", 0x4B: "PgUp",
            0x4C: "⌦", 0x4D: "End", 0x4E: "PgDn", 0x4F: "→", 0x50: "←", 0x51: "↓", 0x52: "↑",
            0xE0: "⌃", 0xE1: "⇧", 0xE2: "⌥", 0xE3: "⌘", 0xE4: "⌃", 0xE5: "⇧", 0xE6: "⌥", 0xE7: "⌘",
            0xA8: "🔇", 0xA9: "Vol+", 0xAA: "Vol−", 0xAB: "⏭", 0xAC: "⏮", 0xAD: "⏹", 0xAE: "⏯",
            0xBD: "☀+", 0xBE: "☀−",
        ]
        for i in 0..<12 { m[UInt16(0x3A + i)] = "F\(i + 1)" }
        // Nummernblock und Lautstärke (HID-Keyboard-Page)
        m[0x53] = "⇭"; m[0x54] = "/"; m[0x55] = "*"; m[0x56] = "−"; m[0x57] = "+"; m[0x58] = "⏎"
        for i in 0..<9 { m[UInt16(0x59 + i)] = "\(i + 1)" }
        m[0x62] = "0"; m[0x63] = "."; m[0x67] = "="
        m[0x7F] = "🔇"; m[0x80] = "Vol+"; m[0x81] = "Vol−"
        return m
    }()

    /// Die CSTC40 ist eine ANSI-Tastatur (macOS-Tastaturtyp 40), unabhängig vom Typ des eingebauten Keyboards.
    private static let kbdTypeANSI: UInt32 = 40

    /// Zeichen, das die Taste im aktuell aktiven macOS-Tastaturlayout erzeugt (z. B. QWERTZ).
    static func character(forHID usage: UInt16, shift: Bool = false) -> String? {
        guard let v = vk[usage],
              let src = TISCopyCurrentKeyboardLayoutInputSource()?.takeRetainedValue(),
              let ptr = TISGetInputSourceProperty(src, kTISPropertyUnicodeKeyLayoutData) else { return nil }
        let data = Unmanaged<CFData>.fromOpaque(ptr).takeUnretainedValue()
        let layout = unsafeBitCast(CFDataGetBytePtr(data), to: UnsafePointer<UCKeyboardLayout>.self)
        var dead: UInt32 = 0
        var len = 0
        var chars = [UniChar](repeating: 0, count: 4)
        let s = UCKeyTranslate(layout, v, UInt16(kUCKeyActionDisplay), shift ? UInt32((shiftKey >> 8) & 0xFF) : 0, kbdTypeANSI,
                               OptionBits(kUCKeyTranslateNoDeadKeysBit), &dead, 4, &len, &chars)
        guard s == noErr, len > 0 else { return nil }
        let raw = String(utf16CodeUnits: chars, count: len)
        let up = raw.uppercased()
        return up.count == raw.count ? up : raw   // ß bleibt ß (nicht "SS")
    }

    private static func modSymbols(_ bits: UInt16) -> String {
        var s = ""
        if bits & 0x01 != 0 { s += "⌃" }
        if bits & 0x02 != 0 { s += "⇧" }
        if bits & 0x04 != 0 { s += "⌥" }
        if bits & 0x08 != 0 { s += "⌘" }
        return s
    }

    /// `shift`: Beschriftung der Shift-Ebene (wenn ⇧ gehalten wird).
    static func label(_ kc: UInt16, shift: Bool = false) -> KeyLabel {
        switch kc {
        case 0x0000: return KeyLabel(main: "")
        case 0x0001: return KeyLabel(main: "▽")
        case 0x0004...0x00FF:
            if let n = named[kc] { return KeyLabel(main: n) }
            if let c = character(forHID: kc, shift: shift) { return KeyLabel(main: c) }
            return KeyLabel(main: String(format: "%02X", kc))
        case 0x0100...0x1FFF:   // Modifier + Taste
            let k = label(kc & 0xFF, shift: shift)
            return KeyLabel(main: modSymbols((kc >> 8) & 0x0F) + k.main)
        case 0x2000...0x3FFF:   // Mod-Tap
            let k = label(kc & 0xFF, shift: shift)
            return KeyLabel(main: k.main, sub: modSymbols((kc >> 8) & 0x0F))
        case 0x4000...0x4FFF:   // Layer-Tap
            return KeyLabel(main: label(kc & 0xFF, shift: shift).main, sub: "L\((kc >> 8) & 0xF)")
        case 0x5200...0x521F: return KeyLabel(main: "L\(kc & 0x1F)", sub: "TO")
        case 0x5220...0x523F: return KeyLabel(main: "L\(kc & 0x1F)", sub: "MO")
        case 0x5240...0x525F: return KeyLabel(main: "L\(kc & 0x1F)", sub: "DF")
        case 0x5260...0x527F: return KeyLabel(main: "L\(kc & 0x1F)", sub: "TG")
        case 0x5280...0x529F: return KeyLabel(main: "L\(kc & 0x1F)", sub: "OSL")
        case 0x52A0...0x52BF: return KeyLabel(main: modSymbols(kc & 0x0F), sub: "OSM")
        case 0x52C0...0x52DF: return KeyLabel(main: "L\(kc & 0x1F)", sub: "TT")
        case 0x5900...0x59FF: return KeyLabel(main: "L\((kc >> 5) & 0xF)", sub: "LM")
        case 0x7700...0x777F: return KeyLabel(main: "M\(kc & 0x7F)", sub: "Makro")
        case 0x7C00...0x7C03: return KeyLabel(main: "Boot")
        case 0x7800...0x7BFF: return KeyLabel(main: "💡", sub: "Licht")
        case 0x7E00...0x7E3F: return KeyLabel(main: "KB\(kc & 0x3F)")
        case 0x7E40...0x7FFF: return KeyLabel(main: "U\(kc & 0x3F)")
        default: return KeyLabel(main: String(format: "%04X", kc))
        }
    }
}
