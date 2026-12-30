// SPDX-License-Identifier: GPL-3.0-or-later

import CoreAudio
import Foundation

/// An audio input as Core Audio describes it.
struct InputDevice: Equatable, Sendable {
    var id: AudioObjectID
    var isBluetooth: Bool
    var isBuiltIn: Bool

    /// The device to record from directly, or nil to use the system's default input.
    ///
    /// Opening the microphone of Bluetooth headphones switches them from music to call quality,
    /// for everything that is playing. The Mac's own microphone leaves them alone.
    static func replacement(for current: InputDevice?, among devices: [InputDevice]) -> InputDevice? {
        guard let current, current.isBluetooth else { return nil }
        return devices.first(where: \.isBuiltIn)
    }

    static var systemDefault: InputDevice? {
        let id: AudioObjectID = value(of: kAudioHardwarePropertyDefaultInputDevice, on: system) ?? 0
        return id == 0 ? nil : InputDevice(id)
    }

    static var all: [InputDevice] {
        var address = globalAddress(kAudioHardwarePropertyDevices)
        var size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(system, &address, 0, nil, &size) == noErr else { return [] }
        var ids = [AudioObjectID](repeating: 0, count: Int(size) / MemoryLayout<AudioObjectID>.size)
        guard AudioObjectGetPropertyData(system, &address, 0, nil, &size, &ids) == noErr else { return [] }
        return ids.filter(hasInput).map(InputDevice.init)
    }

    /// The format its input delivers.
    var streamDescription: AudioStreamBasicDescription? {
        Self.value(of: kAudioDevicePropertyStreamFormat, on: id, scope: kAudioObjectPropertyScopeInput)
    }

    init(id: AudioObjectID, isBluetooth: Bool, isBuiltIn: Bool) {
        self.id = id
        self.isBluetooth = isBluetooth
        self.isBuiltIn = isBuiltIn
    }

    private init(_ id: AudioObjectID) {
        let transport: UInt32 = Self.value(of: kAudioDevicePropertyTransportType, on: id) ?? 0
        self.init(
            id: id,
            isBluetooth: transport == kAudioDeviceTransportTypeBluetooth || transport == kAudioDeviceTransportTypeBluetoothLE,
            isBuiltIn: transport == kAudioDeviceTransportTypeBuiltIn
        )
    }

    // MARK: Core Audio properties

    static let system = AudioObjectID(kAudioObjectSystemObject)

    static func globalAddress(_ selector: AudioObjectPropertySelector) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(
            mSelector: selector, mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
    }

    private static func hasInput(_ id: AudioObjectID) -> Bool {
        var address = globalAddress(kAudioDevicePropertyStreams)
        address.mScope = kAudioObjectPropertyScopeInput
        var size: UInt32 = 0
        return AudioObjectGetPropertyDataSize(id, &address, 0, nil, &size) == noErr && size > 0
    }

    private static func value<T: BitwiseCopyable>(
        of selector: AudioObjectPropertySelector, on id: AudioObjectID,
        scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal
    ) -> T? {
        var address = globalAddress(selector)
        address.mScope = scope
        var size = UInt32(MemoryLayout<T>.size)
        return withUnsafeTemporaryAllocation(of: T.self, capacity: 1) { memory in
            guard let base = memory.baseAddress,
                  AudioObjectGetPropertyData(id, &address, 0, nil, &size, base) == noErr,
                  size == UInt32(MemoryLayout<T>.size) else { return nil }
            return base.pointee
        }
    }
}
