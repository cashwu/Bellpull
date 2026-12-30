# 追問時仍能讀到先前的附件：task

設計見 [2026-12-30-chat-earlier-attachments.md](../../specs/2026-12-30-chat-earlier-attachments.md)。完成時要符合[完成條件](../../../tdd.md#6-完成條件)。

- [x] **AI-T35** 追問時仍能讀到先前的附件
  - 狀態：已完成（2026-12-31）；選做
  - 來源：和 Raycast 比較（2026-12-28）；Raycast 的[說明](https://manual.raycast.com/ai/chat)；使用者確認範圍（2026-12-30）
  - 目的：附加 PDF、圖片或文字檔後，後續提問仍能參考它
  - 範圍：
    - [x] 重送、上限與註記（R1～R5、R7）
    - [x] Codex、Claude 與 OpenCode 的送法（R6）
    - [x] 用量卡片（R8）
    - [x] 新字串與繁中翻譯
  - 不含：設計的「不做」
  - 介面變更：見設計
  - 依賴：無
  - 驗收：E1～E17
  - 驗證層級：
    - 單元測試（新增）：E1～E13、E15～E17，指令路線以 stub 執行
    - end-to-end（新增）：E14。會操作桌面並搶走焦點，每次執行前先取得使用者同意
    - 完整驗證當迴歸
  - 驗證結果：
    - 2026-12-30：完整單元測試通過
    - 2026-12-30：以實際的 `claude` 與 `codex` 指令各送純色小圖，兩者都答得出先前圖片的顏色；Codex 另外確認了把圖片放入新 thread 與沿用 thread
    - 2026-12-31：end-to-end 的 `ChatEarlierAttachmentTests`（E14）通過
    - OpenCode、裝置端模型與 API 服務沒有以實際的模型檢查
