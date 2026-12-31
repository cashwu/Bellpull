import SwiftUI
import Testing

@testable import Bellpull

/// The rules a control that drops a list applies to a key press. Split from the view so the case
/// that broke in the app — ⌫ never reaching the query — is checked here rather than by hand.
enum RaycastExtensionListKeyTests {
    static func expect(
        _ condition: Bool, _ label: String, sourceLocation: SourceLocation = #_sourceLocation
    ) {
        #expect(condition, "\(label)", sourceLocation: sourceLocation)
    }

    static func check(
        _ label: String, _ condition: Bool, _ detail: String = "",
        sourceLocation: SourceLocation = #_sourceLocation
    ) {
        #expect(condition, "\(label) \(detail)", sourceLocation: sourceLocation)
    }

    @Test static func listKeys() {
        check(
            "↓ opens the list",
            resolve(.downArrow, listOpen: false) == .openList)
        check(
            "↵ opens the list",
            resolve(.return, listOpen: false) == .openList)
        check(
            "keypad ⌤ opens the list",
            resolve(KeyEquivalent("\u{3}"), listOpen: false) == .openList)
        check(
            "space opens the list",
            resolve(.space, characters: " ", listOpen: false) == .openList)
        check(
            "← steps the value back",
            resolve(.leftArrow, listOpen: false) == .stepValue(-1))
        check(
            "→ steps the value on",
            resolve(.rightArrow, listOpen: false) == .stepValue(1))
        check(
            "↑ does nothing, so the form keeps it",
            resolve(.upArrow, listOpen: false) == .ignored)
        check(
            "esc does nothing, so the screen keeps it",
            resolve(.escape, listOpen: false) == .ignored)
        check(
            "⌫ does nothing, so the palette keeps it",
            resolve(.delete, characters: "\u{8}", listOpen: false) == .ignored)
        check(
            "a letter does nothing until the list is open",
            resolve(KeyEquivalent("a"), characters: "a", listOpen: false) == .ignored)

        check("↑ moves up", resolve(.upArrow) == .moveUp)
        check("↓ moves down", resolve(.downArrow) == .moveDown)
        check("↵ commits", resolve(.return) == .commit)
        check("keypad ⌤ commits", resolve(KeyEquivalent("\u{3}")) == .commit)
        check("esc dismisses", resolve(.escape) == .dismiss)
        check(
            "a letter is typed into the query",
            resolve(KeyEquivalent("a"), characters: "a") == .append("a"))
        check(
            "space is typed rather than reopening",
            resolve(.space, characters: " ") == .append(" "))
        check(
            "the arrows belong to the list, not to the value",
            resolve(.leftArrow) == .ignored && resolve(.rightArrow) == .ignored)

        // Measured from the running app: the ⌫ key arrives as U+007F, not as SwiftUI's `.delete`
        // (U+0008), so matching the named constant alone deleted nothing at all.
        let real = resolve(KeyEquivalent("\u{7F}"), characters: "\u{7F}")
        check("the ⌫ the app really sends deletes", real == .deleteBackward, describe(real))
        let named = resolve(.delete, characters: "\u{8}")
        check("and so does the named .delete", named == .deleteBackward, describe(named))
        let forward = resolve(.deleteForward, characters: "\u{7F}")
        check("⌦ deletes too", forward == .deleteBackward, describe(forward))
        check(
            "a deletion never reaches the query as text",
            real != .append("\u{7F}") && named != .append("\u{8}"))

        check(
            "⌘K is the actions panel's, not the list's",
            resolve(KeyEquivalent("k"), characters: "k", modifiers: .command) == .ignored)
        check(
            "⌥↵ is the screen's",
            resolve(.return, modifiers: .option) == .ignored)
        check(
            "↵ on a closed control opens its list",
            resolve(.return, listOpen: false) == .openList)
        check(
            "⌃N is the palette's arrow spelling",
            resolve(KeyEquivalent("n"), characters: "n", modifiers: .control) == .ignored)
        check(
            "⇥ always leaves the control",
            resolve(.tab, characters: "\t") == .ignored)
        check(
            "⇧ and a letter still types, since Shift only capitalises",
            resolve(KeyEquivalent("A"), characters: "A", modifiers: .shift) == .append("A"))
        check(
            "a control character never becomes text",
            resolve(KeyEquivalent("\u{1}"), characters: "\u{1}") == .ignored)
    }

    @Test static func formActivation() {
        let controls: [RaycastExtensionFormField] = [
            .text, .textArea, .checkbox, .dropdown, .tagPicker, .datePicker, .filePicker
        ]
        for field in controls {
            for key in RaycastExtensionFormKey.enterKeys {
                let expected: RaycastExtensionFormKey.Action =
                    field == .text ? .consume : field == .textArea ? .ignored : .activate
                check(
                    "Enter operates \(field)",
                    RaycastExtensionFormKey.resolve(
                        field: field, key: key, modifiers: []) == expected)
                check(
                    "Cmd-Enter submits from \(field)",
                    RaycastExtensionFormKey.resolve(
                        field: field, key: key, modifiers: .command) == .submit)
                check(
                    "holding Cmd-Enter never resubmits from \(field)",
                    RaycastExtensionFormKey.resolve(
                        field: field, key: key, modifiers: .command, repeating: true) == .consume)
                check(
                    "holding Enter cannot toggle or select twice in \(field)",
                    RaycastExtensionFormKey.resolve(
                        field: field, key: key, modifiers: [], repeating: true)
                        == (field == .textArea ? .ignored : .consume))
                check(
                    "Actions menu retains Enter over \(field)",
                    RaycastExtensionFormKey.resolve(
                        field: field, key: key, modifiers: [], menuOpen: true) == .ignored)
                check(
                    "IME retains Enter over \(field)",
                    RaycastExtensionFormKey.resolve(
                        field: field, key: key, modifiers: [], composing: true) == .ignored)
                for modifiers: EventModifiers in [.shift, .option, .control, [.command, .shift]] {
                    check(
                        "modified Enter stays available for shortcuts in \(field)",
                        RaycastExtensionFormKey.resolve(
                            field: field, key: key, modifiers: modifiers) == .ignored)
                }
            }
            let space: RaycastExtensionFormKey.Action =
                field == .checkbox || field == .filePicker ? .activate : .ignored
            check(
                "Space activates button-like controls in \(field)",
                RaycastExtensionFormKey.resolve(
                    field: field, key: .space, modifiers: []) == space)
            check(
                "Ctrl-Space remains an input source shortcut in \(field)",
                RaycastExtensionFormKey.resolve(
                    field: field, key: .space, modifiers: .control) == .ignored)
        }
        check(
            "descriptions and separators never activate",
            RaycastExtensionFormKey.resolve(
                field: .inert, key: .return, modifiers: []) == .ignored)
    }

    private static func describe(_ key: RaycastExtensionListKey) -> String {
        String(describing: key)
    }

    private static func resolve(
        _ key: KeyEquivalent, characters: String = "", modifiers: EventModifiers = [],
        listOpen: Bool = true
    ) -> RaycastExtensionListKey {
        RaycastExtensionListKey.resolve(
            key: key, characters: characters, modifiers: modifiers, listOpen: listOpen)
    }
}
