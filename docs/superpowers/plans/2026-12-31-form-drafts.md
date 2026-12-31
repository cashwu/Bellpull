# 表單草稿與從剪貼簿貼進表單：task

設計見 [2026-12-31-form-drafts.md](../specs/2026-12-31-form-drafts.md)。完成時要符合[完成條件](../../tdd.md#6-完成條件)。

順序：LN-T9 → LN-T10。

- [ ] **LN-T9** 保留沒儲存的表單內容，並列在啟動器
  - 狀態：可開工；必要
  - 來源：使用者回報在表單中打開剪貼簿歷史時內容消失，希望像 Raycast 一樣保留草稿，並能在啟動器打開或刪除（2026-12-31）
  - 目的：四種表單填到一半離開後，能從啟動器接著填或刪除
  - 範圍：
    - [ ] `EditorSession` 與 `EditorDrafts`：什麼算草稿、排序、接續與移除（R1、R2、R6、R7）
    - [ ] 四個 coordinator 改用 `EditorDrafts`，移除 `editorDidClose`（R2、R11、R12、R22）
    - [ ] 啟動器的草稿區段、打開、刪除與動作選單（R3～R5、R8）
    - [ ] 表單中捨棄草稿：⌃X、動作選單與確認（R8）
    - [ ] 文字片段的儲存改由 `SnippetSaveRunner` 擁有（R9）
    - [ ] 項目在草稿開始後改過的提示（R10）
    - [ ] 離開表單後啟動器選取原本的列；重新打開面板時表單不全選（R2、R5）
    - [ ] 新字串與繁中翻譯，並同步設計列出的參考文件與 `README.md`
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
    - 自動測試到不了：E3 中「等回到主畫面的計時結束」以 `PaletteState.prepare` 代替；E16 在單元測試以 `isOffered` 代替設定開關
    - 完整驗證當迴歸

- [ ] **LN-T10** 從剪貼簿歷史貼進表單
  - 狀態：可開工（LN-T9 完成後）；必要
  - 來源：同 LN-T9
  - 目的：在表單中打開剪貼簿歷史，選一筆就貼進原本的欄位並回到表單
  - 範圍：
    - [ ] 從表單打開剪貼簿歷史時保留表單與選取範圍，離開時的返回路徑（R13、R20、R21，以及 R9 中表單在剪貼簿歷史底下的情況）
    - [ ] 貼上、純文字貼上與拷貝後回到表單（R14～R18）
    - [ ] 按鈕與選單文字（R19）
    - [ ] 停用功能時移除剪貼簿歷史底下的表單（R12）
    - [ ] 同步 `palette.md` 與 `clipboard.md`
  - 不含：依序貼上、其他畫面貼進表單；設計的「不做」
  - 介面變更：設計「模組與介面變更」的 `PaletteFrame` 的選取範圍、`PaletteState`、`PaletteCoordinator.navigate`、`PalettePanel`、`PaletteWindowController` 的關閉處理、`ClipboardFormPaste` 與 `ClipboardCoordinator`，以及標示 LN-T10 的消費者
  - 依賴：LN-T9。原因：回到表單需要 session 在表單卸載後仍存在
  - 驗收：E17～E28、E32～E34
  - 驗證層級：
    - 單元測試（新增），用私有剪貼簿，不碰使用者的剪貼簿：
      - `PalettePanel` 搭配真正的表單 view：E17、E18、E20、E21、E34。最先寫，確認焦點時序可行
      - `ClipboardFormPaste`：E17、E22～E24
      - `PaletteState`：E18、E19、E26、E27、E32、E33 的返回路徑
    - end-to-end（新增）：E17 是正向，E18 是負向，兩者都確認按鈕顯示「貼上」（E25 的前半），以深層連結打開剪貼簿歷史，項目用 `ClipboardHistoryTests.seedHistory` 的做法寫入測試的 `clipboard.sqlite3`
    - 使用者實機：E25 的後半與 E33 貼到 Safari 的部分，和 E28 一起確認。E33 執行前，使用者先把設定中回到主畫面的時間改成立刻以外的選項
    - 使用者實機：E28，用 `Tinycast Dev`。Claude 建置並說明步驟，使用者操作後告訴 Claude 結果
    - 完整驗證當迴歸

## end-to-end 的執行

完成前，LN-T9 的 E1、E3、E7、E9、E10、E13、E14、E29、E30，以及 LN-T10 的 E17、E18 都要實際跑過，不能是略過。會操作桌面並搶走焦點，每次執行前 Claude 先說明範圍與時間，取得使用者同意。E17 會寫入系統剪貼簿，只在剪貼簿是空的時候執行，而且沒有設定下面的環境變數時會被略過、整體仍顯示通過：使用者先清空剪貼簿並告訴 Claude，Claude 再執行。

```sh
env TEST_RUNNER_TINYCAST_TEST_CLIPBOARD=1 xcodebuild test -project Tinycast.xcodeproj -scheme TinycastEndToEnd -destination "platform=macOS,arch=arm64" -derivedDataPath build/DerivedData -parallel-testing-enabled NO -quiet -only-testing:TinycastEndToEndTests/DesktopTests/<suite>
```

`<suite>` 換成新增的 suite。名稱沒有符合任何測試時指令可能仍顯示成功，所以要確認實際執行的案例數。在驗證結果記下各案例通過，以及 E17 沒有被略過。
