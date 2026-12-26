import Foundation

struct RaycastExtensionPickerItem: Identifiable, Equatable {
    let value: String
    let title: String
    var detail: String?
    var iconValue: RaycastRenderValue?
    /// The section this choice was declared under, drawn above the first of them.
    var section: String?

    var id: String { value }

    /// A picker's choices: direct children, or grouped in sections that carry the heading.
    static func items(in node: RaycastRenderNode) -> [RaycastExtensionPickerItem] {
        var items: [RaycastExtensionPickerItem] = []
        func walk(_ node: RaycastRenderNode, section: String?) {
            for child in node.children {
                if child.type.hasSuffix(".Item") {
                    let value = child.string("value") ?? ""
                    items.append(
                        RaycastExtensionPickerItem(
                            value: value, title: child.string("title") ?? value,
                            iconValue: child.props["icon"], section: section))
                } else if child.type.hasSuffix(".Section") {
                    walk(child, section: child.string("title"))
                }
            }
        }
        walk(node, section: nil)
        return items
    }
}
