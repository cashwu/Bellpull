# app 名稱、介面文字與品牌色改為 Bellpull：task 文件

共同背景與後續的 task 見 [docs/task.md](../../task.md#改名為-bellpull)。完成時要符合[完成條件](../../tdd.md#6-完成條件)。

- [ ] **BP-T10** app 名稱、介面文字與品牌色改為 Bellpull
  - 狀態：程式完成，等實機驗收；必要
  - 來源：使用者決定改名為 Bellpull，不再合併上游（2026-12-31）
  - 目的：使用者看到的名稱與顏色都是 Bellpull
  - 範圍：
    - [x] 產品名稱：`Bellpull.app`、`Bellpull Dev.app`、`Bellpull Dev E2E.app`，以及聽寫 helper 的 `Bellpull Dictation.app`
    - [x] 介面文字：`Localizable.xcstrings` 的 103 個字串、`InfoPlist.xcstrings` 的 7 個與 `ServicesMenu.xcstrings` 的 2 個，英文與繁中一起改；「取得資訊」的版權欄改為和關於頁相同的文字
    - [x] 不在字串目錄中的文字：給 AI 模型的提示詞、Raycast 延伸功能的錯誤訊息、MCP 登入時的 app 名稱
    - [x] 品牌色從紫色改為圖示的磚紅色：`Theme.Colors.brand` 供填色，新增 `brandInk` 供文字與符號，`brandHighlight`、`brandCanvas` 與歡迎動畫的背景一起改
    - [x] 匯出備份與快速連結的預設檔名；副檔名與檔案類型由 BP-T12 處理
  - 不含：原作者的版權聲明、`NOTICE.md`，以及說明來源時提到的 Tinycast
  - 依賴：BP-T2
  - 驗收：
    - [x] 完整驗證通過，翻譯檢查沒有缺漏；介面、權限詢問與「服務」選單的文字由 `ProductNameTests` 檢查
    - [x] 按鈕的白字、品牌色文字與背景的對比在淺色與深色都至少 4.5:1，圖形至少 3:1（`AppearanceTests`）
    - [x] end-to-end：`OnboardingTests`、`PaletteTests`、`ChatPresetsPaneTests`、`ChatSubtitleTests`、`ChatPresetHotKeyTests` 通過
    - [ ] 實機，用 `Bellpull Dev`：歡迎頁與行事曆進行中的標記在淺色與深色都清楚；Finder 對 `.srt` 按右鍵出現「送到 Bellpull Dev」；匯出備份的預設檔名是 `Bellpull`
