# 聊天預設組合的全域快速鍵：設計

狀態：使用者已確認範圍（2026-12-30），已實作並實機確認。task 見 [2026-12-30-chat-preset-hotkey.md](../plans/archive/2026-12-30-chat-preset-hotkey.md)，術語見 [glossary.md](glossary.md)。

本文的「preset」指介面上的「聊天預設組合」（`ChatPreset`）。「呼叫」的內容見[從啟動器呼叫](2026-12-28-chat-preset-launcher.md)，以下稱「啟動器設計」。

## 要解決的問題

已經能從啟動器以別名呼叫 preset，但每次都要先打開啟動器、輸入別名、按 ↵。常用的 preset 希望在任何 app 按一次快速鍵就打開。

例子：在 Safari 看到一張圖，按 ⌃⌥C，就出現已套用「html comic」的空白對話，把圖拖進去即可。

成功條件：替 preset 設定快速鍵後，在任何 app 按下就打開套用它的空白對話。

## 使用者的決定（2026-12-30）

- 最前面已是同一個 preset、還沒送出訊息的對話時，再按一次就關閉。
- 同時提供深層連結，從 Tinycast 以外開啟時先詢問。
- 快速鍵透過資料夾同步。

## 不做

- **連結帶入問題文字**：呼叫 preset 一律打開空白對話，和啟動器相同。
- **快速鍵送出選取的文字**：處理選取文字已有快速動作。
- **放進設定備份**：備份不含 preset，單獨還原快速鍵沒有對象。快速動作的快速鍵也不在備份。
- **放進 `settings.json`**：preset 是使用者內容，和別名相同。

## 和其他文件的差異

| 文件 | 描述 | 改為 |
|---|---|---|
| 上游 [ai.md](../../features/ai.md#chat-presets) | preset 沒有快速鍵與深層連結 | 都有。上游文件不修改 |

## 行為規則

- **R1 設定的位置**：啟動器的動作選單有「新增快速鍵…」與「編輯快速鍵…」，規則見[在動作選單設定快速鍵](2026-12-29-hotkey-action.md)；設定的「聊天預設組合」頁每一列也有快速鍵欄位。衝突檢查、錄製與儲存都和其他項目相同。
- **R2 按下**：和從啟動器呼叫相同（啟動器設計的 R6～R9、R13、R14）：依 preset 的開啟位置打開空白對話，不送出訊息。啟動器或其他畫面開著時也一樣。
- **R3 再按一次**：preset 的開啟位置正在最前面，顯示的是套用同一個 preset、還沒有訊息的對話時，關閉視窗或面板。已附加的檔案與打到一半的文字和平常關閉時一樣保留。對話已有訊息、套用其他 preset，或視窗在其他 app 後面時，照 R2。
- **R4 快速 AI 打到一半的文字**：沿用空白對話時保留；開新對話時清空。原因：快速 AI 可能正開著，先打字再套用 preset 不應該遺失文字，和視窗的 R7 一致；從啟動器呼叫時沒有這種文字。只適用於正在顯示快速 AI 時；從它進入對話歷史等畫面後才按下，輸入列是空白，打到一半的文字留在返回後的快速 AI。
- **R5 AI 關閉或 preset 讀不到時**：按下沒有反應，組合鍵交還給其他 app。設定留著，恢復後不用重新啟動就能用。
- **R6 刪除**：preset 刪除時一併清除快速鍵，包括同步而來的刪除。刪除失敗時保留。
- **R7 深層連結**：`tinycast://chat-preset/<id>`，從啟動器的動作選單或快速鍵欄位的右鍵選單拷貝。從 Tinycast 以外開啟時先詢問，可以選「永遠允許」；由快速連結開啟時不詢問。
  - 一律打開對話，不套用 R3。原因：點連結會讓 Tinycast 變成前景，原本在後面的視窗會被當成在最前面而關閉。
  - AI 關閉時顯示「已關閉」；preset 不存在或檔案無法讀取時顯示無法打開連結。
- **R8 資料夾同步**：快速鍵和別名一樣跟著 preset 同步，衝突照[現有規則](2026-12-26-folder-sync-settings.md)處理。還沒更新的 Mac 會忽略它，更新後自動套用。
- **R9 同步時讀不到 preset**：AI 關閉或 preset 檔案無法讀取的 Mac，不把快速鍵算成被修改或刪除，恢復後採用資料夾中的版本（同啟動器設計的 R19）。這段期間，它留著的快速鍵不會擋住同步而來、使用同一組合的其他項目。原因：這時快速鍵沒有作用，設定頁也沒有它可以修改，使用者無法自己解決衝突。

## 介面變更

| 模組 | 變更 |
|---|---|
| `HotKeyAction` | 新增 `chatPreset(id:)`，`defaultsKey` 是 `hotkey.chatPreset.<id>`，`entryID` 是 `ChatPreset` 的 `chat-preset:<id>`。連帶提供深層連結（R7） |
| `HotKeyManager` | 新增 `onToggleChatPreset`、`boundChatPresetIDs`（存在 `boundChatPresetIDs`）與 `removeChatPresetBindings(keeping:)`，後者比照 `removeSnippetBindings` |
| `ChatPresetCoordinator` | 新增 `toggleChat(presetID:)`（R2、R3）；`applyPresence()` 在 preset 讀得到時清除已刪除的 preset 的快速鍵（R6）。`init` 多了 `hotKeys` 與 `closeIfInFront`，`show` 多一個參數，表示是否沿用原本的對話（R4） |
| `FolderSyncOwners` | `kind(of:)` 與 `contains(_:)` 認得 `chatPreset`，回傳 `.switchable` |
| `HotKeySyncSource` | 讀不到的 preset 仍讀出快速鍵（R9），比照 `AliasSyncSource`；它們留著的快速鍵讓給同步而來的項目 |
| `RecordFolderSyncSource.chatPresets` | 多了 `hotKeys`，刪除時一併清除快速鍵 |
| `DeepLinkCoordinator` | preset 的連結呼叫 `startChat`，不經過 `HotKeyManager.perform`（R7） |

受影響的消費者：

- `HotKeyAction` 的 exhaustive switch：`HotKeyManager`、`AppCore.allowsHotKeyAction` 與 `hotKeyDisplayName`、`VisibilityStore`、`SetupFeature`、`DeepLinkConsentPolicy`、`FolderSyncOwners`。
- `AppEntry.hotKeyAction`：preset 不再是 `nil`。啟動器列上的快速鍵、動作選單、深層連結都由它推得。
- 設定程序：刪除 preset 已由主程式執行；快速鍵以現有的 `SettingsAction.setShortcut` 傳送。兩個程序來自同一個 app，不需要相容舊格式。
- 使用者設定：新增的鍵舊版會忽略，不需要遷移。
- iCloud 同步（`EntryShortcutSyncSource`、`SyncEntryKey`）：不修改，在 fork 已停用。

落選：深層連結開啟時也套用 R3。網頁連結會關掉它要打開的對話。

## 驗收範例

「html comic」開在視窗，「Sketch Pad」開在快速 AI，AI 開啟，除非另外說明。

| 編號 | 規則 | 情境 | 預期 |
|---|---|---|---|
| E1 | R1 | 在啟動器選「html comic」，從動作選單新增快速鍵 ⌃⌥⇧F18 | 列上顯示快速鍵，動作變成「編輯快速鍵…」；設定頁的欄位也顯示它 |
| E2 | R2 | 在其他 app 按「html comic」的快速鍵 | AI 聊天視窗移到最前面，是套用它的空白對話，游標在輸入區 |
| E3 | R3 | 接續 E2，再按一次；再按第三次 | 視窗關閉；第三次又打開，附加的檔案與打到一半的文字還在 |
| E4 | R3 | 接續 E2，送出訊息後再按 | 開新的空白對話，不關閉 |
| E5 | R3 | 視窗是套用「html comic」的空白對話，但在其他 app 後面；或視窗在最前面，但套用的是另一個 preset | 視窗在最前面，套用「html comic」 |
| E6 | R2、R3 | 按「Sketch Pad」的快速鍵兩次 | 快速 AI 打開並套用它，再關閉 |
| E7 | R4 | 快速 AI 是沒有套用 preset 的空白對話，打了 `abc`，按「Sketch Pad」的快速鍵；另一次快速 AI 的對話已有訊息 | 前者套用 preset，`abc` 還在；後者是新對話，輸入列空白 |
| E8 | R5 | 關閉 AI 後按快速鍵，再開啟 AI | 關閉時沒有反應，組合鍵沒有被攔截；開啟後可以使用 |
| E9 | R6 | 刪除有快速鍵的 preset；另一次檔案無法寫入 | 前者清除，同一組合可以給其他項目；後者保留 |
| E10 | R7 | 從其他 app 開啟「html comic」的連結，選「取消」；再開啟一次，選「執行一次」 | 前者不打開任何東西；後者打開套用它的空白對話 |
| E11 | R7 | 接續 E10，視窗已是「html comic」的空白對話，再開啟連結並允許 | 視窗在最前面，沒有關閉 |
| E12 | R7 | AI 關閉，或 preset 已刪除時開啟連結 | 前者顯示「已關閉」，後者顯示無法打開連結；都不詢問 |
| E13 | R8 | A、B 都有同一個 preset，在 A 設定快速鍵，之後在 A 刪除 preset | B 先出現同一個快速鍵；刪除後 B 的 preset 與快速鍵都消失 |
| E14 | R9 | 兩台都有快速鍵 1，都關閉 AI 並重新啟動。A 開啟 AI 後改成 2 並同步；B 之後開啟 AI | 兩台都是 2 |
| E15 | R9 | 接續 E14 的重新啟動，兩台各同步一次，再開啟 AI | 快速鍵仍是 1 |
| E16 | R9 | B 關閉 AI 並重新啟動；A 把快速鍵 1 從 preset 移給快速連結並同步 | B 的快速連結得到 1，沒有衝突；B 開啟 AI 後，preset 沒有快速鍵 |
