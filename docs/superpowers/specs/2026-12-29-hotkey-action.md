# 在動作選單設定快速鍵：設計

狀態：使用者已確認範圍，已實作並實機確認（2026-12-29）。task 見 [2026-12-29-hotkey-action.md](../plans/archive/2026-12-29-hotkey-action.md)，術語見 [glossary.md](glossary.md)。介面的繁中用「快速鍵」。

## 要解決的問題

在啟動器搜尋到一個項目，想替它設定全域快速鍵時，要打開設定、找到對應的頁面與項目才能錄製。動作選單（⌘K）已經能編輯別名，卻不能設定快速鍵。

成功條件：在啟動器選到任何可以有快速鍵的項目，都能從動作選單新增、修改或移除快速鍵，不離開啟動器，儲存後立刻生效。

## 不做

- **打開設定頁並定位到該項目**：使用者決定在啟動器內錄製。
- **取代其他項目的快速鍵**：使用者決定和設定頁相同，已被使用時拒絕。
- **按「儲存」才生效**：使用者決定按下後立刻儲存。
- **聊天預設組合的快速鍵**：上游的 `HotKeyAction` 沒有這種項目，見 [AI-T5](../../task.md)。
- **檢查 macOS 或其他 app 已使用的組合**：和設定頁相同，只檢查 Tinycast 內的項目。
- **設定這個動作本身的專用快速鍵**：和別名動作相同，在動作選單搜尋即可。
- **專屬清單畫面**（快速連結、自訂指令、文字片段、房間）：和別名動作的範圍相同。

## 和上游文件的差異

上游文件不修改，以下以本文件為準：

| 上游文件 | 上游的描述 | fork |
|---|---|---|
| [not-planned.md](../../not-planned.md) | 不做從啟動器跳到 app 的快速鍵設定 | 直接在啟動器設定，不跳到設定頁 |
| [custom-commands.md](../../features/custom-commands.md) | 自訂指令的快速鍵只在設定中指定 | 也能從啟動器的動作選單設定 |
| [hotkeys.md](../../features/hotkeys.md#recorder)、[ui.md](../../ui.md#the-shortcut-recorder-callout) | 錄製狀態畫在欄位上方的提示框 | 啟動器中畫在對話框內，提示的內容相同 |

## 行為規則

- **R1 出現的項目**：啟動器主畫面中，設定頁能指定快速鍵的項目：app、系統設定、內建指令、快速動作、自訂指令、文字片段、系統動作、視窗指令、視窗佈局、房間、快速連結、捷徑、延伸功能與 Raycast 延伸功能的指令。從搜尋中隱藏但仍看得到的項目（例如用快速鍵叫出、等待參數的自訂指令）也有，因為隱藏不影響快速鍵。
- **R2 不出現的項目**：聊天預設組合、行程、「結束 Tinycast」、隨輸入文字產生的指令、沒有 Bundle ID 的 app、檔案、卡片、小工具與備援列；以及所屬功能已關閉、快速鍵不會生效的項目。
- **R3 名稱與位置**：沒有快速鍵時是「新增快速鍵…」（`Add Hotkey…`），已有時是「編輯快速鍵…」（`Edit Hotkey…`）。放在別名動作之後。用「新增」和別名的「新增別名…」一致（使用者決定）。
- **R4 對話框**：標題是「<項目名稱> 的快速鍵」。打開後立刻開始錄製，內容和設定頁的提示相同：等待時顯示範例，按住修飾鍵時顯示按下的鍵。已有快速鍵時，等待期間顯示目前的快速鍵，說明文字提示按 ⌫ 移除，並多一個「移除」按鈕。
- **R5 儲存**：按下可用的組合就儲存並關閉。單獨的功能鍵（例如 F5）、單一修飾鍵與連按兩下修飾鍵也可以，和設定頁相同。
- **R6 移除**：按 ⌫ 或「移除」就移除並關閉。
- **R7 取消**：Esc、「取消」或對話框失去焦點時，快速鍵不變。單獨按 ↵、空白鍵或字母等設定頁不接受的按鍵不會有反應，對話框維持開啟。
- **R8 已被使用**：顯示按下的組合與使用它的項目名稱，約 1.5 秒後恢復，對話框維持開啟，兩邊的快速鍵都不變。
- **R9 錄製期間**：Tinycast 的全域快速鍵暫停，關閉後恢復，不論以哪種方式關閉。
- **R10 項目消失**：錄製中項目被刪除、同步刪除、解除安裝，或所屬功能被關閉時，對話框關閉，不留下快速鍵。所屬分類改成不在啟動器顯示時也會關閉，原有的快速鍵不變。
- **R11 儲存之後**：啟動器維持開啟，搜尋文字不變，列上立刻顯示新的快速鍵，選取跟著同一個項目。原因：沒有搜尋文字時，設定了快速鍵的項目會離開「建議」，列的位置會改變。規則和別名動作的 [R8](2026-12-26-alias-action.md#行為規則)相同。
- **R12 缺少權限**：單一修飾鍵或連按兩下需要輔助使用權限。沒有權限時照常儲存，並以 HUD 提示要開啟的權限。原因：設定頁會在欄位上顯示警告，啟動器的列沒有，不提示就不知道為什麼按了沒反應。
- **R13 儲存位置**：和設定頁使用同一份快速鍵，備份與資料夾同步照現有的規則運作。

## 介面變更

| 模組 | 變更 |
|---|---|
| `EntryHotKeyCoordinator`（新增，`Features/Launcher/UI/`） | 決定動作是否出現與它的名稱、詢問、回報有沒有改變，以及 R12 的提示。由 `AppCore` 建立並持有 |
| `HotKeyRecordState`、`HotKeyRecordField`（新增，`Features/HotKeys/UI/`） | 對話框的錄製狀態與畫面 |
| `DialogController` | 新增 `recordHotKey(name:action:hotKeys:isAvailable:) async`；成為 key window 時開始錄製，關閉時結束 |
| `DialogAccessory` | 新增 `.hotKey(HotKeyRecordState)` |
| `ShortcutRecorderPopover` | 內部的 `State` 與計算它的函式改為模組內可用，讓對話框顯示相同的提示 |
| `AppActionsMenu.content` | 新增 `onEditHotKey` 參數，比照 `onEditAlias` |

```swift
@MainActor
final class EntryHotKeyCoordinator {
    init(
        hotKeys: HotKeyManager, appIndex: AppIndex,
        record: @escaping (
            _ name: String, _ action: HotKeyAction, _ isAvailable: @escaping @MainActor () -> Bool) async -> Void,
        warn: @escaping (_ message: String) -> Void)
    /// The action's title, nil for a row no hotkey can run.
    func actionTitle(for entry: AppEntry) -> String?
    /// Whether the hotkey changed.
    func editHotKey(of entry: AppEntry) async -> Bool
}
```

- 錄製、衝突檢查與寫入都沿用 `HotKeyManager.recordingAction` 與 `ShortcutCaptureSession`，不另外實作。
- 對話框以 observation 讀取 `isAvailable`，項目離開啟動器索引或快速鍵不再允許時就關閉。原因：資料夾同步、文字片段、app 與捷徑的刪除流程只處理已有快速鍵的項目，不會結束錄製。打開時就不在索引中的項目（R1 等待參數的自訂指令）只看是否仍允許。
- 在 `windowDidBecomeKey` 才開始錄製。原因：任何視窗失去焦點都會結束錄製，太早開始會被啟動器失去焦點的通知取消。
- 錄製期間把整個對話框登記為錄製區域。原因：錄製區域以外的點擊會結束錄製，「移除」按鈕會來不及執行。

受影響的消費者：

- `DialogAccessory` 的 exhaustive switch：`DialogRequest.claimsArrowKeys`、`DialogController.present` 的寬度、`DialogView`。
- `DialogView` 的按鈕提示：錄製時 ↵ 不會按下按鈕，改為 `esc` 與 `⌫`。
- `AppActionsMenu.content` 只有 `LauncherScreen` 一個呼叫端。
- `ShortcutRecorderPopover.State` 只有同一個檔案使用；設定頁的提示不變。
- `HotKeyManager` 的讀取端（啟動器的列、「建議」、資料夾同步、備份、設定視窗）依 `revision` 或 `UserDefaults` 更新，不修改。
- 儲存格式不變，沒有新增偏好設定，不需要遷移。

## 驗收範例

| 編號 | 規則 | 情境 | 預期 |
|---|---|---|---|
| E1 | R3、R5、R11 | 「Calculator History」沒有快速鍵，從動作選單選「新增快速鍵…」，按 ⌃⌥⇧F18 | 對話框關閉，啟動器仍開著，搜尋文字不變；按 ⌃⌥⇧F18 打開計算機歷史記錄 |
| E2 | R3、R4 | 接續 E1，再打開動作選單 | 顯示「編輯快速鍵…」；對話框顯示目前的組合與「移除」 |
| E3 | R6 | 接續 E2，按 ⌫；或按「移除」 | 快速鍵移除，動作變回「新增快速鍵…」 |
| E4 | R7、R9 | 已有快速鍵，打開對話框後按 Esc | 快速鍵不變，全域快速鍵恢復運作 |
| E5 | R7 | 打開對話框後按 ↵ 或字母鍵 | 對話框仍開著，沒有儲存 |
| E6 | R8 | 按下已指定給另一個項目的組合 | 顯示該項目的名稱，對話框仍開著，兩邊都不變；再按可用的組合就儲存 |
| E7 | R1 | app、系統設定、系統動作、視窗指令、快速連結、文字片段、Raycast 延伸功能的指令各一個 | 都有這個動作 |
| E8 | R2 | 行程、聊天預設組合、「結束 Tinycast」、打開輸入的網址，以及功能已關閉的項目 | 沒有這個動作 |
| E9 | R10 | 錄製中快速連結被刪除（包含從其他 Mac 同步來的刪除），不論原本有沒有快速鍵 | 對話框關閉，沒有留下快速鍵 |
| E10 | R7、R9 | 錄製中對話框失去焦點 | 對話框關閉，快速鍵不變，不再錄製 |
| E11 | R12 | 沒有權限時連按兩下 ⌥ | 已儲存，並提示要開啟的權限；一般的組合不提示 |
| E12 | R11 | 沒有搜尋文字，替「建議」的第一個項目設定快速鍵 | 它離開「建議」，選取仍在它上面，按 ↵ 打開它 |
