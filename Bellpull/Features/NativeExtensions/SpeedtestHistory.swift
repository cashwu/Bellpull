import BellpullKit
import Foundation

struct SpeedtestHistory {
    typealias Result = SpeedtestCommand.Result
    enum Failure: Error { case limits }
    static let prefix = "speedtest-history:"
    let rows: [Result]
    let removed: Set<String>
    let addition: (String, String)?

    init(values: [String: String], size: String?, custom: String?, days: String?, now: Date,
         saving: Result?, deleting: Set<String>) throws {
        func number(_ text: String, range: ClosedRange<Int>) throws -> Int {
            let digits = text.trimmingCharacters(in: .whitespacesAndNewlines)
            guard digits.utf8.allSatisfy({ (48...57).contains($0) }),
                  let n = Int(digits), range.contains(n) else { throw Failure.limits }
            return n
        }
        let limit: Int
        switch size {
        case "custom": limit = try number(custom ?? "50", range: 1...1000)
        case "0", "10", "100": limit = Int(size ?? "") ?? 50
        default: limit = 50
        }
        let age = days?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let cutoff = try number(age.isEmpty ? "0" : age, range: 0...3650)
        var entries = [(key: String, row: Result, time: Date)]()
        for (key, data) in values where key.hasPrefix(Self.prefix) {
            guard let row = try? JSONDecoder().decode(Result.self, from: Data(data.utf8)),
                  let time = row.timestamp else { continue }
            entries.append((key, row, time))
        }
        var added: (String, String)?
        if let saving, limit != 0, !entries.contains(where: { $0.row.id == saving.id }) {
            let key = Self.prefix + UUID().uuidString
            added = (key, String(decoding: try JSONEncoder().encode(saving), as: UTF8.self))
            entries.append((key, saving, now))
        }
        var seen = Set<String>(), drop = Set<String>()
        var kept = [Result]()
        for item in entries.sorted(by: { $0.time == $1.time ? $0.key < $1.key : $0.time > $1.time }) {
            if deleting.contains(item.row.id) || (cutoff > 0 && now.timeIntervalSince(item.time) >= Double(cutoff) * 86400)
                || (limit > 0 && kept.count >= limit) || !seen.insert(item.row.id).inserted {
                drop.insert(item.key)
            } else { kept.append(item.row) }
        }
        rows = kept
        removed = drop
        addition = added
    }

    @concurrent static func render(_ rows: [Result]) async -> RaycastRenderTree {
        let items = rows.enumerated().map { index, row -> RaycastRenderNode in
            let id = 10 + index * 6
            func action(_ offset: Int, _ title: String, _ name: String) -> RaycastRenderNode {
                var props: [String: RaycastRenderValue] = ["title": .string(title), "onAction": .handler("\(name):\(index)")]
                if name == "delete" || name == "clear" {
                    props["style"] = .string("destructive")
                    props["shortcut"] = .object(["key": .string("x"), "modifiers": .array(name == "delete"
                        ? [.string("ctrl")] : [.string("ctrl"), .string("shift")])])
                }
                return RaycastRenderNode(id: id + offset, type: "Action", props: props)
            }
            var actions = [action(2, String(localized: "Copy Summary"), "copy")]
            if row.resultURL != nil { actions.append(action(3, String(localized: "Open Speedtest Result"), "open")) }
            actions.append(action(4, String(localized: "Delete Entry"), "delete"))
            actions.append(action(5, String(localized: "Clear History"), "clear"))
            let date = row.timestamp?.formatted(date: .abbreviated, time: .shortened) ?? row.date
            return RaycastRenderNode(id: id, type: "List.Item", props: [
                "title": .string(row.summary), "subtitle": .string("\(date) · \(row.isp) · \(row.server)"),
                "actions": .node(RaycastRenderNode(id: id + 1, type: "ActionPanel", children: actions))])
        }
        return RaycastRenderTree(root: RaycastRenderNode(id: 1, type: "List", children: items))
    }
}

extension SpeedtestCommand.Result {
    var resultURL: URL? {
        guard let url, let link = URL(string: url), link.scheme == "https",
              ["speedtest.net", "www.speedtest.net"].contains(link.host()?.lowercased() ?? ""),
              link.path.hasPrefix("/result/") else { return nil }
        return link
    }
}
