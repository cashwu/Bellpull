import CoreAudio
import Foundation

extension AudioDirection {
    fileprivate var selector: AudioObjectPropertySelector {
        self == .input ? kAudioHardwarePropertyDefaultInputDevice : kAudioHardwarePropertyDefaultOutputDevice
    }

    fileprivate var scope: AudioObjectPropertyScope {
        self == .input ? kAudioDevicePropertyScopeInput : kAudioDevicePropertyScopeOutput
    }
}

extension SystemActionRunner.AudioProperties {
    private static let systemID = AudioObjectID(kAudioObjectSystemObject)

    private static func address(
        _ selector: AudioObjectPropertySelector, scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal
    ) -> AudioObjectPropertyAddress {
        .init(mSelector: selector, mScope: scope, mElement: kAudioObjectPropertyElementMain)
    }

    static func systemDeviceIDs() throws -> [AudioDeviceID] {
        var property = address(kAudioHardwarePropertyDevices)
        var size: UInt32 = 0
        let failure = SystemActionFailure(String(localized: "Could not read audio devices."))
        guard AudioObjectGetPropertyDataSize(systemID, &property, 0, nil, &size) == noErr else { throw failure }
        let stride = MemoryLayout<AudioDeviceID>.stride
        guard size > 0 else { return [] }
        var ids = [AudioDeviceID](repeating: 0, count: Int(size) / stride)
        guard AudioObjectGetPropertyData(systemID, &property, 0, nil, &size, &ids) == noErr else { throw failure }
        return Array(ids.prefix(Int(size) / stride))
    }

    private func number(
        _ id: AudioObjectID, _ selector: AudioObjectPropertySelector,
        scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal
    ) -> UInt32? {
        var property = Self.address(selector, scope: scope)
        var value: UInt32 = 0
        var size = UInt32(MemoryLayout.size(ofValue: value))
        return get(id, &property, 0, nil, &size, &value) == noErr ? value : nil
    }

    private func string(_ id: AudioObjectID, _ selector: AudioObjectPropertySelector) -> String? {
        var property = Self.address(selector)
        var value: Unmanaged<CFString>?
        var size = UInt32(MemoryLayout.size(ofValue: value))
        guard get(id, &property, 0, nil, &size, &value) == noErr else { return nil }
        return value?.takeRetainedValue() as String?
    }

    private func available(_ id: AudioDeviceID, _ direction: AudioDirection) -> Bool {
        number(id, kAudioDevicePropertyDeviceIsAlive) == 1
            && number(id, kAudioDevicePropertyDeviceCanBeDefaultDevice, scope: direction.scope) == 1
    }

    @concurrent func devices(_ direction: AudioDirection) async throws -> [AudioDevice] {
        let current = number(Self.systemID, direction.selector)
        return try deviceIDs().compactMap { id in
            guard available(id, direction),
                let uid = string(id, kAudioDevicePropertyDeviceUID),
                let name = string(id, kAudioObjectPropertyName)
            else { return nil }
            let transport = number(id, kAudioDevicePropertyTransportType)
            let bluetooth = transport == kAudioDeviceTransportTypeBluetooth
                || transport == kAudioDeviceTransportTypeBluetoothLE
            return AudioDevice(uid: uid, name: name, bluetooth: bluetooth, current: id == current)
        }
    }

    /// Resolve the UID again because device IDs can change while the dialog is open.
    @concurrent func select(_ uid: String, direction: AudioDirection) async throws -> Bool {
        guard var id = try deviceIDs().first(where: { string($0, kAudioDevicePropertyDeviceUID) == uid }),
            available(id, direction)
        else { return false }
        if number(Self.systemID, direction.selector) == id { return true }
        var property = Self.address(direction.selector)
        try Task.checkCancellation()
        let status = set(Self.systemID, &property, 0, nil, UInt32(MemoryLayout<AudioDeviceID>.size), &id)
        if status == noErr {
            // HAL may acknowledge the request before the new default becomes visible.
            for attempt in 0...10 {
                if number(Self.systemID, direction.selector) == id { return true }
                if attempt < 10 { try await Task.sleep(for: .milliseconds(50)) }
            }
        }
        guard available(id, direction), string(id, kAudioDevicePropertyDeviceUID) == uid else { return false }
        throw SystemActionFailure(String(localized: "Could not switch audio devices."))
    }
}
