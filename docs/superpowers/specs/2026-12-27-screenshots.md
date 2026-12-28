# 搜尋截圖：設計

狀態：使用者已確認範圍（2026-12-27），已完成（2026-12-27）；預設動作的設定（SS-T5）已完成（2026-12-28）。task 見 [2026-12-27-screenshots.md](../plans/archive/2026-12-27-screenshots.md) 與 [2026-12-28-screenshot-default-action.md](../plans/archive/2026-12-28-screenshot-default-action.md)，術語見 [glossary.md](glossary.md)。

## 要解決的問題

使用者的截圖工具把圖片存在固定的資料夾，累積了幾千張。之後只記得圖裡有什麼字時，很難找回那一張。剪貼簿的圖片文字搜尋只涵蓋複製過的項目，檔案搜尋只比對檔名，而截圖的檔名多半是日期或亂數。

例子：記得某張截圖裡有「發票」和 `8080`，目前只能在 Finder 逐張看。

成功條件：在設定選好資料夾後，從 Tinycast 打開「搜尋截圖」，看得到這些資料夾裡的圖片，新的在前；輸入圖中的文字就能找到，並直接貼上或拷貝。

## 使用者的決定（2026-12-27）

- 功能比照 Raycast 的 Search Screenshots，資料夾在設定中選擇。
- ↵ 貼上，⌘↵ 拷貝；可以在設定對調（2026-12-28，R28）。
- 輸入多個詞時，每個詞都出現就算符合，不限順序與位置。
- 包含子資料夾。
- 可以用空白鍵預覽圖片，和 Finder 相同；打字途中按空白鍵仍輸入空格（R26）。

## 不做

- **判斷圖片是不是截圖**：所選資料夾裡的圖片全部列出。原因：範圍已由使用者選的資料夾決定，各截圖工具的命名也不同。
- **影片、螢幕錄影與 PDF**：需求是圖片。
- **自動刪除舊截圖、釘選**：不影響找圖；Tinycast 不應該刪除使用者的檔案。
- **`name:`、`text:`、`date:` 篩選語法**：檔名和圖中文字一起比對就能找到。
- **「貼上最新截圖」指令**：打開後第一張就是最新的，按 ↵ 即可貼上（R10）。
- **欄數、辨識模式的設定**：固定 4 欄；辨識方式和剪貼簿相同。
- **另外的文字辨識開關**：不辨識文字就只剩檔名可搜尋，解決不了問題。開啟功能就會辨識。
- **移到垃圾桶、用 app 打開、拷貝路徑、拷貝圖中文字**：「在 Finder 中顯示」之後都能做；拷貝後的截圖在剪貼簿歷史也能拷貝圖中文字。
- **下載只在雲端的檔案**：見 R3。
- **在啟動器主畫面直接列出截圖**：從「搜尋截圖」進入即可，避免一般搜尋混入圖片。
- **改善文字辨識的準確度**：沿用剪貼簿的辨識方式。大圖可能辨識成空白，見「探針結果」。

預設動作的選項也不包含快速查看與在 Finder 中顯示，它們已有自己的按鍵。

## 行為規則

### 圖片的範圍

- **R1 資料夾**：設定中可以加入多個資料夾，預設沒有。包含子資料夾；同一張圖片被兩個資料夾涵蓋時只出現一次。
- **R2 圖片**：依副檔名判斷，系統認定是圖片的檔案都列出。略過隱藏檔、隱藏資料夾，以及 `.photoslibrary` 這類套件的內容，也不跟隨所選資料夾裡面的符號連結。所選的資料夾本身是符號連結時，讀取它指向的資料夾。
- **R3 只在雲端的檔案**：內容還沒下載到這台 Mac 的檔案不列出，也不觸發下載；只在雲端的子資料夾不進入。以檔案系統的 dataless 標記（`SF_DATALESS`）判斷，讀取時比照 `FileIndexCrawler` 關閉自動下載。每張圖片辨識之前再判斷一次，因為排隊期間可能變成只在雲端。原因：辨識會讀取內容，等於把整個資料夾下載回來。
- **R4 無法讀取的資料夾**：資料夾不存在（例如外接磁碟沒接上）或沒有權限時，它的圖片不列出，其他資料夾不受影響；已辨識的文字保留，恢復後不必重做。設定頁在不存在或無法讀取的資料夾旁標示。子資料夾無法讀取時，同樣只略過它。
- **R5 更新**：圖片新增、修改、改名或刪除後自動更新，縮圖也一併更新。每次顯示「搜尋截圖」時也重新讀取一次，包含關閉後很快重新叫出、恢復原本畫面的情況。原因：磁碟重新接上或檔案下載完成時，不一定有通知。

### 畫面與搜尋

- **R6 排列**：格狀，一列 4 張，依建立時間由新到舊；讀不到建立時間時用修改時間。時間相同時依路徑排序，順序固定。沒有輸入文字時，依今天、昨天、本週、本月、更早分組，和剪貼簿歷史相同。
- **R7 搜尋**：以空白（含全形空白）分開的每個詞，都要出現在檔名（含副檔名）或辨識出的文字中；不同的詞可以分別出現在檔名與文字。不分大小寫、全形半形與重音符號。詞是連續的片段，例如「票號」符合「發票號碼」；`%`、`_` 等符號照字面比對；圖中被換行切開的詞不算符合。
- **R8 結果**：搜尋時不分日期，全部列在「結果」，仍依時間由新到舊，不限數量。
- **R9 尚未辨識**：搜尋時若還有圖片等待辨識，在結果標題旁顯示「還有 N 張尚未辨識」；沒有結果時，顯示在空白畫面的說明。原因：第一次辨識要一段時間，否則使用者會以為圖片不存在。
- **R10 選取**：
  - 重新打開畫面或搜尋文字改變時選第一張。關閉後很快重新叫出、恢復原本的畫面時，選取維持關閉前的位置，和其他畫面相同。
  - 同一次搜尋的列表因新圖片、刪除或辨識完成而改變時：
    - 選取在第一張，就一直選第一張。原因：剛截完圖立刻打開並按 ↵，要貼上的是最新那張。預覽開著時例外，改為跟著預覽的那張。原因：關閉預覽後按 ↵，要貼上的是剛才看的那張。
    - 選取在其他位置，就跟著同一張圖片；它已不在列表時，維持原本的序號，超出範圍就選最後一張。
  - 搜尋文字已改變而新結果還沒回來時，畫面保留舊結果，但 ↵ 與其他動作不執行。原因：否則會貼上不相關的圖片。
- **R11 空白畫面**：沒有設定資料夾時，說明要先加入資料夾，按 ↵ 打開設定頁。有資料夾但沒有圖片、所有資料夾都不存在或無法讀取，和搜尋沒有結果，各有自己的說明；無法讀取時請使用者檢查資料夾與權限。第一次讀取完成前不顯示「沒有圖片」。

### 動作

- **R28 預設動作**：在設定選擇「貼上」（預設）或「拷貝到剪貼簿」。↵ 與點兩下執行選擇的動作，⌘↵ 執行另一個。面板底部的動作名稱與 ⌘K 選單的按鍵標示都依設定顯示，選單中預設動作排第一。沒有設定資料夾時，↵ 仍打開設定頁（R11）。下面 R12、R13 標示的按鍵是預設值。
- **R12 貼上（↵、點兩下）**：關閉面板，把圖片貼到原本使用中的 app。剪貼簿同時放圖片內容（PNG）與檔案位置，和剪貼簿歷史貼上圖片的方式相同。不是 PNG 的圖片先轉成 PNG；轉換失敗時只放檔案位置。
- **R13 拷貝（⌘↵）**：內容和 R12 相同，只放到剪貼簿，不貼上。面板關閉並顯示「已拷貝」的提示。
- **R14 剪貼簿歷史**：貼上與拷貝的圖片都會進入剪貼簿歷史，和檔案搜尋的貼上檔案、拷貝檔案相同。
- **R15 快速查看（⌘Y）、在 Finder 中顯示（⌘F）**：按鍵和剪貼簿歷史相同。
- **R26 空白鍵預覽**：和 ⌘Y 打開同一個快速查看視窗。
  - 搜尋欄是空的（只有空白也算），就預覽選取的圖片。
  - 搜尋欄有文字時，用方向鍵或滑鼠選過圖片後才預覽（只有一個結果時，←→ 是在文字中移動，不算選過；按 ↑↓ 算）；還沒選過，或選過之後又改了文字，空白鍵就輸入空格。原因：要能輸入「發票 8080」這樣的多個詞。
  - 輸入法還在組字、搭配 ⇧⌥⌃⌘、⌘K 選單開著，或沒有圖片可以預覽時，空白鍵維持原本的作用。按住不放只算一次；一開始就是輸入空格的，按住會連續輸入。
- **R27 預覽開著時**：空白鍵、⌘Y 或 Esc 關閉預覽，焦點在預覽或面板上都一樣；⌘K 選單開著時 Esc 先關選單。方向鍵移動選取，移動方式和格狀畫面相同，預覽跟著換。選取因其他原因改變時（例如點了另一張，或圖片被刪除），預覽也跟著換；沒有圖片可選或搜尋文字改變時關閉。用 ⌘Y 或 ⌘K 選單打開的預覽也相同。用 Esc、空白鍵或 ⌘Y 關閉後，立刻打的字都進搜尋欄，不能遺失。例外：關閉動畫途中（約 0.2 秒）又要打開預覽時，忽略那次按鍵，原因是系統無法在動畫途中重新打開；點預覽的關閉鈕、全螢幕預覽，或焦點在預覽內的文字欄時，由系統關閉，動畫結束前打的字可能遺失；點關閉鈕後約 0.1 秒內按 Esc，面板會跟著關閉。
- **R16 檔案已不存在**：執行任何動作時檔案已不在，就顯示「檔案已移動或刪除」，不改動剪貼簿。寫入剪貼簿之前才做最後一次確認。
- **R25 等待期間的新動作**：讀取與轉換圖片時，使用者又貼上或拷貝另一張截圖，或剪貼簿已有新內容，就放棄前一次，不覆蓋剪貼簿，也不貼上。最後一次貼上或拷貝的截圖一定會完成，除非剪貼簿有了其他來源的新內容。

### 文字辨識

- **R17 時機**：在這台 Mac 上辨識，不傳到網路。使用者停止操作 2 秒後才開始下一張，一次一張，兩張之間停 0.25 秒，和剪貼簿的文字辨識相同。新的圖片先辨識。
- **R18 不重做**：結果存在本機，重新啟動後繼續使用。以路徑、檔案大小與修改時間判斷是否同一份內容；改變時舊的文字失效，重新辨識。圖片在辨識途中被改寫時，不存這次的結果。
  關閉功能或移除資料夾之前開始的辨識，結果一律丟棄，即使功能已重新開啟。
- **R19 失敗**：辨識失敗時隔 30 秒重試，連同第一次共 3 次；之後在這次執行期間不再試，也不計入 R9 的張數，仍可用檔名搜尋。辨識成功但沒有文字，視為完成。
- **R20 清除**：圖片已刪除，或已不在任何設定的資料夾之下時，刪除對應的文字。從設定的資料夾往下，成功讀到的某一層裡已經沒有通往這張圖片的檔案或子資料夾時，才算已刪除，所以整個子資料夾刪除或改名也會清除。那一層還在，但無法讀取或只在雲端時（R3、R4），保留文字。

### 設定與開關

- **R21 開關**：預設關閉。關閉時沒有指令、不讀取資料夾、不辨識，並刪除已辨識的文字；資料夾清單保留。正停在「搜尋截圖」時關閉，就回到啟動器；它在其他畫面底下時，也從返回的順序中移除。原因：文字可能含有私人內容，不再使用就不留下，和檔案搜尋的索引相同。
- **R22 開關不外帶**：開關不進備份、`settings.json` 與資料夾同步。原因：開啟代表同意在這台 Mac 讀取圖片內容，和剪貼簿的圖片文字搜尋相同。
- **R23 資料夾清單**：以 `~` 開頭的形式儲存，進備份與 `settings.json`，也透過資料夾同步，和檔案搜尋的範圍相同。另一台沒有的資料夾依 R4 處理。
- **R29 預設動作的儲存**：進備份與 `settings.json`，也透過資料夾同步到其他 Mac，和剪貼簿歷史的預設動作相同。啟動時，本機儲存的值不認得就使用「貼上」；備份或 `settings.json` 的值不認得時，保留目前的設定。
- **R24 辨識結果**：只留在這台 Mac，不進備份與同步，也不列入 Time Machine。

## 做法

新功能放在 `Tinycast/Features/Screenshots/`，上游的檔案只加接線。重用以下既有元件，不修改它們：

| 元件 | 用途 |
|---|---|
| `ClipboardTextWorker.extract(at:isPDF:executable:)`、`HelperExecutable.clipboard` | 以獨立程序辨識一張圖片 |
| `ClipboardTextIndexer.isSystemIdle` | 判斷使用者是否停止操作 |
| `FileSystemWatcher` | 監看資料夾 |
| `FileSearchScope` 的 `expand`、`abbreviate`、`normalize`、`contains` | 資料夾路徑的儲存與比較 |
| `PaletteGridGeometry`、`EmojiGridGeometry.horizontalMove`、`gridRowInteraction` | 格狀的鍵盤與滑鼠操作 |
| `DateBucket` | 日期分組 |
| `FilePreviewThumbnail` | 縮圖；關閉面板時已會釋放。它只以路徑與尺寸快取，所以圖片內容改變時呼叫 `purgePreviews()`，再重新載入 |
| `PaletteCoordinator.dismissForPaste()`、`Paster.pasteContents(into:)` | 貼到原本的 app |
| `PaletteState.removeScreen(_:)` | R21 的離開畫面 |
| `SearchNormalization.fold` | R7 的大小寫與全形半形處理 |

辨識出的文字存在 `Application Support/<bundle id>/Screenshots/`，內容可以重建，損壞時直接刪除重建。

## 介面變更

### 新模組

`ScreenshotLibrary` 是這些圖片與文字的唯一擁有者。讀取資料夾、監看、排程辨識、儲存文字與搜尋都藏在它後面，呼叫端只設定資料夾、送出搜尋文字並讀取結果。

```swift
/// One image under a chosen folder.
nonisolated struct ScreenshotImage: Identifiable, Equatable, Sendable {
    let url: URL            // id
    let createdAt: Date
    let modifiedAt: Date    // a rewritten image redraws
}

nonisolated struct ScreenshotResults: Equatable, Sendable {
    let query: String               // trimmed; empty while browsing
    let images: [ScreenshotImage]   // newest first
    let pendingCount: Int           // images whose text is still to come
    let unreadableFolders: [URL]    // missing, or not allowed
}

@MainActor @Observable
final class ScreenshotLibrary {
    private(set) var results: ScreenshotResults?   // nil until the first read finishes
    /// nil turns the library off and deletes the recognized text.
    func apply(folders: [URL]?)
    func search(_ query: String)
    /// Reads the folders again.
    func refresh()
    /// Stops recognition when the app quits.
    func stop()
}

@MainActor
final class ScreenshotCoordinator {
    func applySettings()
    func show()
    /// Every time the screen comes up: reads the folders again and regroups by date.
    func screenOpened()
    func openSettings()
    /// What ↵ does; ⌘↵ does its alternate.
    var defaultAction: ScreenshotDefaultAction { get }
    func perform(_ action: ScreenshotDefaultAction, on image: ScreenshotImage)
    func paste(_ image: ScreenshotImage)
    func copy(_ image: ScreenshotImage)
    func toggleQuickLook(_ image: ScreenshotImage)
    /// False when the key should type a space.
    func handleSpace(isRepeat: Bool) -> Bool
    /// Esc. False when there is no preview to close.
    func closePreview() -> Bool
    /// An arrow pressed in the preview. False when the preview is not this screen's.
    func movePreview(_ delta: Int, axis: PaletteAxis) -> Bool
    func showInFinder(_ image: ScreenshotImage)
}

enum ScreenshotDefaultAction: String {
    case paste, copy
    var alternate: Self { get }
}

/// The one place that puts an image on a pasteboard: reads and converts off the main actor, then
/// checks cancellation, the file and the board again right before writing.
@MainActor
enum ScreenshotPasteboard {
    enum Outcome { case written, missing, superseded }
    static func write(_ url: URL, to pasteboard: NSPasteboard) async -> Outcome
}
```

`ScreenshotLibrary` 的初始化參數注入資料目錄、辨識函式、閒置判斷、等待函式與「檔案是否只在雲端」的判斷，供測試替換。

`ScreenshotCoordinator` 只持有一個貼上或拷貝的 task，新的動作先取消前一個，比照 `ClipboardCoordinator.textTask`；被取消的 `write` 回傳 `superseded`，不寫入。剪貼簿與 `write` 由初始化參數注入，讓測試使用獨立的剪貼簿並控制完成順序。

選取的跟隨由 `ScreenshotsScreen` 的 static 函式計算（輸入舊的選取與新舊結果），比照 `LauncherScreen.selection(following:from:in:)`，供單元測試使用。畫面觀察 `results` 的改變並套用，同時更新打開中的 ⌘K 選單。

分組函式注入日期的分類方式，預設為 `DateBucket(for:)`。原因：`DateBucket` 判斷今天與昨天時使用真實時鐘，測試無法指定日期（E31）。

呼叫端用法：

```swift
// AppCore: settings changed
screenshotCoordinator.applySettings()   // library.apply(folders: enabled ? expanded : nil)

// ScreenshotsPaletteObserver, on RootPaletteView: the query or the mode changed.
// Leaving clears the search, so its results do not flash on the way back in.
library.search(palette.mode == .screenshots ? palette.query : "")

// ScreenshotsScreen
var rows: [ScreenshotImage] { library.results?.images ?? [] }
func activate(at selection: Int) {
    if hasNoFolders { return coordinator.openSettings() }
    guard library.results?.query == trimmedQuery, let image = image(at: selection) else { return }
    coordinator.perform(coordinator.defaultAction, on: image)
}
```

取捨：接受剪貼簿與截圖各有一份排程與文字資料，兩者可能同時各辨識一張，換取不改上游的 `ClipboardStore` 與 `ClipboardTextIndexer`。

落選的做法：

- **把截圖當成剪貼簿項目存進 `ClipboardStore`**：會混入剪貼簿歷史，並受保留期限與同步影響；也要大改上游常改的檔案。
- **在檔案搜尋的索引加入圖中文字**：它的索引在獨立程序整份重建，涵蓋整個磁碟並需要完全取用磁碟權限；這個功能只需要幾個資料夾。
- **寫成 extension**：無法使用現有的辨識程式與閒置排程，也沒有背景監看。

### 既有介面

| 介面 | 變更 |
|---|---|
| `CommandID` | 新增 `searchScreenshots`（`command:search-screenshots`），名稱 `Search Screenshots`；不需要同意即可由連結執行 |
| `PaletteMode` | 新增 `screenshots` |
| `SettingsTab` | 新增 `screenshots`，slug `screenshots`，標題 `Screenshots`，排在檔案搜尋之後 |
| `AppSettings`、`AppSettingsKey` | 新增 `screenshotsEnabled`（預設 `false`）、`screenshotFolders`（預設空）與 `screenshotDefaultAction`（預設 `paste`） |
| `SettingsFileKey` | 新增 `screenshots.folders`、`screenshots.defaultAction` 與 `screenshots.commands`（指令的快速鍵與別名） |
| `SettingsBackup.SettingsData` | 新增選填的 `screenshotFolders` 與 `screenshotDefaultAction` |
| `PalettePanel` | 新增 `onSpace`，在輸入框收到空白鍵之前詢問；沒有設定或回傳 `false` 時照舊輸入空格；新增 `landsClickTakingKey`，預覽開著時點面板，第一下就選到圖片，其他畫面照舊只取得焦點 |
| `PaletteQuickLookController` | 新增 `onArrow`、`previewedURL` 與 `follow(_:)`。其他畫面打開的預覽，方向鍵照舊沒有作用。新增 `onClose` 與 `closes(on:)`：用 Esc、空白鍵或 ⌘Y 關閉時，立刻把焦點交還面板，不等動畫結束；所有畫面的預覽都相同，例外見 R27 |

### 受影響的消費者

- 沒有 `default` 的 switch：由編譯器找出，包含 `CommandID` 的名稱與圖示、`DeepLinkConsentPolicy`、`LauncherCoordinator` 執行指令、`PaletteMode`、`RootPaletteView.screen`、`SettingsTab`、`SettingsDetailView`、`SettingsFileSchema`、`SyncSettingScope`、`AppSettings` 的 `adopt`。
- 編譯器找不到、要手動加的：
  - `SettingsTab.ownedCommands`、`SettingsSection.tabs`
  - `SettingsSyncSource.launcherFeature`、`FeatureSetup.needsSetup`
  - `SettingsAnchor` 與 `SettingsSearchCatalog`
  - `SettingsBackup+Stores` 的匯出與匯入、`SettingsBackupCoverage`：資料夾列入備份欄位，開關列入 `deliberatelyExcluded` 並附原因
  - `RootPaletteView` 在搜尋文字、畫面與 `ScreenshotLibrary.results` 改變時的處理
  - `AppCore` 的 `paletteCoordinator.onScreenOpening`：每次顯示時重新讀取。不能放在 `ScreenshotCoordinator.show()`，因為 `showPalette` 恢復原本的畫面時不會經過它
  - `AppCore` 的啟動、設定追蹤與結束
- `SyncSettingScope`：`screenshots.folders` 為 `nil`，`screenshots.commands` 為 `hotkeysAndAliases`，`screenshots.defaultAction` 為 `otherSettings`。資料夾同步依既有規則會同步前者，不修改 `SettingsFolderSyncSource`。
- 已儲存的資料：只新增設定 key，舊備份沒有新欄位時不改變設定；不需要遷移。舊版 Tinycast 收到不認得的設定時，依資料夾同步的 R26 原樣保留。
- 既有測試：
  - 不改就會失敗：`SettingsFileTests.sectionsFollowSidebarOrder`（T2；`screenshots` 排在 `fileSearch` 之後）、`FolderSyncSettingsTests.everyKeySyncsOnce`（T3；加入 `screenshots.commands`）、`SettingsBackupTests.everyPreferenceIsClassifiedExactlyOnce`（T2；由 `SettingsBackupCoverage` 滿足）。
  - 加入新案例：`SettingsBackupTests` 的欄位清單與 `capabilityGrantsStayOutOfBackups`、`SettingsFileTests.capabilityGrantsHaveNoFileKey`、`CloudSyncTests.deviceSpecificSettingsStayOnTheirMac`（都在 T2）。
- 設定視窗是另一個程序，只寫 `UserDefaults`，主程式經由現有的 `reloadDefaultsStores()` 更新，不需要 `SharedDomain`。設定頁自己檢查資料夾能不能讀取，不從主程式取得。功能關閉時不檢查、不標示，也不讀取資料夾的自訂圖示（R21），因為資料夾清單可能由另一台同步過來，這台還沒同意讀取。
- 查過不受影響：Tab 的切換順序、⌘P 篩選、備援指令、精簡列的可選指令、帶文字的連結（`DeepLinkCoordinator.open(_:with:)` 對沒列出的指令回傳 `false`）、`ClipboardTextHelper`。`project.pbxproj` 使用同步資料夾，新檔案不必登記。
- 字串目錄：新增的介面文字補齊繁中。`Screenshots` 為「截圖」，`Search Screenshots` 為「搜尋截圖」。

## 驗收範例

除非另有說明，資料夾 `A` 有三張圖，由新到舊是 `a3.png`（文字 `Invoice 8080`）、`a2.png`（文字「發票號碼」換行 `port 8080`）、`a1.png`（沒有文字）。

| 編號 | 規則 | 情境 | 預期 |
|---|---|---|---|
| E1 | R1、R6 | 加入 `A`，打開搜尋截圖 | 依序列出 `a3`、`a2`、`a1` |
| E2 | R7、R8 | 全部辨識完成，搜尋 `invoice` | 只有 `a3` |
| E3 | R7 | 搜尋「票號 8080」 | 只有 `a2` |
| E4 | R7 | 搜尋 `a2 8080` | 只有 `a2`：一個詞在檔名，一個在文字 |
| E5 | R7、R11 | 搜尋「發票 9999」 | 沒有結果，顯示搜尋沒有結果的說明 |
| E6 | R1 | 同時加入 `A` 與它的上層資料夾 | 每張圖片只出現一次 |
| E7 | R2 | 資料夾裡有 `.mp4`、`.pdf`、`.hidden.png`、`X.photoslibrary/in.png`、`sub/b.jpg` | 只列出 `b.jpg` |
| E8 | R4、R20 | 辨識完成後 `A` 暫時改名，再改回來 | 改名期間不列出；改回後不重新辨識就能搜尋 `invoice` |
| E9 | R5、R10 | 用方向鍵選到 `a2` 後，`A` 新增一張更新的圖片 | 新圖片排第一，選取仍是 `a2` |
| E10 | R9 | 三張只辨識完 `a3`，搜尋「發票」 | 沒有結果，說明還有 2 張尚未辨識；`a2` 完成後不必重新輸入就出現 |
| E11 | R18 | 辨識完成後重新啟動 | 不再呼叫辨識；搜尋 `invoice` 仍找到 `a3` |
| E12 | R5、R18 | 畫面開著時 `a3.png` 被同名的新內容取代 | 縮圖換成新內容；搜尋 `invoice` 找不到，辨識後可用新文字找到 |
| E13 | R18 | 辨識 `a3` 的途中檔案被改寫 | 不存這次的文字，之後重新辨識 |
| E14 | R19 | 某張圖片每次辨識都失敗 | 連同第一次共試 3 次；其他圖片照常完成；尚未辨識的張數不含它 |
| E15 | R12、R14 | 選 `a3` 按 ↵ | 面板關閉；剪貼簿有 PNG 內容與檔案位置，沒有 Tinycast 的內部標記 |
| E16 | R12 | 選一張 HEIC 按 ↵；另一張副檔名是 `.heic` 但內容損壞 | 前者有 PNG 內容與檔案位置；後者只有檔案位置 |
| E17 | R16 | 畫面開著時 `a3` 被刪除，立刻按 ↵ | 顯示提示，剪貼簿不變 |
| E18 | R21 | 辨識完成後關閉功能 | 正停在搜尋截圖時回到啟動器；找不到「搜尋截圖」指令，辨識出的文字已刪除；再開啟時資料夾清單還在 |
| E19 | R20 | 從設定移除 `A` | `A` 的圖片不列出，對應的文字已刪除 |
| E20 | R22、R23 | 匯入含有資料夾清單與 `screenshotsEnabled` 的備份 | 資料夾清單套用，功能維持關閉 |
| E21 | R11 | 功能開啟但沒有資料夾，打開搜尋截圖並按 ↵ | 顯示加入資料夾的說明，↵ 打開截圖設定頁 |
| E22 | R3、R20 | 資料夾裡有只在雲端的圖片與子資料夾；另一張已辨識的圖片之後變成只在雲端，再下載回來 | 只在雲端時不列出，也沒有開始下載；下載回來後不必重新辨識 |
| E23 | R10 | 新截圖還沒讀到時打開畫面，讀到後沒有按方向鍵就按 ↵ | 貼上新截圖。若先用方向鍵選到第二張，新截圖出現後選取仍是原來那張 |
| E24 | R10 | 輸入 `invoice`，結果回來之前按 ↵ | 不貼上，畫面不關閉；結果回來後選第一張 |
| E25 | R18、R21 | 辨識 `a3` 的途中關閉功能，或移除 `A`，再立刻恢復 | 途中那次的文字不寫入，恢復後重新辨識 |
| E26 | R25 | 貼上一張需要轉換的 HEIC，轉換完成前拷貝了別的文字 | 剪貼簿仍是那段文字，沒有貼上圖片。若是接著拷貝另一張轉換較慢的 HEIC，最後剪貼簿是後者 |
| E27 | R4、R11 | 唯一的資料夾存在，但沒有讀取權限 | 畫面說明無法讀取並請使用者檢查權限；設定頁標示該資料夾 |
| E28 | R5 | 打開搜尋截圖後關閉面板，新增圖片，再用啟動器快速鍵恢復這個畫面 | 看得到新圖片；關閉前選第一張就選新圖片，選其他張就仍是那一張 |
| E29 | R20 | 辨識完成後，`A` 的一個子資料夾變成無法讀取，再恢復；另一個子資料夾整個刪除 | 前者恢復後不必重新辨識；後者的文字已刪除 |
| E30 | R7 | 搜尋「發票　8080」（全形空白）；搜尋 `%` | 前者只有 `a2`；後者沒有結果 |
| E31 | R6 | 昨天看過的「今天」分組，圖片沒有變，今天再打開 | 那些圖片列在「昨天」 |
| E32 | R26 | 打開畫面後按空白鍵，再按一次 | 預覽 `a3`，搜尋欄仍是空的；第二次關閉預覽 |
| E33 | R26 | 輸入「發票」後按空白鍵，再輸入 `8080` | 搜尋欄是「發票 8080」，沒有打開預覽 |
| E34 | R26 | 輸入 `a`，按 → 選到 `a2` 後按空白鍵；關閉後再輸入 `2`，按空白鍵 | 第一次預覽 `a2`；第二次輸入空格 |
| E35 | R27 | 預覽 `a3` 時按 →，再按空白鍵與 ↵ | 預覽換成 `a2`，關閉後貼上的也是 `a2` |
| E36 | R10、R27 | 預覽第一張 `a3` 時出現新圖片 `a4`，之後 `a3` 被刪除 | 出現新圖片時預覽與選取仍是 `a3`；刪除後兩者換成同一張其他圖片 |
| E37 | R27 | 預覽 `a3` 時按 Esc、空白鍵或 ⌘Y 關閉，不等待就輸入 `invoice` | 搜尋欄是 `invoice`，沒有漏字 |
| E38 | R28 | 預設動作設為「拷貝到剪貼簿」，選 `a4.png` 按 ↵，再按 ⌘↵ | ↵ 只拷貝並顯示「已拷貝」，不貼上；⌘↵ 貼上 |
| E39 | R28 | 分別選「貼上」與「拷貝到剪貼簿」，看面板底部與 ⌘K 選單 | 底部是選擇的動作；選單第一項是它並標示 ↵，第二項是另一個並標示 ⌘↵ |
| E40 | R28、R29 | 沒有設定過；設為「拷貝到剪貼簿」後重新啟動；儲存的值不認得 | 依序是「貼上」、「拷貝到剪貼簿」、「貼上」 |
| E41 | R29 | 匯入含預設動作的備份；匯入沒有這個欄位的備份；在一台 Mac 變更 | 套用；不改變設定；另外兩台也變更 |

效能目標（這台 M2 Max，2,748 張真實圖片）：重新讀取資料夾低於 0.5 秒且不在主執行緒；搜尋從送出到結果更新低於 100 毫秒。各量 5 次，取中位數。移動選取時不重算分組：分組只在結果改變與顯示畫面時計算。原因：隔天打開時，圖片沒有變，但「今天」已經不同。

## 探針結果

2026-12-27，M2 Max、macOS 27.3.1。腳本與輸出在 `/tmp/shotprobe.tx9Z`，之後可能被系統清除。

| 問題 | 做法 | 結果 |
|---|---|---|
| 現有的辨識程式能不能用在真實截圖 | `sample.py`：從兩個資料夾隨機抽 25 張，另抽 15 張寬度 2000 px 以上，兩張並行 | 40 張都成功且有文字，沒有核對文字是否正確。隨機組平均 0.32 秒，大圖組平均 0.54 秒，最久 0.78 秒 |
| 中文與中英混排 | `gen2.swift`：自製圖片 | 中文、英文的行正確；中英混在同一行時，中文部分有錯字 |
| 有沒有成功但空白的情況 | `gen3.swift`：2880×1800、26 px 字、28 行 | 會回傳空白；減為 6 行、字放大為 40 px，或畫布改為 1440 px 寬（字大小不變）就正常。只把整張圖縮小仍是空白。真實截圖的抽樣沒有遇到，但大圖只抽 15 張，不能排除 |
| 讀取資料夾要多久 | `s/main.swift`：兩個資料夾共 2,748 張 | 約 60 毫秒；讀取整個 `~/Pictures` 約 34 毫秒，並略過照片圖庫 |
| 逐筆比對文字是否夠快 | `db.py`：SQLite 記憶體資料庫，每筆約 1.9 KB 的合成文字，兩個詞 | 2,750 筆 14 毫秒，20,000 筆 96 毫秒。目前的數量不需要全文索引；沒有包含 R7 的正規化，T1 以合成檔案量測時包含正規化，最慢 6 毫秒（M5 Max）；T4 以真實文字量測，中位數最慢 12 毫秒 |
| 以正式流程的 background 優先權辨識要多久 | `sample-bg.py`：同一批抽樣的 10 張，依序執行 | 平均 0.81 秒，最久 1.56 秒，當時電腦有其他工作 |

第一次辨識需要約 1 小時的閒置時間：T4 實測 2,748 張約 58 分鐘；抽樣 10 張量兩次，平均都約 1.03 秒，加間隔 0.25 秒推算是 59 分鐘。

T4 已確認（2026-12-27，數字見 [T4](../plans/archive/2026-12-27-screenshots.md)）：

- **有多少真實截圖會辨識成空白**：這種圖片依 R19 視為完成，無法用文字找到，也不會提示。寬度 2000 px 以上的 95 張中有 1 張（1.1%），低於 5% 的門檻，不改善辨識；全部 2,748 張中有 39 張（1.4%）。
- **效能目標**：讀取資料夾與搜尋都達標。
- **真實資料的記憶體與捲動**：快速捲動時 app 最高 204 MB；120 Hz 螢幕上，沒有碰到頂端或底端的兩段，畫面更新間隔最長 34 毫秒。

待驗證：

- **R3 對 iCloud Drive 以外的雲端資料夾是否有效**：這台沒有只在雲端的圖片，T4 也無法試。單元測試以注入的判斷涵蓋 E22；使用者有這種檔案時再確認。推翻時停下來由使用者決定是否限制支援的資料夾。
- **貼到常用 app 的結果**：剪貼簿同時放圖片與檔案位置沿用既有做法，使用者決定不在 T4 實機測試。日後發現結果不符時，調整 R12 並先問使用者。
