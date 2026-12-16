import Foundation

/// Minimaler VIA-Client (Protokoll v9): Keymap lesen, Switch-Matrix pollen.
final class VIA {
    let hid: RawHID
    /// Matrix der CSTC40 (aus dem Keymap-Dump ermittelt: 4 Reihen x 12 Spalten).
    let rows = 4, cols = 12
    private(set) var protocolVersion = 0
    private(set) var layerCount = 0
    private(set) var keymap: [[UInt16]] = []   // [Layer][row * cols + col]
    private(set) var busy = false

    var onMatrix: (([UInt16]) -> Void)?

    private var waiting: UInt8?
    private var response: [UInt8]?

    init(hid: RawHID) {
        self.hid = hid
        hid.onReport = { [weak self] r in self?.handle(r) }
    }

    private func handle(_ r: [UInt8]) {
        guard r.count >= 2 else { return }
        if let w = waiting, r[0] == w { response = r; return }
        if r[0] == 0x02, r[1] == 0x03, r.count >= 2 + rows * 2 {
            var m = [UInt16](repeating: 0, count: rows)
            for row in 0..<rows {   // Big-Endian pro Zeile, Bit c = Spalte c
                m[row] = UInt16(r[2 + row * 2]) << 8 | UInt16(r[3 + row * 2])
            }
            onMatrix?(m)
        }
    }

    private func request(_ bytes: [UInt8], timeout: TimeInterval = 0.5) -> [UInt8]? {
        waiting = bytes[0]; response = nil
        hid.send(bytes)
        let end = Date().addingTimeInterval(timeout)
        while response == nil && Date() < end {
            RunLoop.main.run(mode: .default, before: Date().addingTimeInterval(0.005))
        }
        waiting = nil
        return response
    }

    /// Liest Protokollversion, Layer-Anzahl und die komplette Keymap (blockiert kurz, ~50 ms).
    @discardableResult
    func loadKeymap() -> Bool {
        busy = true; defer { busy = false }
        guard let p = request([0x01]), p.count > 2 else { return false }
        protocolVersion = Int(p[1]) << 8 | Int(p[2])
        guard let l = request([0x11]), l.count > 1, l[1] > 0 else { return false }
        layerCount = Int(l[1])
        let keysPerLayer = rows * cols
        let total = layerCount * keysPerLayer * 2
        var data = [UInt8]()
        var off = 0
        while off < total {
            let n = min(28, total - off)
            guard let r = request([0x12, UInt8(off >> 8), UInt8(off & 0xFF), UInt8(n)]), r.count >= 4 + n else { return false }
            data += r[4..<(4 + n)]
            off += n
        }
        var map = [[UInt16]]()
        for layer in 0..<layerCount {
            var keys = [UInt16]()
            for k in 0..<keysPerLayer {
                let i = (layer * keysPerLayer + k) * 2
                keys.append(UInt16(data[i]) << 8 | UInt16(data[i + 1]))
            }
            map.append(keys)
        }
        keymap = map
        return true
    }

    func pollMatrix() {
        guard !busy, hid.isConnected else { return }
        hid.send([0x02, 0x03])
    }
}
