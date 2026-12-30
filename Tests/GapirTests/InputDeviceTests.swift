// SPDX-License-Identifier: GPL-3.0-or-later

import Testing

@Suite("Input device")
struct InputDeviceTests {
    private let buds = InputDevice(id: 1, isBluetooth: true, isBuiltIn: false)
    private let mac = InputDevice(id: 2, isBluetooth: false, isBuiltIn: true)
    private let usb = InputDevice(id: 3, isBluetooth: false, isBuiltIn: false)

    @Test("only a Bluetooth default is replaced, and only by the built-in microphone")
    func replacement() {
        #expect(InputDevice.replacement(for: buds, among: [buds, usb, mac]) == mac)
        #expect(InputDevice.replacement(for: buds, among: [buds, usb]) == nil)
        #expect(InputDevice.replacement(for: usb, among: [buds, usb, mac]) == nil)
        #expect(InputDevice.replacement(for: mac, among: [buds, mac]) == nil)
        #expect(InputDevice.replacement(for: nil, among: [mac]) == nil)
    }
}
