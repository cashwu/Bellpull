# 單元測試留下設定檔：task 文件

這是測試的修正，不改變 app 的行為，沒有設計文件。完成時要符合[完成條件](../../../tdd.md#6-完成條件)。

## 發現的問題（2026-12-27，M2 Max、macOS 27.3.1）

- 使用者的 `cfprefsd` 讀不到任何 app 的設定，Finder 也一樣；`~/Library/Preferences` 從 16:11 後約兩小時沒有檔案更新。設定頁改過的內容在重新啟動 app 後消失。
- 當時它開著 508 個 `~/Library/Preferences` 目錄。重新啟動 `cfprefsd` 後恢復正常，開著的目錄剩 4 個。
- 資料夾裡留著 1,394 個 `tinycast-tests-*.plist`，日期是 12 月 25 至 26 日：`folder-sync-A` 422 個、`folder-sync-B` 507 個、`folder-sync-C` 462 個、`content-folder` 3 個。
- 同一天在這台跑一次完整套件（分 4 片並行），剛結束時設定檔從 1,394 個增加到 2,389 個，之後再執行測試時減為 1,409 個。`ScratchDefaults` 的註解說明空的設定檔會在下一次執行時清掉，所以真正留下的是 15 個：`folder-sync-A` 3 個、`folder-sync-B` 6 個、`folder-sync-C` 5 個、`screenshots-screen` 1 個。`cfprefsd` 開著的目錄沒有增加，所以下面的推測還缺證據。
- 推測，還沒證實：單元測試以 `UserDefaults(suiteName:)` 建立大量暫時的設定，每個都讓 `cfprefsd` 多開一個目錄，直到達到檔案數上限。

## 在 M5 的量測（2026-12-27，macOS 27.3.1）

留下的設定檔：

- 資料夾同步的測試固定留下 14 個有內容的設定檔，數量和 M2 相同（A 3 個、B 6 個、C 5 個）。逐組執行的結果：

| 測試 | A | B | C |
|---|---|---|---|
| `FolderSyncAppTests` | 1 | 4 | 3 |
| `FolderSyncSettingsTests` | 1 | 1 | 1 |
| `FolderSyncShortcutTests` | 1 | 1 | 1 |

- `ContentFolderTests` 與 Session、Folder、Join、Merge、Wiring 各組沒有留下。`FolderSyncCoordinatorTests` 執行超過 75 秒仍未跑完，被中止，所以正常結束時會不會留下還不知道；測試被中止時也會留下設定檔。
- `ScratchDefaults` 只清理空的設定檔，有內容的會一直累積：開始前有 1,297 個，跑完截圖的測試後剩 316 個，都是有內容的。測試結束時為什麼沒有刪掉，還沒查出。

`cfprefsd` 開著的目錄：

- 會在測試期間暴增，之後回落，不是每次執行都永久增加。例如截圖的測試剛結束時從 1 個增加到 51 個，之後回到 1 個。
- 資料夾同步逐組依序執行時最高 214 個；分 4 片並行時約 5 秒就到 262 個，隨即中止，之後降到 4 個。
- 推測，還沒證實：M2 是並行執行時瞬間達到上限，之後無法恢復。

## 原因與修正（2026-12-27，M5、macOS 27.3.1）

- `cfprefsd` 為每個寫入過的設定多開一個目錄，約 10 秒後才關閉；只讀取不會。40 個設定就同時開著 40 個目錄。所以推測成立：短時間寫入的設定越多，越接近上限（每個 `cfprefsd` 512 個檔案）；跑得越快、分片越多，開著的越多。
- 空的設定檔：測試刪掉檔案後，`cfprefsd` 又把它寫回來。
- 有內容的設定檔：測試把抓住 `macs` 的 closure 存進其中一台 Mac（例如 `commandsThatLoadLateAreNotReadAsDeleted` 的 `onWait`），形成循環引用，`ScratchDefaults` 的 `deinit` 沒有執行。
- 修正：`ScratchDefaults` 改用只存在記憶體的 `UserDefaults`，不再經過 `cfprefsd`，所以這兩種檔案都不會產生。循環引用本身沒有修改，仍會留下暫存資料夾。
- 結果：完整套件連跑兩次（各分 5 片並行）都通過，3,932 項中 13 項依條件略過；設定檔維持 412 個，檔名完全相同；`cfprefsd` 開著的目錄最多 2 個與 12 個，結束後回到 1 個。
- 清理：使用者同意後，刪除 M5 上的 412 個舊設定檔。M2 上的還沒清理。

## Task

- [x] **T1** 找出原因並修正
  - 狀態：完成；必要
  - 範圍：
    - [x] 確認推測：跑測試前後，比較 `cfprefsd` 開著的目錄數與留下的設定檔數，先只跑資料夾同步的測試，再跑完整套件。推測不成立時停下來，向使用者說明
    - [x] 找出 `ScratchDefaults` 為什麼沒有刪掉資料夾同步測試的設定檔
    - [x] 修正後，跑完測試不留下設定檔，`cfprefsd` 開著的目錄也不會隨執行次數增加
    - [x] 列出要清理的 `tinycast-tests-*.plist`，使用者同意後才刪除
  - 不含：app 的產品程式碼。查出 app 本身也會造成同樣問題時，停下來問使用者
  - 介面變更：無；預計只改 `Tests/TinycastTests/Support/ScratchDefaults.swift` 與使用它的測試
  - 注意：
    - 重現時不要讓 `cfprefsd` 達到上限，否則使用者的其他 app 也無法儲存設定。目錄數超過 300 就停止
    - 修正前不要分片並行執行測試，各片開著的目錄會疊加。量測時每秒至少檢查一次目錄數
    - 不自行重新啟動 `cfprefsd`，需要時請使用者執行
  - 依賴：無
  - 驗收：完整套件連跑兩次都通過；兩次之後都沒有新增的 `tinycast-tests-*.plist`，`cfprefsd` 開著的目錄數沒有持續增加
  - 驗證層級：單元測試與本機量測；不開視窗，不需要 end-to-end
