# 快速 AI 的回答貼到原本的 app：task 文件

設計見[快速 AI 的回答貼到原本的 app](../../specs/2026-12-29-paste-last-response.md)，術語見 [glossary.md](../../specs/glossary.md)。完成時要符合[完成條件](../../../tdd.md#6-完成條件)。

- [x] **AI-T12** 快速 AI 的回答貼到原本的 app
  - 狀態：已完成（2026-12-30）；選做
  - 來源：和 Raycast 比較（2026-12-28）；Raycast 的[說明](https://manual.raycast.com/ai/quick-ai)；使用者確認空白時用 ↵、隨時可用 ⌘↵、貼 Markdown 原文、貼上後關閉面板、無法貼上時留在剪貼簿並提示（2026-12-29）
  - 目的：問完直接把答案放進正在編輯的地方，不用先拷貝再切換
  - 範圍：
    - [x] 哪一則可以貼上，以及 ↵ 的動作（R1～R3）
    - [x] 貼上、關閉面板與失敗提示（R4～R6）
    - [x] 底部按鈕、動作選單與 ⌘↵
    - [x] 新字串與繁中翻譯
    - [x] end-to-end 案例放在新檔案
  - 不含：設計的「不做」
  - 介面變更：見設計
  - 依賴：無
  - 驗收：E1～E10
  - 驗證層級：
    - 單元測試：E1～E5
    - end-to-end：E6、E7，負向情境是 E8。貼到 Tinycast 自己的筆記，不需要控制權限；AI 服務是測試在本機開的假伺服器，因此 `TinycastEndToEndTests` 的權限加上 `com.apple.security.network.server`，app 本身的權限不變。會操作桌面、搶走焦點；E6、E7 還會用到剪貼簿，因此只在剪貼簿是空的、而且設定 `TINYCAST_TEST_CLIPBOARD=1` 時執行，結束後清空。每次執行前先取得使用者同意
    - 使用者實機：E9、E10，用 `Tinycast Dev`
    - 完整驗證當迴歸
  - 沒有自動化：貼入檔案時 `stagingReads` 的加減在 `AIChatCoordinator`，單元測試建立不了它，只測 ↵ 的判斷（E2）
  - 驗證結果（2026-12-30，macOS 27.3）：E1～E8 與完整驗證通過。E9、E10 由使用者在 `Tinycast Dev` 用文字編輯確認通過（2026-12-30）
