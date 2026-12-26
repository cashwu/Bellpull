# 在動作選單編輯別名：task 文件

設計、規則與驗收範例見[設計文件](../specs/2026-12-26-alias-action.md)，術語見 [glossary.md](../specs/glossary.md)。每個 task 完成時要符合[完成條件](../../tdd.md#6-完成條件)。

順序：T1 → T2。

- [x] **T1** 啟動器的動作選單可以新增、修改與清除別名
  - 狀態：已完成（2026-12-27）；必要
  - 範圍：
    - [x] `DialogAccessory.alias` 與 `DialogController.editAlias`（R4、R6）
    - [x] `AliasCoordinator` 與在 `AppCore` 的接線（R1–R3、R5、R7）
    - [x] `AppActionsMenu` 加入動作，`LauncherScreen` 在儲存後讓選取跟著項目（R8）。不能沿用 `follow` 與 `reorderedEntryRows()`：它們沒有計入「打開網址」列與單獨列出的項目，使用建立時固定的 `entryStart`，並比對整個 `AppEntry`。做法見設計的 `followEdited`
    - [x] 三個新字串與繁中翻譯
    - [x] end-to-end 案例放在新檔案
  - 不含：設定頁、專屬清單畫面、快速鍵、動作選單的搜尋方式
  - 介面變更：設計「介面變更」的全部項目，以及列出的 switch 與呼叫端
  - 依賴：無
  - 驗收：E1–E14
  - 驗證層級：
    - 單元測試（新增）：E2–E8、E13 的判斷與儲存，對話框的確認與取消，E9–E11、E14 的選取計算（`selection`），E12 的條件（`stillShows`）
    - end-to-end（新增）：正向 E1、E9、E11，負向 E4、E10。E9 修改前先斷言目標不在第一列，選取以 ↵ 的結果確認。執行會操作桌面並搶走焦點，由 Claude 執行，每次執行前先取得使用者同意
    - 完整驗證當迴歸
- [ ] **T2** 在繁中介面實機確認
  - 狀態：待實作；必要。T1 已完成。用英文搜尋的部分依賴[用英文搜尋介面文字](archive/2026-12-26-english-search.md)的 T1，已完成
  - 範圍：
    - [ ] Claude 取得使用者同意後，在 `Tinycast Dev.app`（介面繁中）操作 E1–E4，並用注音輸入中文別名，確認選字時的 ↵ 不會送出
    - [ ] 動作選單輸入「別名」與 `alias` 都找得到這個動作
    - [ ] 結果記在本文件
  - 介面變更：無
  - 依賴：T1；`alias` 的部分依賴上述另一份計畫的 T1
  - 驗收：上列操作的實際結果符合預期
  - 驗證層級：實機。end-to-end 測試固定以英文啟動，也不使用輸入法
