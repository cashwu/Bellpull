import AppKit
import BellpullKit

enum SafariAutomation {
    typealias Tab = SafariCommand.Tab
    typealias Operation = SafariEnvironment.Operation
    typealias Failure = SafariSession.Failure

    // Only constant operations enter the script. Page text, URLs and snapshots travel as Apple event data.
    static func script(preview: Bool, operation: Operation?) -> String {
        let browser = preview ? "Safari Technology Preview" : "Safari"
        let target = preview ? "com.apple.SafariTechnologyPreview" : "com.apple.Safari"
        let body: String
        switch operation {
        case nil:
            body = """
            if application id "\(target)" is not running then return {}
            return my snapshotOf(browserApp)
            """
        case .privateWindow, .reopen:
            let isPrivate = operation == .privateWindow
            let match = isPrivate ? """
            if (value of attribute "AXMenuItemCmdChar" of mi is "N" and value of attribute "AXMenuItemCmdModifiers" of mi is 1) then set chosen to contents of mi
            """ : """
            if name of mi is in {"Reopen All Windows from Last Session", "重新打開上一次連線時段的所有視窗", "重新開啟上一次連線時段的所有視窗"} then set chosen to contents of mi
            """
            body = """
            tell browserApp to launch
            tell application "System Events"
                repeat 100 times
                    if exists menu bar 1 of process "\(browser)" then exit repeat
                    delay 0.1
                end repeat
                tell process "\(browser)"
                    set chosen to missing value
                    repeat with mi in menu items of menu 1 of menu bar item \(isPrivate ? 3 : 6) of menu bar 1
                        try
                            \(match)
                        end try
                    end repeat
                    if chosen is missing value then error number -2702
                    if not enabled of chosen then error number -2702
                    click chosen
                end tell
            end tell
            tell browserApp to activate
            """
        default:
            let action: String
            switch operation {
            case .add: action = "add reading list item payload"
            case .search: action = "search the web for payload\nactivate"
            case .open: action = "open location payload\nactivate"
            case .openWindow: action = "make new document with properties {URL:payload}\nactivate"
            case .window: action = "make new document\nactivate"
            case .select:
                action = """
                set current tab of window id wid to tab pos of window id wid
                set index of window id wid to 1
                activate
                """
            case .close: action = "close tab pos of window id wid"
            case .closeOthers: action = "tell window id wid to close (every tab whose index is not pos)"
            case .duplicate:
                action = """
                tell window id wid
                    set originalTab to tab pos
                    if payload is "" then
                        set createdTab to make new tab at after originalTab
                    else
                        set createdTab to make new tab at after originalTab with properties {URL:payload}
                    end if
                    set current tab to createdTab
                end tell
                activate
                """
            default: action = "error number -2702"
            }
            body = """
            set payload to item 1 of argv
            set wid to item 2 of argv
            set pos to item 3 of argv
            set expectedTabs to item 4 of argv
            if (count of expectedTabs) > 0 then
                if application id "\(target)" is not running then error number -2701
                considering case, diacriticals, punctuation, white space
                    if my snapshotOf(browserApp) is not equal to expectedTabs then error number -2701
                end considering
            end if
            tell browserApp
                \(action)
            end tell
            """
        }
        return """
        using terms from application "Safari"
            on snapshotOf(browserApp)
                set rows to {}
                tell browserApp
                    repeat with win in windows
                        if (count of tabs of win) > 0 then
                            set wid to id of win
                            set activeIndex to index of current tab of win
                            repeat with t in tabs of win
                                set pos to index of t
                                set labelText to name of t
                                set addressText to URL of t
                                if labelText is missing value then set labelText to ""
                                if addressText is missing value then set addressText to ""
                                set end of rows to {wid, pos, pos = activeIndex, labelText, addressText}
                            end repeat
                        end if
                    end repeat
                end tell
                return rows
            end snapshotOf
            on run argv
                set browserApp to application id "\(target)"
                with timeout of 20 seconds
                    \(body)
                end timeout
            end run
        end using terms from
        """
    }

    static func failure(_ code: Int?, operation: Operation?) -> Failure {
        if code == -2701 { return .changed }
        if code == -2702 { return .menu }
        let usesMenu = operation == .privateWindow || operation == .reopen
        if code == -1743 { return usesMenu ? .access : .automation }
        if usesMenu && (code == -25211 || code == -1002) { return .access }
        if code == -1719 { return usesMenu ? .menu : .changed }
        return operation == nil ? .data : .operation
    }

    @concurrent static func run(_ preview: Bool, _ operation: Operation? = nil, _ tabs: [Tab] = []) async throws -> [Tab] {
        let source = script(preview: preview, operation: operation)
        guard let program = NSAppleScript(source: source) else { throw failure(nil, operation: operation) }
        let args = NSAppleEventDescriptor.list()
        let payload: String
        var target: Tab?
        switch operation {
        case .open(let url), .openWindow(let url), .search(let url), .add(let url): payload = url
        case .duplicate(let tab), .select(let tab), .close(let tab), .closeOthers(let tab):
            target = tab
            payload = tab.url
        default: payload = ""
        }
        args.insert(.init(string: payload), at: 0)
        args.insert(.init(int32: Int32(target?.window ?? 0)), at: 0)
        args.insert(.init(int32: Int32(target?.index ?? 0)), at: 0)
        let expected = NSAppleEventDescriptor.list()
        for tab in tabs {
            let row = NSAppleEventDescriptor.list()
            row.insert(.init(int32: Int32(tab.window)), at: 0)
            row.insert(.init(int32: Int32(tab.index)), at: 0)
            row.insert(.init(boolean: tab.current), at: 0)
            row.insert(.init(string: tab.title), at: 0)
            row.insert(.init(string: tab.url), at: 0)
            expected.insert(row, at: 0)
        }
        args.insert(expected, at: 0)
        let event = NSAppleEventDescriptor(eventClass: AEEventClass(kCoreEventClass), eventID: AEEventID(kAEOpenApplication),
            targetDescriptor: nil, returnID: AEReturnID(kAutoGenerateReturnID), transactionID: AETransactionID(kAnyTransactionID))
        event.setParam(args, forKeyword: AEKeyword(keyDirectObject))
        try Task.checkCancellation()
        var error: NSDictionary?
        let result = program.executeAppleEvent(event, error: &error)
        if let error {
            let code = error[NSAppleScript.errorNumber] as? Int
            throw failure(code, operation: operation)
        }
        guard operation == nil, result.numberOfItems > 0 else { return [] }
        return try (1...result.numberOfItems).map { i in
            guard let row = result.atIndex(i), let window = row.atIndex(1)?.int32Value,
                  let index = row.atIndex(2)?.int32Value, let current = row.atIndex(3)?.booleanValue,
                  let title = row.atIndex(4)?.stringValue, let url = row.atIndex(5)?.stringValue
            else { throw Failure.changed }
            return Tab(window: Int(window), index: Int(index), current: current, title: title, url: url)
        }
    }
}
