# 用其他 app 打開檔案、在終端機打開資料夾：設計

狀態：使用者已確認範圍（2026-12-29），已實作；還沒實機確認的項目列在 task 文件。task 見 [2026-12-29-file-open-with.md](../plans/archive/2026-12-29-file-open-with.md)，術語見 [glossary.md](glossary.md)。

## 要解決的問題

在檔案搜尋找到檔案後，↵ 只能用預設 app 打開。想用別的 app，或想在該資料夾執行指令時，要先在 Finder 顯示，再從 Finder 操作。

成功條件：選到檔案或資料夾後，不離開啟動器就能選 app 打開它，或在終端機打開它的資料夾。

## 不做

- **剪貼簿、搜尋截圖、快速連結等其他畫面**：這次只處理檔案搜尋的結果。
- **改變檔案的預設 app**：選 app 只影響這一次打開。
- **記住每種檔案上次選的 app**：清單順序由系統決定。
- **在終端機執行檔案或指令**：只打開資料夾。

## 和上游文件的差異

上游文件不修改，以下以本文件為準：[file-search.md](../../features/file-search.md#palette-and-actions) 的動作表沒有「打開方式」與「在終端機打開」，設定頁的說明也沒有終端機選項。

## 行為規則

- **R1 出現的地方**：檔案搜尋畫面，以及啟動器主畫面的檔案列（搜尋結果與喜好項目）。檔案與資料夾都有這兩個動作，在動作選單中排在「在 Finder 中顯示」之後。
- **R2 打開方式**：動作選單的子選單，列出 app。選擇後面板關閉，用該 app 打開檔案或資料夾本身。
- **R3 app 的順序**：分兩區，沒有內容的區不顯示。
  - 第一區是 macOS 認為能打開它的 app：預設 app 第一，其餘依系統的順序。
  - 第二區是啟動器索引中其餘的 app，依索引的順序（名稱）。
  - 同一個 app（bundle ID 相同）只列一次。第一區有多份時，依序選預設的那一份、啟動器索引中的那一份、系統列出的第一份。
- **R4 篩選**：打字時兩區一起搜尋。介面是繁中時，顯示中文名稱的 app 也能用英文名稱找到，和啟動器相同；只有啟動器索引中的 app 有其他名稱可以搜尋。
- **R5 在終端機打開**：資料夾打開它自己，檔案打開它所在的資料夾；打開後面板關閉。動作名稱寫出 app，資料夾是「在 Ghostty 中打開」，檔案是「在 Ghostty 中打開所在資料夾」。
- **R6 終端機的選擇**：在「檔案搜尋」設定頁從啟動器索引中的 app 選擇，預設是內建的「終端機」（`com.apple.Terminal`）。所選的 app 不在這台 Mac 時改用內建的終端機，設定值不變，設定頁會說明。
  - 不只列出終端機類的 app：macOS 沒有這種分類，「能打開資料夾的 app」也不一定包含終端機。
  - 所選的 app 必須支援打開資料夾，否則由該 app 決定結果。
- **R7 快捷鍵**：⌘O 直接打開 app 清單，⌘T 在終端機打開；動作選單開著時也有效。選到檔案以外的項目時不變：⌘O 仍打開行程，⌘T 沒有作用。在 ⌘O 打開的清單按 Esc，回到動作選單。
- **R8 失敗**：app 打不開時顯示和「打開檔案」相同的「無法打開」提示，附上系統的錯誤說明。
- **R9 備份與同步**：終端機的選擇進備份與 `settings.json`（`fileSearch.terminal`），因此也透過資料夾同步。它只是 bundle ID，不授予權限。

## 介面變更

| 模組 | 變更 |
|---|---|
| `OpenWithApps`（新增，Model） | 依 R3 排列 app |
| `FileOpenCoordinator`（新增） | 列出 app、選擇終端機、打開與失敗提示；系統操作由 `Host` 注入 |
| `FileOpenActions`（新增） | 兩個動作的選單項目與快捷鍵，`FileSearchActionsMenu` 加入它們 |
| `PopoverMenuItem` | 新增 `searchTitles`（預設空）：選單搜尋也比對、但不顯示的名稱 |
| `PaletteShortcut` | 新增 `openInTerminal`（⌘T） |
| `PaletteScreen` | 新增 `actionSubmenu(for:at:)`，預設 `nil`：快捷鍵要直接打開的子選單。`FileSearchScreen` 與 `LauncherScreen` 實作 |
| `RootPaletteView` | 快捷鍵先問 `actionSubmenu(for:at:)`，再交給 `perform` |
| `AppCore` | 建立 `fileOpenCoordinator` |
| `AppSettings`、`AppSettingsKey` | 新增 `fileSearchTerminal`（預設 `com.apple.Terminal`） |
| `SettingsBackup.SettingsData`、`SettingsBackupCoverage` | 新增選填的 `fileSearchTerminal` |
| `SettingsFileKey`、`SettingsFileSchema`、`SyncSettingScope` | 新增 `fileSearch.terminal` |
| `FileSearchSettingsView`、`SettingsSearchCatalog` | 新增終端機選項與搜尋項目 |

## 驗收範例

- **E1**：`notes.md` 的預設 app 是 Xcode，系統另外列出 TextEdit；索引有 Ghostty、TextEdit、Xcode。清單是 Xcode、TextEdit ｜ Ghostty。
- **E2**：系統列出 `/Applications/Capso.app` 與另一個資料夾中 bundle ID 相同的 Capso。清單只有索引中的那一份；預設 app 是另一份時，只列預設的那一份。
- **E3**：沒有 app 宣告支援的檔案，清單直接列出索引中所有的 app，沒有空的區。
- **E4**：在清單選 TextEdit，面板關閉，TextEdit 打開該檔案。
- **E5**：終端機是 Ghostty。選到 `~/Dev/app` 資料夾按 ⌘T，Ghostty 打開 `~/Dev/app`；選到 `~/Dev/app/a.txt` 按 ⌘T，Ghostty 也打開 `~/Dev/app`。
- **E6**：設定的 app 不在這台 Mac，動作顯示並使用內建的終端機，設定值不變。
- **E7**：選到檔案按 ⌘O，直接看到 app 清單；動作選單已經開著時也一樣。
- **E8**：選到指令按 ⌘O 或 ⌘T，畫面不變。
- **E9**：打開失敗時出現「無法打開 a.txt」與系統的說明。
- **E10**：終端機預設是內建的；選擇後重開仍保留，備份能還原，並同步到其他 Mac。沒有這一欄的舊備份不改變現有設定。
- **E11**：介面是繁中，在 app 清單輸入 `textedit`，找到「文字編輯」；輸入「文字」也找得到。
