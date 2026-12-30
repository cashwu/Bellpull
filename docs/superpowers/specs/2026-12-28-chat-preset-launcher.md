# 從啟動器呼叫聊天預設組合：設計

狀態：使用者已確認範圍（2026-12-28）；獨立的設定頁面（AI-T9）、從啟動器呼叫（AI-T1）、開啟位置（AI-T2）與別名同步（AI-T3）已實作，並在繁中介面實機確認（AI-T4）。task 見 [2026-12-28-chat-preset-launcher.md](../plans/archive/2026-12-28-chat-preset-launcher.md)，術語見 [glossary.md](glossary.md)。

本文的「preset」指介面上的「聊天預設組合」（`ChatPreset`）。

## 要解決的問題

使用者另外開發了 Sift，因為當時的 Tinycast 不能「先寫好 prompt、指定模型，再用關鍵字呼叫」。上游後來加入了 preset，可以存 prompt、模型、effort 與工具，但入口只有一個：打開 AI 聊天視窗、開新的空白對話、再從輸入區的選單挑選。它不能從啟動器搜尋，也沒有別名，使用者甚至沒有發現這個功能。

例子：已經存了 preset「html comic」（Claude Sonnet，effort 為 high）。現在要用它，得先打開 AI 聊天視窗，開新對話，再從「預設組合」選單選它。期望是在啟動器輸入它的別名 `comic`，按 ↵，就打開已套用它的空白對話，再把檔案拖進去。

成功條件：在啟動器輸入 preset 的名稱或別名，按 ↵ 就能打開已套用它的 prompt、模型與工具的空白對話。

## 使用者的決定（2026-12-28）

- 這次只做從啟動器呼叫。Sift 的其他功能寫成待討論的 task（[docs/task.md](../../task.md)）。
- 呼叫後打開空白對話，不先詢問問題。原因：可能要先把檔案拖進對話；Raycast 也是這樣。
- 每個 preset 可以選擇開在 AI 聊天視窗或快速 AI，預設是 AI 聊天視窗。原因：只有視窗可以拖入檔案與貼上多行內容。
- 全域快捷鍵這次不做（之後以 [AI-T5](2026-12-30-chat-preset-hotkey.md) 加入）。
- 別名除了啟動器的動作選單，也能在設定的「聊天預設組合」頁編輯。
- 設定把聊天預設組合從 AI 頁獨立成一頁。原因：使用者會經常用到它，放在 AI 頁要往下捲才找得到。

## 不做

- **重做 preset 的儲存、編輯與模型選擇**：上游已有。
- **匯入 Raycast 的 preset**：使用者不需要。
- **在啟動器先填問題、以「別名 空格 問題」直接送出**：使用者選擇打開空白對話。後者還要改上游的搜尋排序。
- **全域快速鍵與深層連結**：另見[設計](2026-12-30-chat-preset-hotkey.md)。
- **在動作選單編輯 preset、從啟動器隱藏單一 preset**：不影響呼叫；不想要的 preset 可以刪除。
- **`{selection}`、`{clipboard}` 等變數**：處理選取的文字已有快速動作，剪貼簿可以在對話中貼上。
- **快速 AI 支援拖入檔案，或在其中挑選 preset**：需要拖檔案時選擇開在視窗。
- **Creativity（temperature）**：上游的 preset 與各服務都沒有這個設定，拿掉它仍能解決問題。
- **預設的 preset、內建的 preset**：使用者自己建立。
- **修改備援列（用…搜尋）**：它把輸入文字當成問題，和「打開空白對話」不同。
- **從 Sift 移入分段摘要、備份、對話匯入**：分段摘要在使用者的紀錄中從未觸發；備份已由資料夾同步與設定備份涵蓋；舊對話留在 Sift。

## 和上游文件的差異

上游文件不修改，以下以本文件為準：

| 上游文件 | 上游的描述 | fork |
|---|---|---|
| [ai.md](../../features/ai.md#chat-presets) | preset 只能從視窗輸入區的選單挑選，不能從啟動器 | 也能從啟動器呼叫 |
| [ai.md](../../features/ai.md#chat-presets) | preset 的欄位是名稱、圖示、instructions、模型與工具 | 多一個開啟位置 |
| [ai.md](../../features/ai.md#chat-presets) | 在設定 → AI 的 Chat Presets 區段管理，AI Chat 的「Add Chat Preset…」與「Manage Presets…」也打開那裡 | 在設定的獨立頁面管理，兩個項目都打開該頁（R21） |

## 行為規則

### 啟動器

- **R1 出現的條件**：AI 開啟時，每個 preset 是啟動器的一個項目，顯示它的名稱與圖示，自成「聊天預設組合」區段，排在快速動作之後、指令之前。AI 關閉，或 preset 檔案無法讀取時不出現。
- **R2 更新**：在設定新增、修改或刪除，以及資料夾同步帶來的變更，不用重新啟動就反映在啟動器。
- **R3 搜尋**：名稱、別名、學習排序與喜好項目沿用其他項目的規則。輸入分類名稱（英文 `Chat Presets` 或繁中「聊天預設組合」）列出全部 preset。preset 不出現在「建議」，和上游對 AI 指令的規則相同。
- **R4 別名**：動作選單的「新增別名…」沿用[現有的規則](2026-12-26-alias-action.md)。設定的「聊天預設組合」頁每一列也有別名欄，和快速動作的設定頁相同。
- **R5 刪除**：從設定刪除 preset 時，一併清除它的別名、喜好項目與學習排序。寫入檔案失敗時全部保留，並顯示錯誤。

### 開啟對話

- **R6 套用的內容**：打開的對話套用 preset 的 instructions、模型、effort 與工具，不自動送出任何訊息。規則和從輸入區選單挑選相同。
- **R7 新對話**：目標位置的對話已有訊息時開新對話，原本的對話留在歷史。還是空白對話時直接改用這個 preset，保留已附加的檔案；視窗輸入區打到一半的文字也保留。
- **R8 開在視窗**：啟動器關閉，AI 聊天視窗移到最前面，游標在輸入區，不論視窗原本是否開著、是否在其他 app 後面、焦點在哪裡。原本的對話還在回答時，繼續在背景回答。原本的對話已有訊息時，輸入區未送出的文字與附加的檔案會消失，和視窗的 ⌘N 相同。
- **R9 開在快速 AI**：留在啟動器面板，切換到快速 AI，搜尋文字清空。快速 AI 還在回答時，停止並儲存那個對話，和從啟動器直接問新問題相同。
- **R10 快速 AI 顯示 preset**：對話套用了 preset 時，輸入列顯示它的圖示與名稱，送出後仍顯示；名稱過長時縮短，滑鼠停留可看到全名。模型改成 Apple Intelligence 時不顯示。原因：快速 AI 目前沒有任何地方看得出套用了哪個 preset。
- **R11 沒有用到的 preset 不留下**：在快速 AI 套用 preset 後沒有送出訊息就離開，下次以快捷鍵、指令或沒有文字的 Tab 打開快速 AI 時，先移除這個 preset，保留已附加的檔案，再照「Opens to」的現有規則決定接續哪個對話；接續的對話本來就有的 preset 不受影響。用啟動器的快捷鍵恢復剛關閉的畫面時不移除。帶著文字按 Tab 是問新問題，照現有規則開新對話。
- **R12 移到視窗**：快速 AI 是套用了 preset 的空白對話時按 ⌘J，preset、目前的模型（可能已改選）與工具都帶到視窗：
  - 沒有附加檔案，視窗也是空白對話：沿用視窗的對話，視窗已附加的檔案保留，打到一半的文字接在視窗原有的文字之後，另起一行。
  - 其他情況：照現有規則把整個對話移到視窗，取代視窗目前的對話，結果和 R8 相同。
- **R13 Apple Intelligence**：preset 實際會使用的模型是 Apple Intelligence 時（沒有指定模型而預設模型是它，或指定的模型已不能用而退回它），不打開對話、不改變現有的對話，關閉啟動器並顯示對話框，說明 Apple Intelligence 無法使用這個 preset 的指示；按「打開設定」（預設按鈕）前往「聊天預設組合」頁，按「好」只關閉對話框。還沒有預設模型時，先照現有規則選出一個再判斷。原因：上游不會把 instructions 傳給裝置上的模型，打開後 preset 等於沒有作用；打開視窗時才選，會繞過這個判斷。使用者接著要去改設定，會自動消失的浮動訊息來不及讀。
- **R14 指定的模型不能用**：退回的預設模型不是 Apple Intelligence 時照常打開，模型選單顯示實際使用的模型，和上游相同。沒有任何可用模型時也照常打開，由對話畫面顯示現有的提示。

### 開啟位置

- **R15 設定**：preset 編輯畫面有「開啟位置」，選項是「AI 聊天視窗」（預設）與「快速 AI」。既有的 preset 沒有這個欄位，視為 AI 聊天視窗。
- **R16 適用範圍**：影響從啟動器、[全域快速鍵與深層連結](2026-12-30-chat-preset-hotkey.md)呼叫。在視窗輸入區的選單挑選時，仍套用在該視窗的對話。

### 設定頁面

- **R21 獨立頁面**：設定側邊欄的「AI」與「快速動作」之間有「聊天預設組合」頁，內容是原本 AI 頁的同名區段，AI 頁不再顯示它。AI 聊天視窗的「新增聊天預設組合…」與「管理預設組合…」、設定搜尋的結果都打開這一頁，`tinycast://settings/chat-presets` 也可以。
- **R22 AI 關閉時**：頁面仍在側邊欄，內容停用，最上方說明要先開啟 AI，並有按鈕前往 AI 頁。原因：AI 的開關在另一頁，只停用內容會看不出原因。

### 資料夾同步

- **R17 開啟位置**：跟著 preset 同步。沒有設定過的 preset，內容位元組和更新前相同，更新 Tinycast 不會被當成修改。還沒更新的 Mac 會忽略這個欄位：在那台修改 preset 後，開啟位置會回到預設；那台之後更新，也不會自動補上先前收到的開啟位置，要在那台重新選擇開啟位置並儲存。所以先更新所有 Mac，再設定開啟位置。原因：資料夾同步不重試已接受的版本（[R5](2026-12-24-folder-sync.md)），為這個一次性的情況改同步規則不划算。
- **R18 別名**：preset 的別名透過資料夾同步。因同步而刪除 preset 時，那台也清除它的別名。
- **R19 讀不到 preset 的期間**：Tinycast 在 AI 關閉時啟動，或 preset 檔案無法讀取時，這台的 preset 別名不算被修改或刪除；恢復後第一次讀到的別名不算操作，採用資料夾中的版本。
- **R20 安裝時機**：AI-T1 到 AI-T3 都完成後才安裝到日常版本。原因：只有 AI-T1 的版本會留下沒有同步紀錄的別名，之後更新時會被當成新的修改，蓋掉其他 Mac 的別名。

已知限制：preset 在另一台 Mac 被修改或刪除時，這台已經打開、還沒送出訊息的對話不會跟著改變。這是現有的行為，這次不改。

## 介面變更

| 模組 | 變更 |
|---|---|
| `ChatPreset` | 新增 `Surface`（`window`、`quickAI`）、`opensIn: Surface?`（`nil` 是視窗）、`entryIDPrefix`（`chat-preset:`）、`entryID` 與 `id(fromEntryID:)`，後三者比照 `CustomQuickAction` |
| `ChatPresetCoordinator`（新增，`Features/AI/Chat/UI/`） | 從啟動器使用 preset 的唯一擁有者：啟動器項目的更新、呼叫（R6–R9、R13、R14）、刪除與清理（R5）。R13 的對話框透過 `needsAnotherModel` 顯示，`report` 只用於刪除失敗。由 `AppCore` 建立並持有，依賴全部注入，不持有 `AppCore`，比照 `AliasCoordinator`，才能單元測試 |
| `ChatPresetStore` | 新增 `onChange`，寫入成功後呼叫，比照 `CustomQuickActionStore`。儲存前把 `.window` 整理成 `nil`（R17） |
| `AppEntry` | 新增 `Kind.chatPreset` 與 `init(_ preset: ChatPreset)`，`settingsOwner` 是 `.ai` |
| `AppIndex` | 新增 `setChatPresets(_:)` |
| `AISettingsStore` | 新增 `effectiveModel(for:)`：選擇的模型還能用就用它，否則用預設模型。從 `AIChatCoordinator.model(for:)` 與 `isReachable(_:)` 移入，兩者只用到這個 store，移入後才能單元測試 |
| `AIChatCoordinator` | `model(for:)` 改用 `AISettingsStore.effectiveModel(for:)`；`applyEnabled()` 通知啟動器項目更新；`deleteChatPreset(id:)` 移除，改由 `ChatPresetCoordinator` 執行；`showWindow` 可以要求游標回到輸入區（R8） |
| `AppWindowController` | 切換到前景改用 `NSApp.activate(ignoringOtherApps: true)`（R8）。共用這個類別的設定、指令輸出、歡迎導覽與支持視窗也一起改變 |
| `AIChatSurfacesState` | 新增 `startWindowChat(from:)`、`startQuickAIChat(from:)`（R7–R9）與 `dropUnusedQuickAIPreset()`（R11）；`continueQuickAIInWindow` 處理套用了 preset 的空白對話（R12），帶過去的是對話目前的 preset、模型與工具，不重新讀取 `ChatPresetStore` |
| `QuickAICoordinator` | `applyOpenPolicy()` 先呼叫 `dropUnusedQuickAIPreset()`（R11） |
| `AIScreen` | `headerAccessory` 在現有的標籤旁顯示 preset（R10） |
| `SettingsAction` | 新增 `deleteChatPreset(UUID)`，比照 `deleteCustomQuickAction` |
| `SettingsTab` | 新增 `chatPresets`，slug 是 `chat-presets`，排在 `ai` 之後（R21） |
| `SettingsAnchor.aiChatPresets` | 改名為 `chatPresets`，所屬頁面從 `.ai` 改為 `.chatPresets` |
| `FolderSyncOwners` | 新增 `chatPresets` 與 `Kind.switchable`。`kind(ofEntry:)` 與 `contains(entry:)` 要明確處理 preset：後者對沒有 `HotKeyAction` 的項目一律回傳 `true`。`Kind` 說明擁有者是否會自行消失再回來，`FolderSyncSession` 改用它判斷，不再直接比較 `.installed`（R19） |
| `AliasSyncSource`、`FolderSyncSession` | preset 讀不到時，本機留著的別名仍會讀出，並以既有內容記為不在本機。原因：AI 關閉時加入資料夾，或資料夾還沒有這個別名時，沒有紀錄就會在恢復後算成操作（R19） |

呼叫端用法：

```swift
@MainActor
final class ChatPresetCoordinator {
    init(
        presets: ChatPresetStore, chats: AIChatSurfacesState, appIndex: AppIndex, aliases: AliasStore,
        favorites: FavoritesStore, ranking: LauncherRankingStore, settings: AISettingsStore,
        isEnabled: @escaping () -> Bool,
        show: @escaping (ChatPreset.Surface) -> Void,
        needsAnotherModel: @escaping (ChatPreset) -> Void, report: @escaping (String) -> Void)
    /// Matches the launcher's rows to the store and the AI switch.
    func applyPresence()
    /// Settles a missing default model first, or opening the window would pick one after the check.
    func startChat(presetID: UUID)
    func remove(id: UUID)
}

// LauncherCoordinator.launch, before the palette hides: the preset decides whether it stays.
if app.kind == .chatPreset {
    guard let id = ChatPreset.id(fromEntryID: app.id) else { return }
    core.chatPresetCoordinator.startChat(presetID: id)
    return
}

// AppCore.start
chatPresets.onChange = { [weak self] _ in self?.chatPresetCoordinator.applyPresence() }

// SettingsProcessController.perform
case .deleteChatPreset(let id): core.chatPresetCoordinator.remove(id: id)
```

- 取捨：接受多一個 `AppEntry.Kind`（幾處 switch 要跟著改），換取獨立的區段與分類搜尋，也符合「啟動器分類依 `AppEntry.Kind`」的約束。
- 落選：把邏輯加在 `AIChatCoordinator`。它持有 `AppCore`，單元測試建不起來，也會加大與上游的差異。
- 落選：把 preset 做成 `.command` 或 `.quickAction` 的項目。前者的 ID 要對應固定的 `CommandID`，後者代表處理選取的文字，區段與動作名稱都不對。
- 落選：讓快速連結開啟 `tinycast://chat-preset/<id>`。使用者要替每個 preset 另外建立快速連結，改名與刪除也不會同步。
- 落選：保留 AI 頁的區段，另外加一個頁面。同一份清單有兩個入口，設定搜尋也會出現兩個結果。
- 落選：開啟位置另存在偏好設定。它會和 preset 分開，刪除、同步都要另外處理。

受影響的消費者：

| 消費者 | 處理 | task |
|---|---|---|
| `AppEntry.Kind` 的 switch：`descriptor`、`hotKeyAction`（回傳 `nil`）、`defaultIcon`、`LauncherCoordinator.launch` | 修改 | AI-T1 |
| `LauncherList` 的區段順序與 `AppIndex.publishEntries` 的順序 | 兩處以相同順序加入；漏加時編譯器不會提醒，只有 Debug 的 assert | AI-T1 |
| `EnglishInterfaceTextTests` 逐一檢查 `Kind.allCases` | 新字串要有英文與繁中 | AI-T1 |
| 主程式的 `reloadChatPresets()`、`applyEnabled()` | 重新整理啟動器項目 | AI-T1 |
| `ChatPresetsSection` 的刪除，目前在設定程序直接執行 | 改由主程式執行 | AI-T1 |
| `SettingsProcessController.perform` 的 switch | 修改 | AI-T1 |
| `AIChatCoordinator.model(for:)` 的呼叫端 | 不修改：行為不變，由既有測試與 E9 確認 | AI-T1 |
| `SettingsTab` 的 switch：`slug`、`title`、`systemImage`、`tint`、`SettingsSection.tabs`、`SettingsDetailView` | 修改；`tabs` 漏加時編譯器不會提醒，頁面不會出現 | AI-T9 |
| `SettingsSearchCatalog` | 加上頁面的項目，取代原本的「Chat Presets」區段項目；「Add Chat Preset」跟著移到新頁面 | AI-T9 |
| `AIChatCoordinator.showChatPresetSettings()`，目前固定打開 `.ai` 頁 | 改為打開新頁面 | AI-T9 |
| `AISettingsView` 的 `onAppear` 與 `onChange` 會更新已安裝服務的狀態 | 新頁面出現時與 AI 開關改變時也要更新，否則直接打開時，模型名稱與編輯畫面的模型清單可能不完整 | AI-T9 |
| `AppEntry.settingsOwner` 與 `CloudSyncCoordinator`、`FeatureSetup` 的 `.pane(.ai)` | 不修改：代表功能由 AI 的開關控制，不是設定所在的頁面。「建議」也依 `settingsOwner == .ai` 排除 preset | 無 |
| `chat-presets.json` 的既有資料 | 新欄位可省略，不需要遷移 | AI-T2 |
| `applyOpenPolicy()`、`AIScreen.headerAccessory` | 修改（R10、R11） | AI-T2 |
| `RecordFolderSyncSource.chatPresets`（payload 是整個 `ChatPreset`） | 開啟位置自動包含；加上刪除時清除別名 | AI-T2、AI-T3 |
| `FolderSyncOwners` 的建立處：`AppCore+FolderSync`、測試的 `FolderSyncMac` 與 `FolderSyncWiringTests` | 傳入 preset。`FolderSyncMac` 的 `ChatPresetStore` 目前固定視為開啟，改成依它的 AI 開關，並在開關改變時重新讀取，和 `AppCore` 相同 | AI-T3 |
| `ChatPreset.Stamp`、`ai-chats.sqlite3` | 不受影響：開啟位置不進對話 | 無 |
| 設定備份 | 不受影響：備份本來就包含所有別名、不含 preset | 無 |
| `settings.json` | preset 的別名不寫入，和自訂快速動作的 prompt 一樣屬於使用者內容 | 無 |
| `HiddenItemsSyncSource`、`HotKeySyncSource` | 行為不受影響：preset 不能隱藏；快速鍵由[後來的設計](2026-12-30-chat-preset-hotkey.md)加入。`syncsVisibility(ofEntry:)` 的 switch 要加上新的 `Kind`，回傳 `false` | AI-T3 |
| 喜好項目的同步 | 不受影響：和快速連結一樣同步 ID，對方沒有這個 preset 時不顯示 | 無 |
| `SyncEntryKey` | 不修改：資料夾同步喜好項目時也用它，但不認得的前綴會原樣保留；iCloud 同步在 fork 已停用 | 無 |

## 驗收範例

「html comic」指定 Claude Sonnet，預設模型是其他非 Apple Intelligence 的模型，除非另外說明。

| 編號 | 規則 | 情境 | 預期 |
|---|---|---|---|
| E1 | R1、R3、R4、R6、R8 | 「html comic」的別名是 `comic`。在啟動器輸入 `comic`，按 ↵ | 它是第一個結果；啟動器關閉，AI 聊天視窗是空白對話，顯示 preset「html comic」與 Claude Sonnet，沒有送出訊息 |
| E2 | R1 | 接續 E1，關閉 AI 後搜尋 `comic`；再開啟 AI | 關閉時沒有這個項目；開啟後又出現，別名仍在 |
| E3 | R2 | 主程式執行中，在設定新增 preset、改名、再刪除 | 每次都立刻反映在啟動器 |
| E4 | R3 | 輸入 `chat presets`；空白的啟動器 | 前者列出全部 preset；後者的「建議」沒有 preset，即使它最常使用 |
| E5 | R5 | 替 preset 設定別名並加入喜好項目，再從設定刪除它 | 三者都清除。檔案無法寫入時，preset、別名與喜好項目都保留 |
| E6 | R7、R8 | 視窗的對話正在回答，從啟動器呼叫 preset | 視窗換成新的空白對話；原本的回答在背景完成並存進歷史 |
| E7 | R7、R8 | 視窗是空白對話，已附加一個檔案、打了 `abc`，焦點在側邊欄的搜尋欄，從啟動器呼叫 preset，再直接打字 | 套用 preset，檔案與 `abc` 都還在；新打的字進入輸入區 |
| E8 | R13 | 預設模型是 Apple Intelligence，呼叫沒有指定模型的 preset；另一次啟動時沒有預設模型，Apple Intelligence 也不能使用，之後才變成可以使用 | 都不打開對話，現有的對話不變，顯示對話框 |
| E9 | R14 | preset 指定的服務已關閉，預設模型是 Codex | 打開對話，模型顯示 Codex |
| E10 | R9、R10、R15 | preset 的開啟位置是快速 AI，從啟動器呼叫 | 面板切換到快速 AI，輸入列空白並顯示 preset 名稱；送出訊息後名稱仍在 |
| E11 | R11 | 「Opens to」是新對話。接續 E10，沒有送出就關閉，再以指令打開快速 AI；另一次先附加檔案再關閉 | 都沒有 preset；檔案保留 |
| E12 | R12 | 接續 E10，打了 `abc` 後按 ⌘J。視窗原本是空白對話，已附加一個檔案、打了 `xyz` | 視窗套用同一個 preset，檔案還在，輸入區是 `xyz` 與 `abc` 兩行。按 ⌘J 前把模型改成 Opus 時，視窗顯示 Opus。視窗的對話已有訊息時，換成套用 preset 的空白對話，輸入區只有 `abc`，原本的對話留在歷史 |
| E13 | R15、R17 | 讀取沒有開啟位置欄位的 `chat-presets.json`；在編輯畫面不改任何內容就儲存 | 開在視窗；重新編碼後的內容和原本相同 |
| E14 | R16 | preset 的開啟位置是快速 AI，在視窗輸入區的選單挑選它 | 套用在視窗的對話 |
| E15 | R18 | A、B 都有同一個 preset，在 A 設定別名 `comic`；之後在 A 刪除 preset | B 先出現別名 `comic`；刪除後，B 的 preset 與別名都消失 |
| E16 | R19 | A、B 的別名都是 `comic`，偏好設定也同步，兩台都關閉 AI 並重新啟動。A 開啟 AI 並完成同步後，把別名改成 `html` 並同步；B 這段期間沒有同步，之後一次收到兩者 | 兩台的 AI 都開啟，別名都是 `html` |
| E17 | R19 | 接續 E16 的重新啟動之後、A 開啟 AI 之前，兩台各完成一次同步，再一起開啟 AI | 別名仍是 `comic` |
| E18 | R9 | 快速 AI 正在回答，呼叫開在快速 AI 的 preset | 原本的回答停止並存進歷史，畫面是新的空白對話 |
| E19 | R4 | 主程式執行中，在設定的別名欄替 preset 填 `comic`；再清空 | 立刻能用 `comic` 搜尋到；清空後找不到 |
| E20 | R17 | A 把開啟位置改成快速 AI | 已更新的 B 也變成快速 AI |
| E21 | R21 | AI 開啟，已有一個 preset。打開設定的「聊天預設組合」頁，再打開 AI 頁；另外從 AI 聊天視窗選「管理預設組合…」 | 新頁面列出該 preset，可以新增、編輯與刪除；AI 頁沒有這個區段；「管理預設組合…」打開新頁面 |
| E22 | R22 | AI 關閉，打開「聊天預設組合」頁，按前往 AI 頁的按鈕，開啟 AI 後回到這一頁 | 一開始內容停用並顯示說明；開啟後說明消失，內容可以使用 |

## 探針結果

除另外註明的測試與實機結果外，下列結論來自閱讀程式碼（`26aead3e`）。

- `FolderSyncSession.record` 對 `.library` 的項目，在擁有者不在時清掉本機版本，但不標記為暫時不在；恢復後內容若和資料夾不同，會記成一次新的編輯。快速連結與快速動作的 store 不受功能開關影響，所以沒有這個問題；preset 的 store 在 AI 關閉時啟動就不讀取，恢復後會讓舊別名蓋掉新的（E16）。執行中才關閉 AI 時，已讀取的 preset 仍在記憶體，不會發生。R19 因此需要 `Kind.switchable`。
- E16 的錯誤結果已由 AI-T3 先寫的失敗測試確認：照快速連結的規則處理時，兩台的別名都變回 `comic`。
- `ChatComposerTextView` 只在對話 ID 改變時取得焦點；沿用空白對話時 ID 不變，所以 R8 需要另外要求焦點，在 AI-T1 處理。
- 視窗在另一個桌面空間時，呼叫後會切換過去，焦點回到輸入區（AI-T4 實機確認）。
- 啟動器是不會讓 Tinycast 變成前景 app 的面板，所以按 ↵ 時前景仍是其他 app，而 `NSApp.activate()` 只是請求切換，macOS 可以拒絕。同一個探針版各呼叫 7 次：`activate()` 都沒有移到最前面，`activate(ignoringOtherApps: true)` 都有。因此 `AppWindowController` 改用後者。Apple 註明它將來會淘汰，macOS 移除它時要另找做法。

## 實作順序

AI-T9（獨立的設定頁面）→ AI-T1（啟動器呼叫，開在視窗）→ AI-T2（開啟位置、快速 AI、設定頁的別名欄）與 AI-T3（別名同步），兩者互不依賴 → AI-T4（繁中實機確認）→ 安裝到日常版本（R20）。前置功能都已在程式碼中。
