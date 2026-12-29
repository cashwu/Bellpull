# 在動作選單編輯別名：設計

狀態：使用者已確認範圍（2026-12-26），已實作（2026-12-27），繁中介面已實機確認，以注音組出中文別名的部分使用者已確認沒有問題（2026-12-27）。task 見 [2026-12-26-alias-action.md](../plans/archive/2026-12-26-alias-action.md)，術語見 [glossary.md](glossary.md)。

## 要解決的問題

在啟動器搜尋到一個項目，想替它設定別名時，動作選單（⌘K）沒有這個功能，要打開設定、找到對應的頁面與項目才能編輯。文字片段在設定頁也沒有別名欄位，完全無法設定。

例子：搜尋到 Safari 的「Search Bookmarks」，按 ⌘K 只看到執行、加入喜好項目、拷貝深層連結、隱藏等動作。

成功條件：在啟動器選到任何一種可以有別名的項目，都能從動作選單直接新增、修改或清除別名，不離開啟動器，儲存後立刻能用新的別名搜尋。

## 不做

- **快速連結、自訂指令、文字片段與房間的專屬清單畫面**：使用者決定。別名只影響啟動器主畫面的搜尋。
- **專用快速鍵**：Raycast 的手冊也沒有替 Set Alias 列出快速鍵。使用者習慣打開動作選單後輸入英文 `alias`，所以只要能搜尋到即可。
- **用英文搜尋繁中的動作選單**：由[用英文搜尋介面文字](2026-12-26-languages.md#用英文搜尋介面文字)處理（該計畫寫入 repo 後連結才有效），它涵蓋所有動作。這裡只確保英文名稱含有 `Alias`。
- **獨立的「移除別名」動作**：清空輸入框再儲存就能移除，和設定頁相同。
- **檢查重複的別名**：維持現在的規則，兩個項目可以有相同的別名。
- **文字片段的別名同步到其他 Mac、在設定頁加上欄位，或刪除片段時清除別名**：同步範圍維持[原設計](2026-12-24-folder-sync.md)；後兩者不影響這次的問題。
- **修改設定頁的別名欄位**：它不影響這次的問題。
- **讓別名優先於分類名稱**：別名剛好是分類名稱（例如 `snippets`、`command`）時，搜尋它仍然只列出該分類，找不到設定了別名的項目。這是上游現有的規則，從設定頁設定也一樣。

## 和上游文件的差異

上游文件不修改，以下以本文件為準：

| 上游文件 | 上游的描述 | fork |
|---|---|---|
| [launcher.md](../../features/launcher.md#user-aliases) | 別名只能在設定中編輯，⌘K 選單不提供 | 啟動器的動作選單也能編輯 |
| [custom-commands.md](../../features/custom-commands.md) | 自訂指令的別名與快速鍵只在設定中指定 | 別名也能從啟動器的動作選單編輯；快速鍵見[另一份設計](2026-12-29-hotkey-action.md) |

## 行為規則

- **R1 出現的項目**：啟動器主畫面的 app、系統設定、內建指令、快速動作、聊天預設組合、自訂指令、文字片段、系統動作、視窗指令、視窗佈局、房間、快速連結、捷徑、延伸功能與 Raycast 延伸功能的指令，不論出現在喜好項目、建議或搜尋結果。
- **R2 不出現的項目**：
  - 行事曆行程：只存在一段時間。
  - 檔案、計算機與顏色卡片、小工具，以及「用…搜尋」的備援列：它們不是可以有別名的項目。
  - 隨輸入文字產生的指令，例如打開輸入的網址。
  - 目前不在啟動器搜尋範圍的項目，例如用快速鍵叫出、已從主搜尋隱藏的自訂指令：別名對它沒有作用，設定頁的欄位此時也是停用的。
  - 「在搜尋範圍內」的判斷：啟動器索引中有相同 `preferenceKey` 的項目，而且它沒有被隱藏。同一個 app 安裝多份時，每一份都有這個動作，共用同一個別名（上游現有的規則）。
- **R3 名稱與位置**：沒有別名時是「新增別名…」（`Add Alias…`），已有時是「編輯別名…」（`Edit Alias…`）。放在喜好項目的動作之後、「拷貝深層連結」之前，不另成一個區段。
- **R4 輸入框**：選了動作後，用 Tinycast 的對話框詢問，啟動器留在後面。標題是「<項目名稱> 的別名」，欄位帶入目前的別名並取得輸入焦點，按鈕是「取消」與「儲存」。已有別名時，說明文字提示清空即可移除。
- **R5 儲存**：↵ 或「儲存」。去掉前後的空白，中間連續的換行改成一個空格，和搜尋欄處理貼上文字的方式相同；結果是空的就移除別名。內容和打開時相同就不寫入，避免蓋掉等待期間同步進來的新別名。原因：貼上的文字可能帶有換行；尾端的空白會讓別名永遠無法完全符合。
- **R6 取消**：Esc、「取消」或對話框失去焦點時，別名不變。使用輸入法選字時，↵ 不會送出，Esc 則會直接關閉，和現有的對話框相同。
- **R7 等待期間項目消失**：對話框開著時，項目被刪除、解除安裝、停用或隱藏，儲存時不寫入別名，也不顯示訊息。用 R2 的方式判斷，所以同一個 app 還有另一份時照常寫入。原因：否則會留下沒有對應項目的別名。
- **R8 儲存之後**：啟動器維持開啟，搜尋文字不變。別名標籤與排序立刻更新，選取跟著同一個項目移動；新的位置依儲存後重新產生的完整列表、以列的 ID 尋找，不使用打開選單時的列表：等待期間可能多出行程卡片，或項目的內容已更新。項目因為移除別名而不再符合搜尋時，選取的序號不變，超出範圍時選整個列表（包含檔案與備援列）的最後一列。對話框開著時啟動器已關閉、換了畫面或搜尋文字已改變，就不移動選取。
- **R9 儲存位置**：和設定頁使用同一份別名，設定頁、備份與資料夾同步照現有的規則運作。

## 介面變更

| 模組 | 變更 |
|---|---|
| `AliasCoordinator`（新增，`Features/Launcher/UI/`） | 決定動作是否出現與它的名稱，並負責詢問、整理文字與儲存。由 `AppCore` 建立並持有 |
| `DialogController` | 新增 `editAlias(name:current:) async -> String?`，取消時回傳 `nil` |
| `DialogAccessory` | 新增 `.alias(AliasEditState)`，單行輸入，↵ 確認 |
| `AppActionsMenu.content` | 新增 `onEditAlias` 參數，比照 `onHideFromSearch` |
| `LauncherScreen` | 新增 static 函式 `selection(following:from:in:)`，由列的 ID、原本的序號與新的列表算出 R8 的選取，比照 `makeRows` 供單元測試使用；static 函式 `stillShows(generation:in:)` 判斷啟動器仍開著、仍在主畫面，而且 `queryGeneration` 沒有改變 |

```swift
@MainActor
final class AliasCoordinator {
    init(
        aliases: AliasStore, appIndex: AppIndex, visibility: VisibilityStore,
        askAlias: @escaping (_ name: String, _ current: String) async -> String?)
    /// The action's title, nil for a row no alias can reach.
    func actionTitle(for entry: AppEntry) -> String?
    /// Whether the alias changed.
    func editAlias(of entry: AppEntry) async -> Bool
}

// AppActionsMenu
if let title = core.aliasCoordinator.actionTitle(for: app) {
    items.append(PopoverMenuItem(title: title, systemImage: "character.cursor.ibeam", action: onEditAlias))
}

// LauncherScreen
onEditAlias: {
    let generation = vm.queryGeneration
    Task {
        if await core.aliasCoordinator.editAlias(of: app) { followEdited(app, since: generation) }
    }
}

// AppCore
AliasCoordinator(aliases: aliases, appIndex: appIndex, visibility: visibility) { [unowned self] in
    await dialogs.editAlias(name: $0, current: $1)
}
```

- `followEdited` 是 `LauncherScreen` 的 private 函式：先用 `stillShows` 確認（`generation` 在選了動作的當下取得，不能等對話框關閉後才讀），再從 `core` 取得目前的匯率、行程卡片與時間，重新建立一個 `LauncherScreen`，以它的 `rows` 計算選取，並呼叫 `scrollToFollow()`。原因：動作執行時的 `LauncherScreen` 是打開選單時的快照，列表與卡片都固定了。
- 取捨：接受多一個 coordinator，換取規則集中在 fork 自己的新檔案，上游檔案只加接線。
- 落選：把邏輯加在 `LauncherCoordinator`。它的建構需要十幾個 coordinator 與整個 `AppCore`，單元測試建不起來，也會加大與上游的差異。
- 落選：動作只開啟設定頁並聚焦欄位。仍要離開啟動器，而且文字片段沒有欄位可用。

受影響的消費者：

- `DialogAccessory` 的 exhaustive switch：`DialogRequest.claimsArrowKeys`、`DialogController.present` 的寬度、`DialogView`，一起修改。
- `AppActionsMenu.content` 只有 `LauncherScreen` 一個呼叫端，一起修改。
- `AliasStore` 的讀取端（`AppIndex`、啟動器的別名標籤、設定頁的欄位、資料夾同步、`settings.json`、備份）：都依 `revision` 或 `UserDefaults` 更新，不修改。設定視窗是另一個程序，經由現有的 `reloadDefaultsStores()` 取得新值。
- 儲存格式（`launcherAliases`）不變，沒有新增偏好設定，不需要遷移。
- 字串目錄：新增 `Add Alias…`、`Edit Alias…` 與移除說明三個字串並補齊繁中；標題沿用 `Alias for %@`。

## 驗收範例

| 編號 | 規則 | 情境 | 預期 |
|---|---|---|---|
| E1 | R1、R3、R5 | 「Calculator History」沒有別名，從動作選單選「新增別名…」，輸入 `zq`，按 ↵ | 啟動器仍開著；搜尋 `zq` 時它是第一個結果，並顯示標籤 `zq` |
| E2 | R3、R4 | 接續 E1，再打開它的動作選單 | 顯示「編輯別名…」；輸入框帶入 `zq` |
| E3 | R5 | 接續 E2，清空後儲存 | 別名移除，動作變回「新增別名…」 |
| E4 | R6 | 接續 E1，改成 `other` 後按 Esc | 別名仍是 `zq` |
| E5 | R5 | 輸入 ` my<換行>alias ` | 存成 `my alias`，連續兩個換行也一樣；只輸入空白則等同移除 |
| E6 | R1 | 快速連結、文字片段、Raycast 延伸功能的指令、app 各一個 | 都有這個動作，別名各自存在該項目，不影響其他項目。同一個 app 安裝兩份時，兩列都有這個動作，看到同一個別名 |
| E7 | R2 | 行程，以及已從主搜尋隱藏的自訂指令 | 沒有這個動作 |
| E8 | R7 | 對話框開著時快速連結被刪除，再按儲存 | 沒有留下它的別名；若是同一個 app 的兩份中移除一份，別名照常儲存 |
| E9 | R8 | 快速連結已啟用，搜尋 `search`，替不在第一列的「Search Quicklinks」設定別名 `search` | 它移到第一個，按 ↵ 打開的是快速連結，搜尋文字不變 |
| E10 | R8 | 用別名 `zq` 搜尋到項目，再清空它的別名 | 它從結果消失，啟動器仍開著，選取落在仍存在的列上（至少有一個備援列） |
| E11 | R8 | 「Calculator History」的別名是 `example.com/a`，搜尋 `example.com`（第一列是「打開網址」，它是第二列），把別名改成 `example.com` | 選取仍在它上面，按 ↵ 打開計算機歷史記錄，不是網頁 |
| E12 | R8 | 對話框開著時啟動器已關閉，或搜尋文字已改變 | 別名已儲存，選取不移動 |
| E13 | R5 | 對話框帶入 `zq`，等待期間同步進來 `new`，沒有修改就按儲存 | 別名是 `new` |
| E14 | R8 | 等待期間上方多出行程卡片；或自訂指令用快速鍵叫出等待參數，單獨列在備援列之上 | 選取都在設定了別名的項目上 |

## 探針結果

- 2026-12-26，以 SwiftUI 單行 `TextField` 的 field editor 呼叫 `readSelection(from:)`，模擬貼上 `my<換行>alias`：欄位保留換行，所以 R5 要自己處理。
- 2026-12-27，由 T1 的 end-to-end 測試確認：對話框在實際 app 中取得焦點，關閉後啟動器取回鍵盤。
