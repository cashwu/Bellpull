# 術語表

各功能的術語與對應的程式碼名稱。命名衝突時以本表為準。標示「上游」的名稱來自原本的 Tinycast（abue-ammar/tinycast）。

## 資料夾同步

設計見 [2026-12-24-folder-sync.md](2026-12-24-folder-sync.md)。標「新增」的名稱在對應的 task 完成前不存在。

| 術語 | 程式碼名稱 | 意思 |
|---|---|---|
| 資料夾同步 | `FolderSync` | 透過使用者選的資料夾，在多台 Mac 之間同步內容的功能。介面英文為 Folder Sync |
| 同步資料夾 | `folderSyncFolder` | 使用者選的資料夾，由 Synology Drive 之類的工具負責傳送。沒有設定代表功能關閉 |
| Mac 檔案 | `FolderSyncDocument` | 一台 Mac 發布的 JSON 檔，包含它知道的所有項目與刪除記號。只有那台 Mac 會寫入 |
| 項目 | `FolderSyncItem` | 一筆可同步的內容，例如一個快速連結，或整份我的最愛清單。以來源與 key 識別 |
| 來源 | `FolderSyncSource`、`FolderSyncSourceID` | 一種內容的讀取與套用方式，以及它在檔案中的名稱。有些包裝既有的 `SyncSource`，後者只負責讀取與套用 |
| 內容版本 | `SyncVersion`（上游） | 內容的雜湊；內容相同，版本就相同 |
| 戳記 | `FolderSyncStamp` | 決定哪個版本勝出的資訊：種類、時間與 Mac 識別碼 |
| 既有內容 | `FolderSyncStamp.Kind.baseline` | 加入同步時就在這台 Mac 上、資料夾中沒有相同版本的內容，排序低於加入後的任何操作 |
| 操作 | `FolderSyncStamp.Kind.edit` | 加入同步後的新增、修改或刪除 |
| 刪除記號 | `FolderSyncItem.payload == nil` | 表示項目已被刪除的紀錄。檔案或項目不存在不代表刪除 |
| 本機版本 | `localVersion` | 最後一次讀到的本機內容的版本，用來判斷使用者是否改過 |
| 快捷鍵衝突 | `HotKeyConflict` | 同步來的按鍵在這台已被其他項目使用，或兩個同步項目使用相同的按鍵 |
| 加入 | `join`（上游用語） | 某個來源在這台 Mac 第一次、停用後再啟用，或換資料夾後，和資料夾中的內容合併 |
| 暫停 | `FolderSyncStatus.paused` | 同步資料夾不存在時的狀態。本機修改照常記錄，恢復後再發布 |
| 設定來源 | `SettingsFolderSyncSource`、`FolderSyncSourceID.settings` | 把設定格式中的一般設定逐項同步的來源，不含快捷鍵、別名與隱藏狀態。設計見 [2026-12-26-folder-sync-settings.md](2026-12-26-folder-sync-settings.md) |
| 隱藏項目 | `HiddenItemsSyncSource`、`FolderSyncSourceID.hiddenItems` | 在設定中取消顯示於啟動器的 app、系統設定面板、系統動作或內建指令 |
| 設定格式 | `SettingsFileKey`、`SettingsFileFormat`（上游） | 把每個設定寫成 JSON 的格式，資料夾同步的設定來源使用它。原本供 `~/.config/tinycast/settings.json` 使用，那個鏡像檔案已移除。其他設計文件說設定「進」或「不進」`settings.json` 時指這個格式，提到鏡像或磁碟上的檔案時指舊檔案。說明見 [settings-file.md](../../features/settings-file.md) |
| 等待清單 | `launcherWaitingRecords`（上游） | 舊版等 app 裝好才套用的快捷鍵、別名與顯示設定。現在只是留在偏好設定中的舊資料，不再讀寫 |
| 內容資料夾 | `ContentFolderKind` | 筆記或文字片段存放檔案的資料夾。選了同步資料夾時是其中的 `Notes` 與 `Snippets`。設計見 [2026-12-26-content-in-sync-folder.md](2026-12-26-content-in-sync-folder.md) |
| 帶入 | `ContentFolderMove.bring` | 把內容資料夾原本位置的檔案複製到同步資料夾，不覆蓋已有的檔案 |
| 切換 | `ContentFolderCoordinator` | 帶入完成後，把設定、文字片段的紀錄與 store 一起改到新位置 |
| 收尾 | `ContentFolderMove.finish` | 切換後補上最後一刻的修改，並把本機預設資料夾中已帶入的原檔移到垃圾桶 |
| 搬移紀錄 | `ContentFolderMove.Journal` | 每個檔案帶入到哪裡、是否完成的紀錄，讓中斷後能接續。做完後刪除 |

## 介面語言

設計與介面用詞的對照見 [2026-12-26-languages.md](2026-12-26-languages.md)。

| 術語 | 程式碼名稱 | 意思 |
|---|---|---|
| 介面語言 | `AppLanguage`（上游） | Bellpull 自己的介面使用的語言，只有英文與繁體中文。和系統語言（`SystemLanguages`）、聽寫語言（`DictationLanguage`）是不同的概念 |
| 英文原文 | `EnglishInterfaceText` | 介面文字翻譯成繁中之前的英文，由翻譯表反查，只用於搜尋。和啟動器內建項目自帶的 `englishName`（上游）用途相同，來源不同 |

## 原生延伸功能

| 術語 | 程式碼名稱 | 意思 |
|---|---|---|
| 原生延伸功能 | `BellpullKit` | 用 Swift SDK 編寫的獨立程序，由啟動器顯示畫面 |
| Hello World 範例 | `BellpullHello`、`HelloSession` | 開發者指定的範例執行檔，與範例及已安裝套件共用的工作階段型別 |
| 原生延伸功能套件 | `NativeExtensionStore` | 管理本機已簽章的執行檔與各次安裝的核准狀態 |
| 內建圖片處理 | `ImageModificationCommand`、`ImageBatch`、`ImageModificationSession` | BellpullKit 圖片指令及主程式管理的批次工作階段 |
| 內建 Safari | `SafariCommand`、`SafariSession` | BellpullKit 的 Safari 指令與主程式管理的搜尋和操作工作階段 |
| 內建 Speedtest | `SpeedtestCommand`、`SpeedtestCLI` | BellpullKit 測速指令、歷史資料與獨立 CLI 程序 |
| 內建 UUID Generator | `UUIDGenerator`、`UUIDCommand` | 隨 app 簽署的獨立程序與 BellpullKit 指令，沿用舊指令 ID 和紀錄 |

## Raycast 延伸功能

設計見 [2026-12-26-raycast-extensions.md](2026-12-26-raycast-extensions.md)。

| 術語 | 程式碼名稱 | 意思 |
|---|---|---|
| Raycast 延伸功能 | `RaycastExtension…` | 為 Raycast 撰寫、由 Bellpull 內的 JavaScript runtime 執行的 extension。介面英文為 Raycast Extensions |
| 原生 extension | `RetiredEntry` | 上游自己的 extension 格式，已移除。只剩舊資料中的 `extension-command:` 項目 ID，讀取時略過 |
| JS runtime | `RaycastExtensionRuntime`、`RaycastRuntime.generated.js` | 在 JavaScriptCore 中提供 React、`@raycast/api` 與 Node 相容層的程式；一個指令使用一個 context |
| Raycast 指令 | `RaycastExtensionCommand`、`AppEntry.Kind.raycastCommand` | extension 提供的一個可執行項目。項目 ID 是 `raycast-extension:<extension>/<command>` |
| 指令模式 | `RaycastExtensionCommandMode` | `view` 在面板顯示畫面，`no-view` 在背景執行到結束，`menu-bar` 顯示選單列圖示 |
| 背景更新 | `RaycastExtensionRefreshPolicy` | 宣告 `interval` 的指令定期重新執行。和更新 extension 版本不同 |
| 內建 extension | `RaycastBundledExtensions` | 建置結果放在 repo、隨 Bellpull 打包的 Raycast 延伸功能，不能移除，也不能安裝同名的其他版本。介面為「內建」，英文為 Built-in。設計見 [2026-12-27-bundled-raycast-extensions.md](2026-12-27-bundled-raycast-extensions.md) |
| 部署 | `RaycastBundledExtensions.deploy(into:)` | 功能開啟時，把內建 extension 從 app 複製到安裝位置，並移除已經不再內建的。和使用者操作的「安裝」不同 |
| 建置結果 | `Bellpull/Resources/RaycastExtensions/` | `ray` 把 extension 的原始碼轉成的 JS 與附帶檔案，Bellpull 直接執行。原始碼在 `RaycastExtensions/` |
| 內容版本（內建 extension） | `.tinycast-bundled` | 由建置結果的檔案算出，記在部署後的資料夾中，用來判斷要不要重新部署。和 extension 自己的版本號、資料夾同步的內容版本（`SyncVersion`）不同 |

## 別名

設計見 [2026-12-26-alias-action.md](2026-12-26-alias-action.md)。

| 術語 | 程式碼名稱 | 意思 |
|---|---|---|
| 別名 | `AliasStore`（上游） | 使用者替啟動器項目取的另一個名稱，搜尋時完全符合的排在最前面。每個項目最多一個。介面英文為 Alias |
| 動作選單 | `AppActionsMenu`（上游） | 在啟動器選到項目後按 ⌘K 打開的選單。介面英文為 Actions |
| 別名編輯 | `AliasCoordinator` | 從動作選單新增、修改或清除別名的流程 |

## 文字片段庫搜尋

規則與驗收範例見 [2026-12-27-snippet-library-search.md](../plans/archive/2026-12-27-snippet-library-search.md)。

| 術語 | 程式碼名稱 | 意思 |
|---|---|---|
| 文字片段庫 | `SettingsAnchor.snippetsLibrary`（上游） | 設定的「文字片段」頁中，列出所有文字片段的區段，包含停用的。和啟動器的「搜尋文字片段」畫面（`SnippetsStore.browserRows(matching:)`，只列啟用的）不同。介面英文為 Library |
| 文字片段庫搜尋 | `SnippetsStore.libraryRows(matching:)` | 依名稱、關鍵字與檔名篩選文字片段庫 |

## 搜尋截圖

設計見 [2026-12-27-screenshots.md](2026-12-27-screenshots.md)。名稱在對應的 task 完成前不存在。

| 術語 | 程式碼名稱 | 意思 |
|---|---|---|
| 搜尋截圖 | `Screenshots`、`CommandID.searchScreenshots`、`PaletteMode.screenshots` | 瀏覽所選資料夾中的圖片，並以檔名或圖中文字搜尋的功能。介面英文為 Search Screenshots |
| 截圖 | `ScreenshotImage` | 截圖資料夾中的任何圖片，不判斷是否真的由截圖產生。介面英文為 Screenshots |
| 截圖資料夾 | `screenshotFolders` | 使用者在設定中選的資料夾，包含子資料夾。和檔案搜尋的範圍（`fileSearchScopes`，上游）各自獨立 |
| 截圖庫 | `ScreenshotLibrary` | 讀取截圖資料夾、辨識文字並回答搜尋的唯一擁有者 |
| 截圖的預設動作 | `ScreenshotDefaultAction`、`screenshotDefaultAction` | ↵ 與點兩下執行的動作：貼上或拷貝到剪貼簿；⌘↵ 執行另一個。介面英文為 Default action |
| 尚未辨識 | `ScreenshotResults.pendingCount` | 還在等待辨識文字的截圖張數，不含重試後仍失敗的 |

## 啟動器的快速鍵動作

設計見 [2026-12-29-hotkey-action.md](2026-12-29-hotkey-action.md)。介面的繁中用「快速鍵」。

| 術語 | 程式碼名稱 | 意思 |
|---|---|---|
| 快速鍵動作 | `EntryHotKeyCoordinator` | 動作選單的「新增快速鍵…」與「編輯快速鍵…」，替選取的項目錄製全域快速鍵。介面英文為 Add Hotkey、Edit Hotkey |
| 錄製對話框 | `HotKeyRecordState`、`HotKeyRecordField` | 啟動器中錄製快速鍵的對話框。設定頁的錄製欄位是 `ShortcutRecorder`（上游） |

## 刪除最近的剪貼簿項目

設計見 [2026-12-29-clipboard-delete-recent.md](2026-12-29-clipboard-delete-recent.md)。

| 術語 | 程式碼名稱 | 意思 |
|---|---|---|
| 刪除最近的項目 | `ClipboardRecentDeletion` | 從剪貼簿的動作選單一次刪除一段時間內的項目，釘選的除外。介面英文為 Delete Recent Entries |
| 時間範圍 | `ClipboardRecentSpan` | 往回刪除多久，從 5 分鐘到 24 小時。和保留期限（`ClipboardRetention`，上游）不同 |
| 最後一次使用 | `ClipboardItem.createdAt`（上游） | 清單日期分組所用的時間：拷貝時記錄，之後依設計的 R3 與 R10 更新 |

## 重新命名剪貼簿項目

設計見 [2026-12-29-clipboard-rename.md](2026-12-29-clipboard-rename.md)。

| 術語 | 程式碼名稱 | 意思 |
|---|---|---|
| 名稱 | `ClipboardStore.names`、`ClipboardNames` | 使用者替剪貼簿項目取的名稱，在清單取代內容顯示，搜尋時和內容一起比對。每個項目最多一個，不影響貼上的內容。和啟動器的別名（`AliasStore`，上游）不同 |
| 重新命名項目 | `ClipboardRename` | 從動作選單或 ⌥⌘E 新增、修改或移除名稱的流程。介面英文為 Rename Entry。和修改內容的編輯項目（`ClipboardEditRunner`，上游）不同 |

## 聊天預設組合

設計見 [2026-12-28-chat-preset-launcher.md](2026-12-28-chat-preset-launcher.md)，快速鍵與深層連結見 [2026-12-30-chat-preset-hotkey.md](2026-12-30-chat-preset-hotkey.md)。

| 術語 | 程式碼名稱 | 意思 |
|---|---|---|
| 聊天預設組合（preset） | `ChatPreset`（上游） | 存好的 instructions、模型、effort 與工具，用來開始一個對話。介面英文為 Chat Presets。和處理選取文字的快速動作（`QuickAction`，上游）、視窗管理的快捷鍵預設組合（`WindowShortcutPreset`，上游）不同 |
| 聊天預設組合頁 | `SettingsTab.chatPresets` | 設定中管理 preset 的獨立頁面，由 AI 的開關控制是否可用。介面英文為 Chat Presets |
| 呼叫 | `ChatPresetCoordinator.startChat(presetID:)` | 從啟動器、快速鍵或深層連結執行 preset，打開套用它的空白對話，不送出訊息 |
| 再按一次 | `ChatPresetCoordinator.toggleChat(presetID:)` | 按下 preset 的快速鍵：呼叫它；最前面已是套用它、還沒有訊息的對話時改為關閉 |
| 套用 | `AIChatState.usePreset(_:)`（上游） | 把 preset 的內容複製到還沒有訊息的對話 |
| 開啟位置 | `ChatPreset.Surface`、`opensIn` | 呼叫後開在 AI 聊天視窗或快速 AI。介面英文為 Opens In。和決定對話要接續或重新開始的「Opens to」（`AIOpensTo`，上游）不同 |
| AI 聊天視窗 | `AIChatSurfacesState.window`（上游） | 獨立的對話視窗，可以拖入檔案。介面英文為 AI Chat，開啟位置的選項寫成 AI Chat Window |
| 快速 AI | `AIChatSurfacesState.quickAI`、`PaletteMode.ai`（上游） | 啟動器面板中的對話畫面。介面英文為 Quick AI |
| 字幕文字 | `SubtitleText` | 字幕檔移除序號與時間碼後的內容，附加到對話時保存與送出的都是它（[設計](2026-12-30-chat-subtitles.md)） |
| 從 Finder 送出字幕 | `SubtitleService`、`ChatPresetCoordinator.startSubtitleChat(files:)` | Finder 右鍵選單的「送到 Bellpull」：呼叫設定中指定的 preset（`AISettingsStore.subtitlePresetID`）並附上字幕檔，不送出訊息。設定的介面英文為 Subtitles from Finder |
| 附加選單 | `ChatAttachMenu`、`PaletteShortcut.attach` | 按 ⌘⇧A 打開，選擇要附加到對話的來源。介面英文為 Attach（[設計](2026-12-30-chat-safari-page.md)） |
| Safari 目前的網頁 | `SafariPageReader`、`SafariPageCoordinator` | Safari 最前面視窗的目前分頁。介面英文為 Current Safari Page |
| 網頁附件 | `WebPageText`、`AIAttachmentPolicy.webPageMIMEType` | 附加到對話的網頁標題、網址與文字，以文字附件保存。和模型自己搜尋的「網頁搜尋」（`aiWebSearch`，上游）不同 |
| 選取的文字（附件） | `SelectedTextAttachment`、`AIAttachmentPolicy.selectedTextMIMEType` | 從其他 app、筆記或 AI 聊天視窗的輸入區帶進對話的選取內容，以文字附件保存（[設計](2026-12-31-chat-selected-text.md)） |
| 針對選取的文字詢問 AI | `CommandID.askAboutSelection`、`SelectionChatCoordinator` | 讀取選取的文字，附加到快速 AI 的對話，等使用者提問。介面英文為 Ask AI About Selection。和執行固定指示的快速動作（`QuickAction`，上游）不同 |
| 螢幕截圖 | `ScreenCaptureTool`、`ScreenCaptureAccess` | 用 macOS 的框選畫面當場拍下的區域或視窗，直接附加到對話，不存檔。介面英文為 Screenshot。和「搜尋截圖」中截圖資料夾裡的圖片（`ScreenshotImage`）不同（[設計](2027-01-01-chat-screenshot.md)） |
| 針對螢幕截圖詢問 AI | `CommandID.askAboutScreenshot`、`ScreenshotChatCoordinator` | 拍下螢幕截圖，附加到快速 AI 的對話，等使用者提問。介面英文為 Ask AI About Screenshot |
| 螢幕錄製 | `ScreenCaptureAccess`、`SettingsAnchor.permissionsScreenRecording` | macOS 允許 app 取得畫面的權限，系統設定中稱為「螢幕與系統錄音」。介面英文為 Screen Recording |
| 對話的內容 | `ChatContent`、`ChatContentSource` | 從剪貼簿歷史、筆記或搜尋截圖帶進對話的一個項目，以及它的三種來源（[設計](2027-01-01-chat-content.md)）。和資料夾同步的「來源」（`FolderSyncSource`）不同 |
| 詢問 AI | `ChatContentCoordinator.ask(_:)` | 在清單中找到內容後，附加到快速 AI 的對話，等使用者提問。介面英文為 Ask AI |
| 挑選 | `ChatContentCoordinator.pick(from:for:)`、`PaletteState.chatPick` | 從對話的附加選單打開來源的清單，選一個項目附加到該對話。主要動作的介面英文為 Attach to Chat |
| 筆記的挑選清單 | `PaletteMode.notePicker`、`NotePickerSession` | 面板中只用來挑選的筆記清單。和筆記視窗的搜尋清單（`NoteSwitcherView`，上游）不同 |
| 暫時不在 | `FolderSyncOwners.Kind.switchable` | 別名或快速鍵所屬的項目因功能關閉或檔案無法讀取而讀不到，不是被使用者刪除。和 app 解除安裝後的「不在這台」（`.installed`）用同樣的方式恢復 |
| 留下的舊內容 | `FolderSyncStateStore.State.leftovers`、`FolderSyncSource.leftoverKeys()` | app 或系統設定面板不在這台，本機卻還留著的別名、快捷鍵或隱藏狀態。只記在本機，不寫入同步資料夾，app 裝回後不算使用者的操作。設計見 [2026-12-26-folder-sync-settings.md](2026-12-26-folder-sync-settings.md) 的 R28 |

## 用其他 app 打開檔案

設計見 [2026-12-29-file-open-with.md](2026-12-29-file-open-with.md)。

| 術語 | 程式碼名稱 | 意思 |
|---|---|---|
| 打開方式 | `FileOpenActions`、`OpenWithApps` | 動作選單中列出 app 的子選單，選擇後用該 app 打開檔案搜尋找到的檔案或資料夾。介面英文為 Open With。和快速連結儲存的 `openWithBundleID`（上游）不同，它只影響這一次 |
| 建議的 app | `OpenWithApps.suggested` | macOS 認為能打開該檔案的 app，預設 app 排第一 |
| 終端機 | `fileSearchTerminal`、`FileOpenCoordinator.terminal` | ⌘T 用來打開資料夾的 app。前者是使用者的選擇，後者是這台 Mac 實際使用的。介面英文為 Terminal |

## 切換視窗的視窗動作

設計見 [2026-12-29-window-switch-close.md](2026-12-29-window-switch-close.md)。

| 術語 | 程式碼名稱 | 意思 |
|---|---|---|
| 關閉視窗 | `WindowSwitchActions.close(_:)`、`PaletteShortcut.closeWindow` | 在切換視窗的清單中按下該視窗的關閉按鈕。和關閉 Bellpull 自己的面板不同。介面英文為 Close Window |
| 切換全螢幕 | `WindowSwitchActions.toggleFullScreen(_:)`、`PaletteShortcut.toggleFullScreen` | 對清單中選取的視窗切換全螢幕。和視窗管理的同名指令（`WindowCommand`，上游）不同，那個只作用在最前面的視窗。介面英文為 Toggle Fullscreen |
| 關閉狀態 | `WindowCloseProgress` | 按下關閉按鈕後的結果：還開著、正在詢問使用者，或已關閉 |
| 沒有視窗的 app | `WindowSwitchEntry.isWindowless` | 有 Dock 圖示、正在執行，但沒有可切換視窗的 app，在切換視窗的清單中自成一列（[設計](2026-12-31-window-switch-windowless.md)）。介面英文為 No open windows |
| 重新打開 app | `WindowSwitchControls.reopen` | 對執行中的 app 送出和點 Dock 圖示相同的要求，由 app 決定顯示哪個視窗；不會多開一個 app |

## 選單項目的使用紀錄

設計見 [2026-12-29-menu-item-ranking.md](2026-12-29-menu-item-ranking.md)。

| 術語 | 程式碼名稱 | 意思 |
|---|---|---|
| 選單項目的使用紀錄 | `AppCore.menuItemRanking`、`MenuItemUsage` | 在「搜尋選單列項目」執行過的項目、分數與搜尋文字，依 app 分開。前者是保存的紀錄，後者是它套用到目前選單的結果。和啟動器的排序紀錄（`AppCore.launcherRanking`，上游）各自獨立。介面英文為 Learned ranking |
| 常用 | `MenuItemUsage.frequent`、`MenuSearchSession.frequentCount` | 沒有輸入文字時，清單最上面的區段。和啟動器的「建議」（`LauncherSuggestions`，上游）不同。介面英文為 Frequently Used |

## 新增行程的表單

設計見 [2026-12-29-event-editor-fields.md](2026-12-29-event-editor-fields.md)。

| 術語 | 程式碼名稱 | 意思 |
|---|---|---|
| 行程草稿 | `EventDraft`（上游） | 表單目前的內容，按下建立前不寫入行事曆 |
| 選定的開始時間 | `EventDraft.chosenStart` | 使用者用「選擇日期與時間…」填的時間。沒有時用快選，從按下建立時起算 |
| 全天日期 | `EventDays`、`EventDraft.allDay` | 全天行程的開始與結束日期，結束當天包含在內。有值就是全天行程 |
| 可寫入的行事曆 | `EventCalendars`、`EventCalendar` | 能加入新行程的行事曆。和 `MeetingCalendar`（上游）不同，那個是設定頁用來選擇要顯示哪些行事曆的清單，包含唯讀的 |
| 上次選的行事曆 | `CalendarStore` 的 `lastEventCalendar` | 使用者上次在表單選過且建立成功的行事曆，每台 Mac 各自記住 |

## 從 macOS 文字替代匯入

設計見 [2026-12-29-text-replacement-import.md](2026-12-29-text-replacement-import.md)。

| 術語 | 程式碼名稱 | 意思 |
|---|---|---|
| 文字替代 | `TextReplacementImport` | macOS「系統設定 › 鍵盤」中的縮寫與內容，由系統擁有，Bellpull 只讀取。介面英文為 Text Replacement。和文字片段（`Snippet`，上游）不同 |
| 輸入碼 | `replace`（系統的欄位） | 文字替代的縮寫，匯入後成為文字片段的關鍵字（`Snippet.keyword`，上游） |
| 要匯入的項目 | `TextReplacementImporter.Offer` | 確認前整理出的清單：可以匯入的，以及因關鍵字已被文字片段使用或彼此重複而略過的 |

## 編輯已送出的訊息

設計見 [2026-12-29-edit-sent-message.md](2026-12-29-edit-sent-message.md)。

| 術語 | 程式碼名稱 | 意思 |
|---|---|---|
| 編輯訊息 | `AIChatState.edit`、`ChatEdit` | 把已送出的提問放回輸入區修改，送出後取代那則提問與之後的訊息。介面英文為 Edit Message。和重新產生回覆（`AIChatState.regenerate`，上游）不同，那個不改提問 |
| 收起來的內容 | `ChatEdit.draft`、`ChatEdit.attachments` | 開始編輯前輸入區已有的文字與附件，取消或送出後放回 |

## Claude 路線的網頁搜尋

設計見 [2026-12-30-claude-web-search.md](2026-12-30-claude-web-search.md)。

| 術語 | 程式碼名稱 | 意思 |
|---|---|---|
| 網頁搜尋 | `aiWebSearch`、`AIRequest.webSearch`（上游） | 所有路線共用的開關，讓模型在回答前搜尋網頁。介面英文為 Web Search |
| Claude 的網頁搜尋 | `ClaudeWebSearch` | 只開放 `claude` 內建的 `WebSearch` 工具，其他內建工具仍關閉 |
| 搜尋列 | `ChatSearch`（上游） | 回答中的一次搜尋與搜尋的文字 |
| 工具呼叫輪數 | `AIToolRounds`（上游） | 一則回答最多幾輪工具呼叫，Claude 的網頁搜尋也算在內。介面英文為 Tool call rounds |

## 告訴模型今天的日期

設計見 [2026-12-30-chat-date.md](2026-12-30-chat-date.md)。

| 術語 | 程式碼名稱 | 意思 |
|---|---|---|
| 日期行 | `AIDateLine` | 聊天指示中告訴模型今天日期、星期與時區的一行，只給沒有確認會自己提供日期的路線 |

## 搜尋對話內文

設計見 [2026-12-29-chat-content-search.md](2026-12-29-chat-content-search.md)。

| 術語 | 程式碼名稱 | 意思 |
|---|---|---|
| 片段 | `ChatSearchSnippet`、`ChatHistoryStore.snippet(of:matching:)` | 搜尋聊天記錄時，標題下顯示的符合處前後文字。和文字片段（`Snippet`，上游）不同 |
| 在對話中尋找 | `ChatFindState`（上游） | AI 聊天視窗的 ⌘F，在開著的對話中標示並逐一移動到符合處。介面英文為 Find in Chat |
| 帶入的搜尋 | `ChatFindState.carry(_:into:)` | 從側邊欄的搜尋結果打開對話時，自動放進「在對話中尋找」的文字 |

## 最近刪除的對話

設計見 [2027-01-01-chat-recently-deleted.md](2027-01-01-chat-recently-deleted.md)。

| 術語 | 程式碼名稱 | 意思 |
|---|---|---|
| 最近刪除 | `DeletedChat`、`ChatHistoryStore.deletedChats` | 已刪除但還能回復的對話。介面英文為 Recently Deleted |
| 刪除 | `ChatHistoryStore.delete(id:at:)`、`deleteAll(at:)` | 把對話移到「最近刪除」，內容還在 |
| 回復 | `ChatHistoryStore.restore(id:)` | 把對話從「最近刪除」移回。介面英文為 Restore |
| 永久刪除 | `ChatHistoryStore.erase(id:)`、`eraseAllDeleted()`、`purgeDeleted(at:)` | 從資料庫移除內容，救不回來。`purgeDeleted` 只處理超過 30 天的。介面英文為 Delete Permanently |

## 貼上上一則回覆

設計見 [2026-12-29-paste-last-response.md](2026-12-29-paste-last-response.md)。

| 術語 | 程式碼名稱 | 意思 |
|---|---|---|
| 可貼上的回答 | `AIChatState.pastableResponse` | 對話最後一則、已完成的回答，去掉建議選項。介面英文為 Last Response。和 `lastAssistantText`（上游）不同，那個給「拷貝上一則回覆」用，也包含失敗或產生中的回答 |
| ↵ 的動作 | `AIChatState.ReturnAction` | 快速 AI 按 ↵ 時停止、送出，或執行預設動作 |
| 快速 AI 的預設動作 | `QuickAIDefaultAction`、`quickAIDefaultAction` | 有可貼上的回答而輸入列空白時 ↵ 做什麼：貼上、拷貝或在 AI 聊天中繼續。介面英文為 Default action |

## 快速動作的結果接到 AI 聊天

設計見 [2026-12-30-quick-action-follow-up.md](2026-12-30-quick-action-follow-up.md)。

| 術語 | 程式碼名稱 | 意思 |
|---|---|---|
| 快速動作（Quick Action） | `QuickAction`（上游） | 處理選取文字的動作，例如摘要與改寫。介面英文為 Quick Actions |
| 結果面板 | `QuickActionPanel`（上游） | 顯示快速動作結果的浮動面板 |
| 追問 | `QuickActionFollowUp` | 從結果面板打開快速 AI，接著問這次的原文與結果。介面英文為 Continue in Chat。和把快速 AI 的對話移到視窗的「在 AI 聊天中繼續」（Continue in AI Chat，上游）不同 |

## 計算機的日期

設計見 [2026-12-29-calculator-dates.md](2026-12-29-calculator-dates.md)。

| 術語 | 程式碼名稱 | 意思 |
|---|---|---|
| 日期順序 | `CalcDateOrder` | 把上游寫好的英文日期格式轉成中文順序，用在顯示 |
| 日期改寫 | `CalcDateInput` | 計算前把中文日期與英文年份前的逗號改寫成上游讀得懂的寫法，並還原算式中的中文日期 |

## 計算機的換算

設計見 [2026-12-30-calculator-unix-dbm.md](2026-12-30-calculator-unix-dbm.md)。

| 術語 | 程式碼名稱 | 意思 |
|---|---|---|
| Unix 時間差 | `CalcUnixSpan` | 兩個沒有加上 `unix` 的 Unix 時間相差多久。10 位數是秒，13 位數是毫秒 |
| 訊號強度換算 | `CalcSignalPower` | dBm 與功率單位互相換算，0 dBm 是 1 mW |

## 每日筆記

設計見 [2026-12-30-daily-note.md](2026-12-30-daily-note.md)。

| 術語 | 程式碼名稱 | 意思 |
|---|---|---|
| 每日筆記 | `DailyNote` | 檔名是當天日期的一般筆記，例如 `2026-12-30.md`。打開它的指令英文為 Open Daily Note |

## 拷貝圖片中的 QR code 內容

設計見 [2026-12-30-clipboard-qr-code.md](2026-12-30-clipboard-qr-code.md)。

| 術語 | 程式碼名稱 | 意思 |
|---|---|---|
| 拷貝 QR code 內容 | `ClipboardQRCodeCopy` | 從剪貼簿的動作選單辨識圖片中的 QR code 並拷貝其內容。介面英文為 Copy Text from QR Code。和辨識圖中文字的拷貝文字（`copyImageText`，上游）不同 |
| QR code 辨識 | `ClipboardQRCodeReader` | 在 `ClipboardTextHelper` 程序中找出一張圖片的所有 QR code |

## 追問時的附件

設計見 [2026-12-30-chat-earlier-attachments.md](2026-12-30-chat-earlier-attachments.md)。

| 術語 | 程式碼名稱 | 意思 |
|---|---|---|
| 先前的附件 | `EarlierAttachments` | 對話中較早的提問所附的檔案，追問時在上限內重送。介面英文為 Earlier attachments。和這次新加、還沒送出的附件（`AIChatState.pendingAttachments`，上游）不同 |
| 附件註記 | `EarlierAttachments.Turn.note` | 有附件沒送出時，請求中告訴模型少了哪些檔案的一行 |

## 表單草稿

設計見 [2026-12-31-form-drafts.md](2026-12-31-form-drafts.md)。

| 術語 | 程式碼名稱 | 意思 |
|---|---|---|
| 表單 | `PaletteMode.isNativeEditor`（上游） | 啟動器面板中新增或編輯快速連結、文字片段、行程與自訂指令的畫面。不含延伸功能的表單 |
| 表單 session | `EditorSession` 與四個 `*EditorSession`（上游） | 一張打開過的表單目前的內容與焦點欄位 |
| 草稿 | `EditorDrafts.listed` | 內容改過而且還沒儲存，或儲存失敗的表單 session，只在記憶體。介面英文為 Drafts。和行程草稿（`EventDraft`，上游）不同，後者是行程表單的內容，不管有沒有改過 |
| 新增草稿、編輯草稿 | `EditorSession.itemID` | 前者的 `itemID` 是 nil，同一種表單可以有多份；後者對應一個已儲存的項目，每個項目最多一份 |
| 回到表單 | `PaletteState.returnsToForm`、`popToForm(pasting:)` | 剪貼簿歷史從表單打開時，貼上、拷貝或按 Esc 後回到那張表單 |
| 貼進表單 | `ClipboardFormPaste` | 剪貼簿歷史從表單打開時，把選到的項目貼進表單離開時的欄位。和一般的貼上（`Paster.paste`，上游）不同，後者貼到面板後面的 app |

## 從 Tinycast 遷移

設計見 [2027-01-01-bundle-id.md](2027-01-01-bundle-id.md)。

| 術語 | 程式碼名稱 | 意思 |
|---|---|---|
| 資料遷移 | `TinycastMigration` | 第一次啟動時，把舊 bundle ID 的資料與偏好設定複製到新的位置，並改寫其中的路徑。舊的內容不變 |
| 遷移流程 | `TinycastMigrationSession` | 遷移前後的詢問：結束執行中的舊版，以及失敗時再試一次 |

## 選擇音訊裝置

| 術語 | 程式碼名稱 | 意思 |
|---|---|---|
| 選擇音訊輸出裝置 | `SystemAction.ID.selectAudioOutput` | 開啟預設輸出裝置清單 |
| 選擇音訊輸入裝置 | `SystemAction.ID.selectAudioInput` | 開啟預設輸入裝置清單 |
| 音訊裝置清單 | `AudioDevicePicker` | 一次選擇操作的裝置、目前選項與離線紀錄 |
| 音訊方向 | `AudioDirection` | 輸入或輸出，決定預設裝置與本機紀錄的範圍 |

## 重新啟動最前方的 App

| 術語 | 程式碼名稱 | 意思 |
|---|---|---|
| 重新啟動最前方的 App | `SystemAction.ID.restartFrontmostApp` | 只對觸發當下的目標程序要求正常結束，確認結束後才重新開啟 |
| 重新啟動的目標程序 | `RestartableApplication` | 觸發指令時的單一執行個體，提供正常結束與結束狀態查詢 |

## AI 聊天的背景提示

| 術語 | 程式碼名稱 | 說明 |
|---|---|---|
| 背景提示 | `ChatBackgroundNotice` | AI 聊天視窗切到別的對話、關閉或最小化時，提示回答完成、失敗或需要工具授權的 HUD |
| MCP 工具授權 | `MCPToolPermissions` | 依伺服器信任與對話授權決定是否詢問，記住使用者允許的範圍 |

## 文字片段的手動展開

[設計](2027-01-01-snippet-clipboard.md) · [任務](../plans/archive/2027-01-01-snippet-clipboard.md)

| 術語 | 程式碼名稱 | 定義 |
|---|---|---|
| 手動展開 | `SnippetCoordinator.expandSnippet` 的 `automaticGeneration == nil` | 從啟動器、搜尋文字片段的貼上動作、文字片段快捷鍵或通過同意流程的深層連結要求插入。排除只拷貝與輸入關鍵字觸發的自動展開 |
| 展開結果 | `SnippetTemplateEngine.ExpansionResult.text` | 代入參數與其他預留位置後的完整純文字，游標位置另計 |
| 插入佇列 | `DeliveryQueue` | `TextInjector` 依序執行插入工作的共用佇列，手動展開的副本與插入屬於同一筆工作 |
