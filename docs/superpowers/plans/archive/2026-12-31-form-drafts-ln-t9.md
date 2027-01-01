# 表單草稿（LN-T9）：task

設計見 [2026-12-31-form-drafts.md](../../specs/2026-12-31-form-drafts.md)。完成時要符合[完成條件](../../../tdd.md#6-完成條件)。後續的 LN-T10 見[從剪貼簿貼進表單](2026-12-31-form-drafts-ln-t10.md)。

- [x] **LN-T9** 保留沒儲存的表單內容，並列在啟動器
  - 狀態：已完成（2026-12-31）；必要
  - 來源：使用者回報在表單中打開剪貼簿歷史時內容消失，希望像 Raycast 一樣保留草稿，並能在啟動器打開或刪除（2026-12-31）
  - 目的：四種表單填到一半離開後，能從啟動器接著填或刪除
  - 範圍：
    - [x] `EditorSession` 與 `EditorDrafts`：什麼算草稿、排序、接續與移除（R1、R2、R6、R7）
    - [x] 四個 coordinator 改用 `EditorDrafts`，移除 `editorDidClose`（R2、R11、R12、R22）
    - [x] 啟動器的草稿區段、打開、刪除與動作選單（R3～R5、R8）
    - [x] 表單中捨棄草稿：⌃X、動作選單與確認（R8）
    - [x] 文字片段的儲存改由 `SnippetSaveRunner` 擁有（R9）
    - [x] 項目在草稿開始後改過的提示（R10）
    - [x] 離開表單後啟動器選取原本的列；重新打開面板時表單不全選（R2、R5）
    - [x] 新字串與繁中翻譯，並同步設計列出的參考文件與 `README.md`
  - 不含：剪貼簿歷史回到表單（LN-T10）；設計的「不做」
  - 介面變更：設計「模組與介面變更」的 `EditorSession`、`EditorDrafts`、四個 coordinator、`SnippetSaveRunner`、`*EditorScreen` 與 `*EditorView`、`PaletteFrame` 的列 ID、`PaletteWindowController` 的不全選、`LauncherScreen` 與 `LauncherList`，以及標示 LN-T9 的消費者
  - 依賴：無
  - 驗收：E1～E16、E29～E31
  - 驗證層級：
    - 單元測試（新增）：
      - `EditorDrafts` 搭配四種真正的 session：E2、E3 的保留、E6～E8 的接續、E16，以及 E9 的移除
      - `SnippetSaveRunner`：E12、E31
      - `SnippetEditorSession`：E14 的比對與換上目前的紀錄，搭配暫存資料夾的 `SnippetRepository` 確認儲存被拒絕或成功
      - `QuicklinkCoordinator`：E1、E4、E8、E10 與 E31 的捨棄條件、E11、E13、E15
      - `makeRows` 與 `PaletteState`：E1 的位置、E5、E9 的選取位置、E12 的選取、E29 的還原、E30 的全選判斷
    - end-to-end（新增）。原因：文字片段、行程與自訂指令的 coordinator，以及 `LauncherScreen`、`PaletteWindowController` 直接依賴 `AppCore`，單元測試無法建立，接線要在這一層驗證：
      - 正向：E1，接著在同一個案例關閉再打開面板並輸入文字（E30）、有兩份草稿時打開第二份再按 Esc 確認選取的列（E29）、在草稿列按 ⌃X（E9）。要設定 `popToRootTimeout`（做法同 `PaletteTests`），因為預設是關閉後立刻回到主畫面
      - 負向：E10，取消與確認捨棄；E9 的精簡模式收合時按 ⌃X，草稿還在
      - 接線：文字片段草稿離開後，從清單釘選該片段，再打開草稿並儲存；接著改寫測試資料夾中的檔案，打開另一份草稿確認提示（E14）。同一個案例確認自訂指令的提示（E13）
      - 依序打開快速連結、文字片段與自訂指令的表單，各改一個欄位後離開，確認三列都在（E3），並以連結帶入內容涵蓋 E7（讀取其他 app 的選取文字需要輔助使用權限，不在這一層測）
    - 使用者實機：行程表單改標題後按 Esc，從啟動器打開草稿、捨棄，再填一份並建立。用 `Tinycast Dev`，Claude 建置並說明步驟，使用者操作後告訴 Claude 結果。原因：打開行程表單需要系統的行事曆權限，end-to-end 執行時行事曆是關閉的
    - 自動測試到不了：E3 中「等回到主畫面的計時結束」以 `PaletteState.prepare` 代替；E16 在單元測試以 `isOffered` 代替設定開關；E12「寫入完成前離開」的畫面不變由 `SnippetCoordinator` 判斷，寫入太快，end-to-end 來不及離開，只以 `SnippetSaveRunner` 的單元測試驗證寫入與回報
    - 完整驗證當迴歸
  - 驗證結果（2026-12-31，macOS 27.3）：
    - 完整驗證通過；三輪 sub-agent review 成立的問題都已修正
    - end-to-end 通過，沒有略過：E1、E3、E7、E9、E10、E13、E14、E29、E30，共 11 個案例
    - 行程表單的實機確認還沒有結果記錄；使用者決定先標為完成
