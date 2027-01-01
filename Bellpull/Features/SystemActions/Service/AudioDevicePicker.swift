import Foundation

enum AudioDirection: String, Sendable {
    case input, output
}

struct AudioDevice: Sendable {
    let uid: String
    let name: String
    let bluetooth: Bool
    let current: Bool
}

@MainActor
@Observable
final class AudioDevicePicker {
    let devices: [AudioDevice]
    let offline: [String]
    private(set) var choice = 0

    init(devices: [AudioDevice], direction: AudioDirection, defaults: UserDefaults) {
        self.devices = devices
        let key = "audioDevices.bluetooth." + direction.rawValue
        let saved = defaults.object(forKey: key) as? [String: String] ?? [:]
        var known = saved
        for device in devices where device.bluetooth { known[device.uid] = device.name }
        if known != saved { defaults.set(known, forKey: key) }
        for device in devices { known.removeValue(forKey: device.uid) }
        offline = known.values.sorted { $0.localizedStandardCompare($1) == .orderedAscending }
        choice = devices.firstIndex(where: \.current) ?? 0
    }

    static func run(
        _ direction: AudioDirection, defaults: UserDefaults, audio: SystemActionRunner.AudioProperties,
        choose: (AudioDevicePicker) async -> Bool, disconnected: () async -> Void
    ) async throws {
        while !Task.isCancelled {
            let devices = try await audio.devices(direction)
            try Task.checkCancellation()
            let picker = AudioDevicePicker(devices: devices, direction: direction, defaults: defaults)
            guard !devices.isEmpty || !picker.offline.isEmpty else {
                throw SystemActionFailure(String(localized: "No audio devices are available."))
            }
            guard await choose(picker), devices.indices.contains(picker.choice) else { return }
            try Task.checkCancellation()
            if try await audio.select(devices[picker.choice].uid, direction: direction) { return }
            try Task.checkCancellation()
            await disconnected()
        }
    }

    func pick(_ index: Int) {
        guard devices.indices.contains(index) else { return }
        choice = index
    }
}
