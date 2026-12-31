import Foundation

enum LauncherWidget: String, CaseIterable, Identifiable, Codable, Sendable {
    case weather, agenda, worldClocks, notes, aiUsage, chatSessions, nowPlaying, network, memory, cpu

    var id: Self { self }

    var isGraph: Bool {
        switch self {
        case .network, .memory, .cpu: true
        default: false
        }
    }

    var title: String {
        switch self {
        case .weather: String(localized: "Weather")
        case .agenda: String(localized: "Agenda")
        case .worldClocks: String(localized: "World Clocks")
        case .notes: String(localized: "Notes")
        case .aiUsage: String(localized: "AI Usage")
        case .chatSessions: String(localized: "AI Chat Sessions")
        case .nowPlaying: String(localized: "Now Playing")
        case .network: String(localized: "Network")
        case .memory: String(localized: "Memory Usage")
        case .cpu: String(localized: "CPU Usage")
        }
    }
}

struct WidgetLayout: Codable, Equatable, Sendable {
    struct Slot: Codable, Equatable, Sendable, Identifiable {
        let kind: LauncherWidget
        var span: Int
        var id: LauncherWidget { kind }
    }

    static let limit = 4
    static let zoneLimit = 12
    private(set) var slots: [Slot] = []
    var hidden = false
    var hideTitles = false
    var zones = ["Europe/London", "Asia/Tokyo", "America/New_York"]

    var visible: [Slot] { hidden ? [] : slots }

    static func valid(_ layout: Self) -> Bool {
        let slots = layout.slots
        return slots.count <= limit && Set(slots.map(\.kind)).count == slots.count
            && slots.allSatisfy { [3, 4, 6, 8, 9, 12].contains($0.span) }
            && (slots.isEmpty || slots.reduce(0) { $0 + $1.span } == 12)
            && (1...zoneLimit).contains(layout.zones.count)
            && Set(layout.zones).count == layout.zones.count
            && layout.zones.allSatisfy { TimeZone(identifier: $0) != nil }
    }

    func index(of kind: LauncherWidget) -> Int? {
        slots.firstIndex { $0.kind == kind }
    }

    mutating func add(_ kind: LauncherWidget, replacing previous: LauncherWidget? = nil) {
        guard index(of: kind) == nil else { return }
        if let previous {
            guard let i = index(of: previous) else { return }
            slots[i] = Slot(kind: kind, span: slots[i].span)
        } else {
            guard slots.count < Self.limit else { return }
            slots.append(Slot(kind: kind, span: 12))
            equalize()
        }
        hidden = false
    }

    mutating func remove(_ kind: LauncherWidget) {
        guard let i = index(of: kind) else { return }
        slots.remove(at: i)
        equalize()
        if slots.isEmpty { hidden = false }
    }

    private mutating func equalize() {
        for i in slots.indices { slots[i].span = 12 / slots.count }
    }

    mutating func move(_ kind: LauncherWidget, to destination: Int) {
        guard let i = index(of: kind), slots.indices.contains(destination) else { return }
        let slot = slots.remove(at: i)
        slots.insert(slot, at: destination)
    }

    var sizes: [Int] {
        switch slots.count {
        case 2: [3, 4, 6, 8, 9]
        case 3: [3, 4, 6]
        default: []
        }
    }

    func size(for kind: LauncherWidget, step: Int) -> Int? {
        guard let slot = index(of: kind), let current = sizes.firstIndex(of: slots[slot].span),
            sizes.indices.contains(current + step)
        else { return nil }
        return sizes[current + step]
    }

    mutating func resize(_ kind: LauncherWidget, to span: Int) {
        guard let i = index(of: kind), sizes.contains(span), slots[i].span != span else { return }
        if slots.count == 2 {
            slots[i].span = span
            slots[1 - i].span = 12 - span
        } else if span == 4 {
            equalize()
        } else {
            let wide = span == 6 ? i : (i + 1) % 3
            for j in slots.indices { slots[j].span = j == wide ? 6 : 3 }
        }
    }

    func adjacent(to kind: LauncherWidget, by delta: Int) -> LauncherWidget? {
        guard let i = index(of: kind) else { return slots.first?.kind }
        return slots[min(max(i + delta, 0), slots.count - 1)].kind
    }
}

extension WidgetLayout {
    init(from decoder: any Decoder) throws {
        struct SavedSlot: Decodable {
            let kind: String
            let span: Int
        }
        let saved = try decoder.container(keyedBy: CodingKeys.self)
        self.init()
        hidden = try saved.decode(Bool.self, forKey: .hidden)
        hideTitles = try saved.decode(Bool.self, forKey: .hideTitles)
        zones = try saved.decode([String].self, forKey: .zones)
        guard restore(try saved.decode([SavedSlot].self, forKey: .slots).map { ($0.kind, $0.span) }) else {
            throw DecodingError.dataCorruptedError(
                forKey: .slots, in: saved, debugDescription: "Unknown card")
        }
    }

    /// Cards an earlier version could save: the flight tracker, and those of the native extensions.
    private static func isRetired(_ card: String) -> Bool {
        card == "flightTracker" || card.hasPrefix(RetiredEntry.extensionCommandPrefix)
    }

    /// Fills an empty layout with saved cards. One that can no longer be drawn leaves its room to the
    /// others; false for any other unknown card, which no version of the app has written.
    private mutating func restore(_ saved: [(kind: String, span: Int)]) -> Bool {
        var isMissingCards = false
        for (name, span) in saved {
            if let kind = LauncherWidget(rawValue: name) {
                slots.append(Slot(kind: kind, span: span))
            } else if Self.isRetired(name) {
                isMissingCards = true
            } else {
                return false
            }
        }
        if isMissingCards {
            equalize()
            if slots.isEmpty { hidden = false }
        }
        return true
    }
}

extension WidgetLayout: SettingsFileValue {
    init?(settingsJSON json: SettingsFileJSON) {
        guard let items = json["cards"]?.items, items.count <= Self.limit,
            let hidden = json["hidden"]?.bool, let hideTitles = json["hideTitles"]?.bool,
            let zones = json["zones"].flatMap([String].init(settingsJSON:))
        else { return nil }
        var saved: [(kind: String, span: Int)] = []
        for item in items {
            guard let kind = item["id"]?.string, let span = item["span"]?.int else { return nil }
            saved.append((kind, span))
        }
        self.init()
        self.hidden = hidden
        self.hideTitles = hideTitles
        self.zones = zones
        guard restore(saved) else { return nil }
        guard Self.valid(self) else { return nil }
    }

    var settingsJSON: SettingsFileJSON {
        .object([
            "cards": .array(
                slots.map { .object(["id": .string($0.kind.rawValue), "span": $0.span.settingsJSON]) }),
            "hidden": hidden.settingsJSON, "hideTitles": hideTitles.settingsJSON,
            "zones": zones.settingsJSON
        ])
    }
}
