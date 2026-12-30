# 拷貝圖片中的 QR code 內容：task

設計見 [2026-12-30-clipboard-qr-code.md](../../specs/2026-12-30-clipboard-qr-code.md)。完成時要符合[完成條件](../../../tdd.md#6-完成條件)。

- [x] **CB-T3** 辨識圖片中的 QR code
  - 狀態：已完成（2026-12-30）；選做
  - 來源：和 Raycast 比較（2026-12-28）；Raycast 的[說明](https://manual.raycast.com/clipboard-history)；使用者確認執行動作時才辨識、多個全部拷貝、只拷貝不打開、不含「搜尋截圖」（2026-12-30）
  - 目的：從截圖直接取得 QR code 的連結或文字
  - 範圍：
    - [x] 辨識（R3～R5）
    - [x] 動作選單與拷貝流程（R1、R2、R6、R7）
    - [x] 新字串與繁中翻譯
    - [x] end-to-end 案例放在新檔案
  - 不含：設計的「不做」
  - 介面變更：見設計
  - 依賴：無
  - 驗收：E1～E11
  - 驗證層級：
    - 單元測試：E1～E10，其中 E2～E8 執行 app 內的 helper
    - end-to-end：E11。會操作桌面並搶走焦點，執行前先取得使用者同意
    - 完整驗證當迴歸
  - 驗證結果：
    - 2026-12-30：完整單元測試通過（E1～E10）
    - 2026-12-30：end-to-end 的 `ClipboardQRCodeTests`（E11）兩個案例通過。有 QR code 的案例會用到剪貼簿，只在剪貼簿是空的、而且設定 `TINYCAST_TEST_CLIPBOARD=1` 時執行，結束後清空
