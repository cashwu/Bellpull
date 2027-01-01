# 從剪貼簿貼進表單：task

設計見 [2026-12-31-form-drafts.md](../../specs/2026-12-31-form-drafts.md)。完成時要符合[完成條件](../../../tdd.md#6-完成條件)。

LN-T9（表單草稿）已完成，見 [archive/2026-12-31-form-drafts-ln-t9.md](2026-12-31-form-drafts-ln-t9.md)。

- [x] **LN-T10** 從剪貼簿歷史貼進表單
  - 狀態：已完成（2027-01-01）；必要
  - 來源：使用者回報在表單中打開剪貼簿歷史時內容消失（2026-12-31）
  - 目的：在表單中打開剪貼簿歷史，選一筆就貼進原本的欄位並回到表單
  - 範圍：
    - [x] 從表單打開剪貼簿歷史時保留表單與選取範圍，離開時的返回路徑（R13、R20、R21，以及 R9 中表單在剪貼簿歷史底下的情況）
    - [x] 貼上、純文字貼上與拷貝後回到表單（R14～R18）
    - [x] 按鈕與選單文字（R19）
    - [x] 停用功能時移除剪貼簿歷史底下的表單（R12）
    - [x] 同步 `palette.md` 與 `clipboard.md`
  - 不含：依序貼上、其他畫面貼進表單；設計的「不做」
  - 介面變更：設計「模組與介面變更」的 `PaletteFrame` 的選取範圍、`PaletteState`、`PaletteCoordinator.navigate`、`PalettePanel`、`PaletteWindowController` 的關閉處理、`ClipboardFormPaste` 與 `ClipboardCoordinator`，以及標示 LN-T10 的消費者
  - 依賴：LN-T9。原因：回到表單需要 session 在表單卸載後仍存在
  - 驗收：E17～E28、E32～E34
  - 驗證層級：
    - 單元測試（新增），用私有剪貼簿，不碰使用者的剪貼簿：
      - `PalettePanel` 搭配真正的表單 view：E17、E18、E20、E21、E34。最先寫，確認焦點時序可行
      - `ClipboardFormPaste`：E17、E22～E24
      - `PaletteState`：E18、E19、E26、E27、E32、E33 的返回路徑
    - end-to-end（新增）：E17 是正向，E18 是負向，兩者都確認按鈕顯示「貼上」（E25 的前半），以深層連結打開剪貼簿歷史，項目用 `ClipboardHistoryTests.seedHistory` 的做法寫入測試的 `clipboard.sqlite3`。同一個 suite 也驗證拷貝（E22）、⌥↵（R15）、純文字貼上，以及單行欄位和真正 ⌘V 的結果相同（E20）
    - 使用者實機：E25 的後半與 E33 貼到 Safari 的部分，和 E28 一起確認。E33 執行前，使用者先把設定中回到主畫面的時間改成立刻以外的選項
    - 使用者實機：`QuicklinkCoordinatorTests` 只驗證快速連結的 E27；其他三個 coordinator 需要整個 `AppCore`，單元測試建立不了，所以由使用者抽查：在自訂指令表單打開剪貼簿歷史，到設定停用自訂指令，再按 Esc，應該不回到表單。另外在表單上的剪貼簿歷史打開快速查看，再按面板的返回鍵，應該關閉快速查看並回到表單（R18）。E32 的三段（儲存完成時呼叫、移除底下的表單、之後的返回路徑）只有最後一段有自動測試，因為儲存太快，手動也不容易重現
    - 使用者實機：E28，用 `Bellpull Dev`。Claude 建置並說明步驟，使用者操作後告訴 Claude 結果
    - 完整驗證當迴歸
  - 驗證結果（macOS 27.3；自動測試為 2026-12-31）：
    - 完整驗證通過
    - end-to-end `ClipboardFormPasteTests` 三個測試在精簡與展開版面都通過，需要剪貼簿的兩個沒有被略過
    - 使用者以日常版（1.0.0，build 20270101）實機確認上面列的項目，全部正常（2027-01-01）

## end-to-end 的執行

完成前，LN-T10 新增的 suite（`ClipboardFormPasteTests`）的案例都要實際跑過，不能是略過。會操作桌面並搶走焦點，每次執行前 Claude 先說明範圍與時間，取得使用者同意。E17 與「E20、E22、R15」會寫入系統剪貼簿，只在剪貼簿是空的時候執行，而且沒有設定下面的環境變數時會被略過、整體仍顯示通過：使用者先清空剪貼簿並告訴 Claude，Claude 再執行。

```sh
env TEST_RUNNER_BELLPULL_TEST_CLIPBOARD=1 xcodebuild test -project Bellpull.xcodeproj -scheme BellpullEndToEnd -destination "platform=macOS,arch=arm64" -derivedDataPath build/DerivedData -parallel-testing-enabled NO -quiet -only-testing:BellpullEndToEndTests/DesktopTests/<suite>
```

`<suite>` 換成 `ClipboardFormPasteTests`。名稱沒有符合任何測試時指令可能仍顯示成功，所以要確認實際執行的案例數。在驗證結果記下各案例通過，以及上述兩個案例沒有被略過。
