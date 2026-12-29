# 在動作選單設定快速鍵：task 文件

設計見[在動作選單設定快速鍵](../../specs/2026-12-29-hotkey-action.md)，術語見 [glossary.md](../../specs/glossary.md)。完成時要符合[完成條件](../../../tdd.md#6-完成條件)。

- [x] **LN-T1** 在動作選單直接設定快速鍵
  - 狀態：已完成（2026-12-29）；選做
  - 來源：和 Raycast 比較（2026-12-28）；Raycast 的[說明](https://manual.raycast.com/command-aliases-and-hotkeys)；使用者確認在啟動器的對話框錄製、已被使用時拒絕、按下後立刻儲存（2026-12-29）
  - 目的：在啟動器選到項目就能設定快速鍵，不用到設定頁找
  - 範圍：
    - [x] `DialogAccessory.hotKey` 與 `DialogController.recordHotKey`（R4～R10）
    - [x] `EntryHotKeyCoordinator` 與在 `AppCore` 的接線（R1～R3、R12）
    - [x] `AppActionsMenu` 加入動作，`LauncherScreen` 在儲存後讓選取跟著項目（R11）
    - [x] 新字串與繁中翻譯
    - [x] end-to-end 案例放在新檔案
  - 不含：設計的「不做」
  - 依賴：無
  - 驗收：E1～E12
  - 驗證層級：
    - 單元測試：E2～E11 的判斷、儲存與對話框的按鍵
    - end-to-end：正向 E1、E3、E12，負向 E4、E6，以列上的按鍵確認結果。會操作桌面並搶走焦點，每次執行前先取得使用者同意
    - 實機：在其他 app 按下新的快速鍵真的會執行（E1、E4），以及繁中介面的對話框外觀。原因：XCUITest 的按鍵直接送給 app，不會觸發系統層的快速鍵；單元測試只確認有登記
    - 完整驗證當迴歸

## 實機確認

2026-12-29，使用者在 `Tinycast Dev`（介面繁中）操作，都正常；依使用者意見把「設定快速鍵…」改名為「新增快速鍵…」：

- [x] 替一個 app 設定快速鍵，切到其他 app 後按下，會打開該 app（E1）
- [x] 打開對話框後按 Esc，原本的快速鍵仍可使用（E4）
- [x] 對話框的標題、提示與按鈕顯示正常
