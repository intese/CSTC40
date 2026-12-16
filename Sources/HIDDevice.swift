import Foundation
import IOKit.hid

/// Öffnet das VIA-Raw-HID-Interface (Usage Page 0xFF60, Usage 0x61) der CSTC40.
final class RawHID {
    static let vendorID = 0xC005   // 49157
    static let productID = 0x586A  // 22634

    private let manager = IOHIDManagerCreate(kCFAllocatorDefault, IOOptionBits(kIOHIDOptionsTypeNone))
    private(set) var device: IOHIDDevice?
    private let inBuf = UnsafeMutablePointer<UInt8>.allocate(capacity: 64)

    var onConnect: (() -> Void)?
    var onDisconnect: (() -> Void)?
    var onReport: (([UInt8]) -> Void)?
    private(set) var openResult: IOReturn = kIOReturnSuccess
    var isConnected: Bool { device != nil }
    /// kIOReturnNotPermitted: fehlende Berechtigung "Eingabeüberwachung"
    var permissionDenied: Bool { openResult == IOReturn(bitPattern: 0xe00002e2) }

    func start() {
        let match: [String: Any] = [
            kIOHIDVendorIDKey: Self.vendorID,
            kIOHIDProductIDKey: Self.productID,
            kIOHIDPrimaryUsagePageKey: 0xFF60,
            kIOHIDPrimaryUsageKey: 0x61,
        ]
        IOHIDManagerSetDeviceMatching(manager, match as CFDictionary)
        let ctx = Unmanaged.passUnretained(self).toOpaque()
        IOHIDManagerRegisterDeviceMatchingCallback(manager, { ctx, _, _, dev in
            Unmanaged<RawHID>.fromOpaque(ctx!).takeUnretainedValue().attach(dev)
        }, ctx)
        IOHIDManagerRegisterDeviceRemovalCallback(manager, { ctx, _, _, dev in
            Unmanaged<RawHID>.fromOpaque(ctx!).takeUnretainedValue().detach(dev)
        }, ctx)
        IOHIDManagerScheduleWithRunLoop(manager, CFRunLoopGetMain(), CFRunLoopMode.commonModes.rawValue)
        openResult = IOHIDManagerOpen(manager, IOOptionBits(kIOHIDOptionsTypeNone))
    }

    private func attach(_ dev: IOHIDDevice) {
        device = dev
        let ctx = Unmanaged.passUnretained(self).toOpaque()
        IOHIDDeviceRegisterInputReportCallback(dev, inBuf, 64, { ctx, _, _, _, _, rep, len in
            let bytes = Array(UnsafeBufferPointer(start: rep, count: len))
            Unmanaged<RawHID>.fromOpaque(ctx!).takeUnretainedValue().onReport?(bytes)
        }, ctx)
        IOHIDDeviceScheduleWithRunLoop(dev, CFRunLoopGetMain(), CFRunLoopMode.commonModes.rawValue)
        onConnect?()
    }

    private func detach(_ dev: IOHIDDevice) {
        guard let d = device, d == dev else { return }
        device = nil
        onDisconnect?()
    }

    func send(_ bytes: [UInt8]) {
        guard let d = device else { return }
        var m = [UInt8](repeating: 0, count: 32)
        for (i, b) in bytes.prefix(32).enumerated() { m[i] = b }
        IOHIDDeviceSetReport(d, kIOHIDReportTypeOutput, 0, m, 32)
    }
}
