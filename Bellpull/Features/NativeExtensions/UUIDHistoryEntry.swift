import Foundation

extension UUIDHistoryEntry {
    @concurrent static func list(_ records: [Self], paste: Bool) async -> RaycastRenderNode {
        let rows = records.indices.reversed().map { index -> RaycastRenderNode in
            let entry = records[index]
            let id = 10 + index * 6
            func action(_ offset: Int, _ title: String, _ handler: String) -> RaycastRenderNode {
                var props: [String: RaycastRenderValue] = ["title": .string(title), "onAction": .handler(handler)]
                if offset >= 4 {
                    props["style"] = .string("destructive")
                    props["shortcut"] = .object([
                        "key": .string("x"),
                        "modifiers": .array(offset == 4 ? [.string("ctrl")] : [.string("ctrl"), .string("shift")])
                    ])
                }
                return RaycastRenderNode(id: id + offset, type: "Action", props: props)
            }
            let actions = RaycastRenderNode(id: id + 1, type: "ActionPanel", children: [
                action(2, String(localized: "Copy"), "copy:\(index)"),
                action(3, paste ? String(localized: "Paste All UUIDs") : String(localized: "Copy All UUIDs"), "all"),
                action(4, String(localized: "Delete Entry"), "delete:\(index)"),
                action(5, String(localized: "Clear History"), "clear")
            ])
            return RaycastRenderNode(id: id, type: "List.Item", props: [
                "title": .string(entry.uuid), "subtitle": .string(entry.type + " · " + entry.timestamp),
                "actions": .node(actions)
            ])
        }
        return RaycastRenderNode(id: 1, type: "List", children: rows)
    }
}
