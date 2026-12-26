import AppKit
import Foundation
import SwiftUI
import Testing

@testable import Tinycast

extension RaycastExtensionTests {
    @Test static func screenChecks() {
        func tree(_ children: String) -> RaycastRenderTree {
            RaycastRenderTree(
                json: """
                    {"children":[{"id":1,"type":"__screen","props":{"active":true},"children":[\(children)]}]}
                    """)!
        }

        let listJSON = """
            {"id":2,"type":"List","props":{"filtering":true,"selectedItemId":"banana","searchBarPlaceholder":"Find…",
              "onSelectionChange":{"$fn":"2:onSelectionChange"}},"children":[
              {"id":3,"type":"List.Section","props":{"title":"Alpha","subtitle":"two"},"children":[
                {"id":4,"type":"List.Item","props":{"id":"apple","title":"Apple"},"children":[]},
                {"id":5,"type":"List.Item","props":{"id":"banana","title":"Banana"},"children":[]}]},
              {"id":6,"type":"List.Item","props":{"id":"cherry","title":"Cherry","keywords":["red"]},"children":[]}]}
            """
        let list = RaycastExtensionScreen(tree: tree(listJSON), query: "")
        check("kind is list", list.kind == .list)
        check("placeholder", list.searchPlaceholder == "Find…")
        check("filters locally", list.filtersLocally)
        check("selected item id", list.selectedItemID == "banana")
        check("selected item index", list.selectedItemIndex == 1)
        check(
            "items flattened in order",
            list.items.map { $0.node.string("title") } == ["Apple", "Banana", "Cherry"])
        check("rows interleave the section header", list.rows.count == 4, "\(list.rows.count)")
        check(
            "selection callback resolves the item id",
            list.selectionChange(at: 1)
                == .init(handler: "2:onSelectionChange", itemID: "banana"))
        if case .header(let title, let subtitle, _) = list.rows.first {
            check("header title", title == "Alpha")
            check("header subtitle", subtitle == "two")
        } else {
            check("first row is a header", false)
        }

        // Filtering keeps row order and drops now-empty sections along with their header.
        let filtered = RaycastExtensionScreen(tree: tree(listJSON), query: "an")
        check(
            "filter matches title and keyword",
            filtered.items.map { $0.node.string("title") } == ["Banana"],
            String(describing: filtered.items.map { $0.node.string("title") }))
        check("empty section drops its header", filtered.rows.count == 2, "\(filtered.rows.count)")
        check(
            "filtered selection resolves after filtering",
            filtered.selectionChange(at: 0)
                == .init(handler: "2:onSelectionChange", itemID: "banana"))
        check("filtered selected item index", filtered.selectedItemIndex == 0)
        check(
            "an empty selection reports null",
            filtered.selectionChange(at: 1)
                == .init(handler: "2:onSelectionChange", itemID: nil))
        let byKeyword = RaycastExtensionScreen(tree: tree(listJSON), query: "red")
        check("keyword match", byKeyword.items.map { $0.node.string("title") } == ["Cherry"])

        // A command that owns the search text must not be filtered behind its back.
        let controlled = RaycastExtensionScreen(
            tree: tree(
                """
                {"id":2,"type":"List","props":{"onSearchTextChange":{"$fn":"2:onSearchTextChange"}},"children":[
                  {"id":3,"type":"List.Item","props":{"title":"Apple"},"children":[]}]}
                """), query: "zzz")
        check("onSearchTextChange disables local filtering", controlled.filtersLocally == false)
        check("controlled rows survive a non-matching query", controlled.items.count == 1)
        check("search handler exposed", controlled.searchTextHandler == "2:onSearchTextChange")

        let keepOrder = RaycastExtensionScreen(
            tree: tree(
                """
                {"id":2,"type":"List","props":{"filtering":{"keepSectionOrder":true},
                  "onSearchTextChange":{"$fn":"2:onSearchTextChange"}},"children":[
                  {"id":3,"type":"List.Item","props":{"title":"Apple"},"children":[]},
                  {"id":4,"type":"List.Item","props":{"title":"Banana"},"children":[]}]}
                """), query: "ban")
        check("an object `filtering` still filters", keepOrder.filtersLocally)
        check(
            "and keeps only the match",
            keepOrder.items.map { $0.node.string("title") } == ["Banana"],
            keepOrder.items.map { $0.node.string("title") ?? "" }.joined(separator: ","))

        let grid = RaycastExtensionScreen(
            tree: tree(
                """
                {"id":2,"type":"Grid","props":{"columns":4},"children":[
                  {"id":3,"type":"Grid.Item","props":{"title":"One"},"children":[]}]}
                """), query: "")
        check(
            "kind is grid with columns", grid.kind == .grid(RaycastExtensionGridLayout(columns: 4)),
            String(describing: grid.kind))

        let shaped = RaycastExtensionScreen(
            tree: tree(
                """
                {"id":2,"type":"Grid","props":{"columns":3,"aspectRatio":"16/9","fit":"fill",
                  "inset":"lg"},"children":[
                  {"id":3,"type":"Grid.Item","props":{"title":"One"},"children":[]}]}
                """), query: "")
        check(
            "grid layout props parsed",
            shaped.kind
                == .grid(
                    RaycastExtensionGridLayout(
                        columns: 3, aspectRatio: 16.0 / 9, fills: true, inset: .large)),
            String(describing: shaped.kind))

        let legacy = RaycastExtensionScreen(
            tree: tree(#"{"id":2,"type":"Grid","props":{"itemSize":"small"},"children":[]}"#),
            query: "")
        check("itemSize still sets columns", legacy.kind == .grid(RaycastExtensionGridLayout(columns: 8)))

        let layout = RaycastExtensionGridLayout(columns: 5)
        check(
            "tile width divides the space",
            layout.tileWidth(inWidth: 100, spacing: 5) == 16,
            String(layout.tileWidth(inWidth: 100, spacing: 5)))
        check("columns clamp to Raycast's range", RaycastExtensionGridLayout(columns: 99).columns == 8)
        check("a bad aspect ratio falls back to square", RaycastExtensionGridLayout(aspectRatio: 0).aspectRatio == 1)
        check("large inset insets a quarter of the tile", RaycastExtensionGridLayout.Inset.large.fraction == 0.24)

        let form = RaycastExtensionScreen(
            tree: tree(
                """
                {"id":2,"type":"Form","props":{},"children":[
                  {"id":3,"type":"Form.TextField","props":{"id":"name","value":"Ada"},"children":[]},
                  {"id":4,"type":"Form.Separator","props":{},"children":[]}]}
                """), query: "")
        check("kind is form", form.kind == .form)
        check("fields collected", form.fields.count == 2)
        check("only focusable fields are rows", form.items.count == 1)
        check("the row is the field, not the separator", form.items.first?.node.id == 3)
        check("a separator has no focus index", form.focusItem(for: form.fields[1]) == nil)
        check(
            "a text area keeps the vertical keys",
            RaycastExtensionFormField(type: "Form.TextArea").ownsVerticalKeys)
        let detail = RaycastExtensionScreen(
            tree: tree(
                """
                {"id":2,"type":"Detail","props":{"markdown":"# Hi","actions":
                  {"id":7,"type":"ActionPanel","props":{},"children":[
                    {"id":8,"type":"Action","props":{"title":"Open",
                      "onAction":{"$fn":"8:onAction"}},"children":[]}]}},"children":[]}
                """),
            query: "")
        check("kind is detail", detail.kind == .detail)
        check("rowless detail has no rows", detail.rows.isEmpty)
        check(
            "rowless detail falls back to screen actions",
            detail.actionPanel(forItemAt: 0)?.id == 7)
        let detailActions = RaycastExtensionScreen.actions(in: detail.actionPanel(forItemAt: 0))
        check("rowless detail keeps action title", detailActions.first?.title == "Open")
        check("rowless detail keeps action handler", detailActions.first?.handler == "8:onAction")

        let unsupported = RaycastExtensionScreen(
            tree: tree(#"{"id":2,"type":"MenuBarExtra","props":{},"children":[]}"#), query: "")
        check(
            "unknown root reported", unsupported.kind == .unsupported("MenuBarExtra"),
            String(describing: unsupported.kind))

        // An item's own panel wins; the screen's is the fallback.
        let panels = RaycastExtensionScreen(
            tree: tree(
                """
                {"id":2,"type":"List","props":{"actions":{"id":8,"type":"ActionPanel","props":{},"children":[]}},"children":[
                  {"id":3,"type":"List.Item","props":{"title":"A","actions":{"id":9,"type":"ActionPanel","props":{},"children":[]}},"children":[]},
                  {"id":4,"type":"List.Item","props":{"title":"B"},"children":[]}]}
                """), query: "")
        check("item panel wins", panels.actionPanel(forItemAt: 0)?.id == 9)
        check("screen panel is the fallback", panels.actionPanel(forItemAt: 1)?.id == 8)
        check("out-of-range selection falls back", panels.actionPanel(forItemAt: 99)?.id == 8)
    }

    /// Boundaries follow section nodes: Raycast authors mostly leave sections untitled.
    @Test static func sectionBoundaryChecks() {
        func action(_ id: Int) -> String {
            #"{"id":\#(id),"type":"Action","props":{"title":"A\#(id)"},"children":[]}"#
        }
        let json = """
            {"id":1,"type":"ActionPanel","props":{},"children":[
              {"id":2,"type":"ActionPanel.Section","props":{},"children":[
                \(action(3)),
                {"id":4,"type":"ActionPanel.Submenu","props":{"title":"Share"},"children":[\(action(5))]},
                \(action(6))]},
              {"id":7,"type":"ActionPanel.Section","props":{},"children":[]},
              {"id":8,"type":"ActionPanel.Section","props":{},"children":[\(action(9))]},
              {"id":10,"type":"ActionPanel.Section","props":{"title":"Same"},"children":[\(action(11))]},
              {"id":12,"type":"ActionPanel.Section","props":{"title":"Same"},"children":[\(action(13))]},
              \(action(14))]}
            """
        guard let object = try? JSONSerialization.jsonObject(with: Data(json.utf8)) as? [String: Any],
            let panel = RaycastRenderNode(json: object)
        else {
            check("section fixture decodes", false)
            return
        }
        let starts = RaycastExtensionScreen.actions(in: panel).map(\.startsSection)
        check(
            "separators follow section nodes, not titles",
            starts == [false, false, false, true, true, true, true], "\(starts)")
    }

    /// A submenu reached first must not become ⏎'s target as though it were its own child. #783.
    @Test static func submenuPrimaryActionChecks() {
        func action(_ id: Int) -> String {
            #"{"id":\#(id),"type":"Action","props":{"title":"A\#(id)"},"children":[]}"#
        }
        let json = """
            {"id":1,"type":"ActionPanel","props":{},"children":[
              {"id":2,"type":"ActionPanel.Submenu","props":{"title":"Open…"},"children":[
                \(action(3)),
                \(action(4))]},
              {"id":5,"type":"ActionPanel.Section","props":{"title":"Other"},"children":[\(action(6))]}]}
            """
        guard let object = try? JSONSerialization.jsonObject(with: Data(json.utf8)) as? [String: Any],
            let panel = RaycastRenderNode(json: object)
        else {
            check("submenu fixture decodes", false)
            return
        }
        let actions = RaycastExtensionScreen.actions(in: panel)
        check(
            "an action reached through a submenu carries its title",
            actions.first?.enclosingSubmenuTitle == "Open…",
            String(describing: actions.first?.enclosingSubmenuTitle))
        check(
            "the submenu's own leaves still flatten into the palette",
            actions.map(\.title) == ["A3", "A4", "A6"], "\(actions.map(\.title))")
        check(
            "an action outside any submenu carries no submenu title",
            actions.last?.enclosingSubmenuTitle == nil,
            String(describing: actions.last?.enclosingSubmenuTitle))

        // A loose action reached without ever entering a submenu is unaffected: primary fires it.
        let looseFirstJSON = """
            {"id":1,"type":"ActionPanel","props":{},"children":[
              \(action(2)),
              {"id":3,"type":"ActionPanel.Submenu","props":{"title":"Share"},"children":[\(action(4))]}]}
            """
        guard
            let looseObject = try? JSONSerialization.jsonObject(with: Data(looseFirstJSON.utf8))
                as? [String: Any],
            let loosePanel = RaycastRenderNode(json: looseObject)
        else {
            check("loose-first fixture decodes", false)
            return
        }
        let looseActions = RaycastExtensionScreen.actions(in: loosePanel)
        check(
            "a loose action ahead of any submenu keeps the primary a direct action",
            looseActions.first?.enclosingSubmenuTitle == nil,
            String(describing: looseActions.first?.enclosingSubmenuTitle))

        // Mirrors RaycastExtensionCommandScreen.primaryActionTitle/activate(at:), unreachable from here.
        func primaryActionOutcome(_ actions: [RaycastExtensionAction]) -> (title: String, opensPanel: Bool) {
            guard let primary = actions.first else { return ("Run", false) }
            return (
                primary.enclosingSubmenuTitle ?? primary.title,
                primary.enclosingSubmenuTitle != nil
            )
        }

        let submenuOutcome = primaryActionOutcome(actions)
        check(
            "a submenu-backed primary's title is the submenu's, not the leaf's",
            submenuOutcome.title == "Open…", submenuOutcome.title)
        check(
            "⏎ on a submenu-backed primary opens the actions panel instead of dispatching",
            submenuOutcome.opensPanel, "\(submenuOutcome)")

        let looseOutcome = primaryActionOutcome(looseActions)
        check(
            "a loose primary's title is its own leaf's",
            looseOutcome.title == "A2", looseOutcome.title)
        check(
            "⏎ on a loose primary dispatches directly, since it never opens the panel",
            !looseOutcome.opensPanel, "\(looseOutcome)")
    }

    /// An `Action`'s icon is a full `ImageLike`, so the ⌘K panel has to keep its tint.
    @MainActor
    @Test static func actionIconChecks() {
        func icon(
            _ json: String, isDestructive: Bool = false, assets: String? = nil
        ) -> RaycastExtensionImage.Resolved {
            let wrapped = Data(#"{"icon": \#(json)}"#.utf8)
            let props = (try? JSONSerialization.jsonObject(with: wrapped)) as? [String: Any]
            return RaycastExtensionImage.actionIcon(
                props?["icon"].map(RaycastRenderValue.init(json:)), assetsPath: assets, isDark: true,
                isDestructive: isDestructive)
        }

        let tinted = icon(#"{"source":"circle-16","tintColor":"raycast-green"}"#)
        check("a tinted symbol keeps its source", tinted.source == .symbol("circle"))
        check("a tinted symbol keeps its tint", tinted.tint == .green)

        // Doubled delimiters: the hex tint contains `"#`, which closes a single-# raw string.
        check(
            "raw hex tints too",
            icon(##"{"source":"circle-16","tintColor":"#FF3B30"}"##).tint
                == Color(red: 1, green: 0x3B / 255, blue: 0x30 / 255))
        check(
            "a themed tint picks the dark side",
            icon(#"{"source":"circle-16","tintColor":{"light":"raycast-red","dark":"raycast-blue"}}"#)
                .tint == .blue)
        // A colour picker states its swatch in Oklch, which read as no tint at all before.
        check(
            "an oklch tint too",
            icon(#"{"source":"circle-16","tintColor":"oklch(62.8% 0.2577 29.23)"}"#).tint != nil)

        let bare = icon(#""checkmark-circle-16""#)
        check("a bare icon still resolves", bare.source == .symbol("checkmark.circle"))
        check("and carries no tint", bare.tint == nil)

        let asset = icon(#""logo.png""#, assets: "/tmp/demo/assets")
        check(
            "an asset name resolves against assets/", asset.source == .file("/tmp/demo/assets/logo.png"),
            String(describing: asset.source))

        check("no icon falls back to a glyph", icon("null").source == .symbol("bolt"))
        let destructive = icon("null", isDestructive: true)
        check("a destructive fallback is a trash glyph", destructive.source == .symbol("trash"))
        check("and takes red", destructive.tint == .red)
        check(
            "a destructive action's own tint wins",
            icon(#"{"source":"circle-16","tintColor":"raycast-yellow"}"#, isDestructive: true).tint
                == .yellow)
        // A tint masks artwork rather than colouring it, so a destructive PNG must stay untinted.
        let destructiveArtwork = icon(#""danger.png""#, isDestructive: true, assets: "/tmp/a")
        check(
            "a destructive artwork icon keeps its own colours",
            destructiveArtwork.source == .file("/tmp/a/danger.png") && destructiveArtwork.tint == nil,
            String(describing: destructiveArtwork))
    }
}
