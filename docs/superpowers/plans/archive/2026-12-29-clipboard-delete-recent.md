# 刪除最近的剪貼簿項目：task 文件

設計見[刪除最近的剪貼簿項目](../../specs/2026-12-29-clipboard-delete-recent.md)，術語見 [glossary.md](../../specs/glossary.md)。完成時要符合[完成條件](../../../tdd.md#6-完成條件)。

- [x] **CB-T1** 刪除最近一段時間的項目
  - 狀態：已完成（2026-12-29）；選做
  - 來源：和 Raycast 比較（2026-12-28）；Raycast 的[說明](https://manual.raycast.com/clipboard-history)；使用者確認只放在動作選單、保留釘選、以最後一次使用的時間為準、刪除前先確認、最新的一筆再次使用時更新時間（2026-12-29）
  - 目的：剛拷貝過敏感內容時，一次清掉最近 5／15／30 分鐘或 1／24 小時的項目
  - 範圍：
    - [x] `ClipboardStore.deleteUnpinned(since:)`（R3、R5、R7、R8）
    - [x] `ClipboardRecentDeletion` 的流程與選單，接上 `ClipboardCoordinator`（R1、R2、R4、R6、R9）
    - [x] 再次使用或拷貝最新的一筆時更新時間（R10）
    - [x] 新字串與繁中翻譯
    - [x] end-to-end 案例放在新檔案
  - 不含：設計的「不做」
  - 依賴：無
  - 驗收：E1～E12
  - 驗證層級：
    - 單元測試：E1～E10、E12 與選單內容
    - end-to-end：E11，包含取消的負向情境。會操作桌面並搶走焦點，每次執行前先取得使用者同意
    - 完整驗證當迴歸
