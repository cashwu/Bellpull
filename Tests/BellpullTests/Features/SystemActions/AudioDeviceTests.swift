import AppKit
import Carbon.HIToolbox
import CoreAudio
import Foundation
import Synchronization
import Testing

@testable import Bellpull

extension SystemActionsSuite {
    @Suite @MainActor
    struct AudioDeviceTests {
        // E1, E3, E4
        @Test func onlyBluetoothReturnsOfflineAndReconnectingRestoresOneSelectableRow() throws {
            let scratch = try ScratchDefaults()
            let usb = AudioDevice(uid: "usb", name: "USB", bluetooth: false, current: false)
            let headset = AudioDevice(uid: "bt", name: "Buds", bluetooth: true, current: true)
            func open(_ devices: [AudioDevice], _ direction: AudioDirection = .output) -> AudioDevicePicker {
                AudioDevicePicker(devices: devices, direction: direction, defaults: scratch.defaults)
            }
            let first = open([usb, headset])
            #expect(first.choice == 1)
            #expect(open([], .input).offline.isEmpty)
            let disconnected = open([usb])
            #expect(disconnected.offline == ["Buds"])
            disconnected.pick(1)
            #expect(disconnected.choice == 0)
            #expect(open([]).offline == ["Buds"])
            let renamed = AudioDevice(uid: "bt", name: "Pods", bluetooth: true, current: false)
            let reconnected = open([usb, renamed])
            #expect(reconnected.offline.isEmpty)
            reconnected.pick(1)
            #expect(reconnected.choice == 1)
            #expect(open([]).offline == ["Pods"])
        }

        // E2
        @Test(arguments: [AudioDirection.input, .output])
        func choosingTheHeadsetWritesOnlyTheRequestedDefault(_ direction: AudioDirection) async throws {
            let hardware = FakeAudioDevices()
            let scratch = try ScratchDefaults()
            try await AudioDevicePicker.run(direction, defaults: scratch.defaults, audio: hardware.audio) {
                #expect($0.devices.map(\.uid) == [direction == .input ? "mic" : "speaker", "buds"])
                #expect($0.devices.map(\.current) == [true, false])
                $0.pick(1)
                return true
            } disconnected: { Issue.record("Unexpected disconnect") }
            let selector = direction == .input
                ? kAudioHardwarePropertyDefaultInputDevice : kAudioHardwarePropertyDefaultOutputDevice
            #expect(hardware.state.writes == [selector])
            #expect(hardware.state.selected == 4)
        }

        // E3, E4
        @Test func disappearingHeadsetRefreshesBeforeCancelWithoutSwitching() async throws {
            let hardware = FakeAudioDevices()
            let scratch = try ScratchDefaults()
            var notices = 0
            var opens = 0
            try await AudioDevicePicker.run(.output, defaults: scratch.defaults, audio: hardware.audio) {
                opens += 1
                if opens == 1 {
                    $0.pick(1)
                    hardware.update { $0.connected = false }
                    return true
                }
                #expect($0.offline == ["Buds"])
                #expect($0.devices.map(\.uid) == ["speaker"])
                return false
            } disconnected: { notices += 1 }
            #expect(opens == 2)
            #expect(notices == 1)
            #expect(hardware.state.writes.isEmpty)
        }

        // E1, E2, E5. Send keys only to the unpresented panel.
        @Test(arguments: ["switch", "cancel", "offline", "current"])
        func deviceDialogUsesTheLiveDefaultAndOnlyConfirmsOnlineRows(scenario: String) async throws {
            let hardware = FakeAudioDevices()
            let scratch = try ScratchDefaults()
            let offline = scenario == "offline"
            if offline {
                try await AudioDevicePicker.run(.output, defaults: scratch.defaults, audio: hardware.audio) {
                    _ in false
                } disconnected: { Issue.record("Unexpected disconnect") }
                hardware.update { $0.empty = true }
            }
            let current = scenario == "current"
            if current { hardware.update { $0.selected = 4 } }
            let keys = [current ? kVK_UpArrow : kVK_DownArrow, scenario == "cancel" ? kVK_Escape : kVK_Return]
            let events = try keys.map { key in
                try #require(NSEvent.keyEvent(
                    with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: 0,
                    context: nil, characters: "", charactersIgnoringModifiers: "", isARepeat: false,
                    keyCode: UInt16(key)))
            }
            let dialogs = DialogController(
                settings: AppSettings(defaults: scratch.defaults, domain: scratch.name),
                onPresentationChanged: { _ in },
                orderPanel: { panel in events.forEach { panel.sendEvent($0) } })
            var opened = 0
            try await AudioDevicePicker.run(.output, defaults: scratch.defaults, audio: hardware.audio) { picker in
                opened += 1
                if offline {
                    #expect(picker.devices.isEmpty)
                    #expect(picker.offline == ["Buds"])
                } else {
                    #expect(picker.devices.map(\.current) == [!current, current])
                    #expect(picker.choice == (current ? 1 : 0))
                }
                let confirmed = await dialogs.pickAudioDevice(
                    picker, action: SystemActionCatalog.action(id: .selectAudioOutput))
                #expect(confirmed == (scenario == "switch" || current))
                return confirmed
            } disconnected: { Issue.record("Unexpected disconnect") }
            #expect(opened == 1)
            #expect(hardware.state.writes.count == (scenario == "switch" || current ? 1 : 0))
            #expect(hardware.state.selected == (current ? 3 : scenario == "switch" ? 4 : 0))
        }

        // E2
        @Test func cancelAfterMovingSelectionLeavesTheDefaultAlone() async throws {
            let hardware = FakeAudioDevices()
            let scratch = try ScratchDefaults()
            try await AudioDevicePicker.run(.input, defaults: scratch.defaults, audio: hardware.audio) {
                $0.pick(1)
                return false
            } disconnected: { Issue.record("Unexpected disconnect") }
            #expect(hardware.state.writes.isEmpty)
        }

        @Test func cancellationWhileChoosingPreventsTheWrite() async throws {
            let hardware = FakeAudioDevices()
            let scratch = try ScratchDefaults()
            let operation = Task {
                try await AudioDevicePicker.run(.output, defaults: scratch.defaults, audio: hardware.audio) {
                    $0.pick(1)
                    withUnsafeCurrentTask { $0?.cancel() }
                    return true
                } disconnected: { Issue.record("Unexpected disconnect") }
            }
            await #expect(throws: CancellationError.self) { try await operation.value }
            #expect(hardware.state.writes.isEmpty)
        }

        // E5
        @Test(arguments: ["empty", "reject", "unconfirmed"])
        func missingDevicesAndFailedChangesReportFailure(reason: String) async throws {
            let hardware = FakeAudioDevices()
            let empty = reason == "empty"
            hardware.update {
                $0.empty = empty
                $0.reject = reason == "reject"
                $0.ignore = reason == "unconfirmed"
            }
            let scratch = try ScratchDefaults()
            await #expect(throws: SystemActionFailure.self) {
                try await AudioDevicePicker.run(.input, defaults: scratch.defaults, audio: hardware.audio) {
                    #expect(!empty)
                    $0.pick(1)
                    return true
                } disconnected: { Issue.record("Unexpected disconnect") }
            }
        }
    }
}

private final class FakeAudioDevices: Sendable {
    struct State {
        var connected = true
        var empty = false
        var reject = false
        var ignore = false
        var writes: [UInt32] = []
        var selected: UInt32 = 0
    }

    private let held = Mutex(State())
    var state: State { held.withLock { $0 } }
    func update(_ change: (inout State) -> Void) { held.withLock { change(&$0) } }

    var audio: SystemActionRunner.AudioProperties {
        .init(
            get: { [self] id, address, _, _, _, data in
                let input = address.pointee.mScope == kAudioDevicePropertyScopeInput
                let value: UInt32
                switch address.pointee.mSelector {
                case kAudioHardwarePropertyDefaultInputDevice: value = state.selected == 0 ? 2 : state.selected
                case kAudioHardwarePropertyDefaultOutputDevice: value = state.selected == 0 ? 3 : state.selected
                case kAudioDevicePropertyDeviceIsAlive: value = id == 4 && !state.connected ? 0 : 1
                case kAudioDevicePropertyDeviceCanBeDefaultDevice: value = id == 4 || id == (input ? 2 : 3) ? 1 : 0
                case kAudioDevicePropertyTransportType:
                    value = id == 4 ? kAudioDeviceTransportTypeBluetoothLE : kAudioDeviceTransportTypeBuiltIn
                case kAudioDevicePropertyDeviceUID, kAudioObjectPropertyName:
                    let uid = ["mic", "speaker", "buds"][Int(id) - 2]
                    let name = address.pointee.mSelector == kAudioObjectPropertyName ? uid.capitalized : uid
                    data.storeBytes(of: Unmanaged.passRetained(name as CFString), as: Unmanaged<CFString>.self)
                    return noErr
                default: return -1
                }
                data.storeBytes(of: value, as: UInt32.self)
                return noErr
            }, has: { _, _ in true }, isSettable: { _, _, _ in noErr },
            set: { [self] id, address, _, _, _, data in
                guard id == kAudioObjectSystemObject, !state.reject else { return -1 }
                update {
                    $0.writes.append(address.pointee.mSelector)
                    if !$0.ignore { $0.selected = data.load(as: UInt32.self) }
                }
                return noErr
            }, deviceIDs: { [self] in state.empty ? [] : [2, 3, 4] })
    }
}
