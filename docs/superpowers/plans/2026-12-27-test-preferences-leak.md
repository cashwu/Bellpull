# 單元測試留下設定檔：task 文件

這是測試的修正，不改變 app 的行為，沒有設計文件。完成時要符合[完成條件](../../tdd.md#6-完成條件)。

## 發現的問題（2026-12-27，M2 Max、macOS 27.3.1）

- 使用者的 `cfprefsd` 讀不到任何 app 的設定，Finder 也一樣；`~/Library/Preferences` 從 16:11 後約兩小時沒有檔案更新。設定頁改過的內容在重新啟動 app 後消失。
- 當時它開著 508 個 `~/Library/Preferences` 目錄。重新啟動 `cfprefsd` 後恢復正常，開著的目錄剩 4 個。
- 資料夾裡留著 1,394 個 `tinycast-tests-*.plist`，日期是 12 月 25 至 26 日：`folder-sync-A` 422 個、`folder-sync-B` 507 個、`folder-sync-C` 462 個、`content-folder` 3 個。
- 同一天在這台跑一次完整套件（分 4 片並行），剛結束時設定檔從 1,394 個增加到 2,389 個，之後再執行測試時減為 1,409 個。`ScratchDefaults` 的註解說明空的設定檔會在下一次執行時清掉，所以真正留下的是 15 個：`folder-sync-A` 3 個、`folder-sync-B` 6 個、`folder-sync-C` 5 個、`screenshots-screen` 1 個。`cfprefsd` 開著的目錄沒有增加，所以下面的推測還缺證據。
- 推測，還沒證實：單元測試以 `UserDefaults(suiteName:)` 建立大量暫時的設定，每個都讓 `cfprefsd` 多開一個目錄，直到達到檔案數上限。

- [ ] **T1** 找出原因並修正
  - 狀態：待實作；必要
  - 範圍：
    - [ ] 確認推測：跑測試前後，比較 `cfprefsd` 開著的目錄數與留下的設定檔數，先只跑資料夾同步的測試，再跑完整套件。推測不成立時停下來，向使用者說明
    - [ ] 找出 `ScratchDefaults` 為什麼沒有刪掉資料夾同步測試的設定檔
    - [ ] 修正後，跑完測試不留下設定檔，`cfprefsd` 開著的目錄也不會隨執行次數增加
    - [ ] 列出要清理的 `tinycast-tests-*.plist`，使用者同意後才刪除
  - 不含：app 的產品程式碼。查出 app 本身也會造成同樣問題時，停下來問使用者
  - 介面變更：無；預計只改 `Tests/TinycastTests/Support/ScratchDefaults.swift` 與使用它的測試
  - 注意：
    - 重現時不要讓 `cfprefsd` 達到上限，否則使用者的其他 app 也無法儲存設定。目錄數超過 300 就停止
    - 不自行重新啟動 `cfprefsd`，需要時請使用者執行
  - 依賴：無
  - 驗收：完整套件連跑兩次都通過；兩次之後都沒有新增的 `tinycast-tests-*.plist`，`cfprefsd` 開著的目錄數沒有持續增加
  - 驗證層級：單元測試與本機量測；不開視窗，不需要 end-to-end
