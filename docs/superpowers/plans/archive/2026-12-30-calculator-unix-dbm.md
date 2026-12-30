# 計算機的 Unix 時間差與 dBm 換算：task

設計見 [2026-12-30-calculator-unix-dbm.md](../../specs/2026-12-30-calculator-unix-dbm.md)。完成時要符合[完成條件](../../../tdd.md#6-完成條件)。

- [x] **CC-T3** Unix 時間差與 dBm 換算
  - 狀態：已完成（2026-12-30）；選做
  - 來源：和 Raycast 比較（2026-12-28）；Raycast 的[說明](https://manual.raycast.com/calculator)；使用者確認寫法、毫秒與 dBm 雙向換算（2026-12-30）
  - 目的：查看記錄檔或訊號數值時不用另外換算
  - 範圍：
    - [x] Unix 時間差
    - [x] dBm 換算
  - 不含：設計的「不做」
  - 介面變更：沒有。`CalcEngine.evaluate` 對新的輸入多了答案
  - 依賴：無
  - 驗收：E1～E11
  - 驗證層級：引擎的單元測試；app 的單元測試確認卡片、歷史與拷貝；完整驗證當迴歸
  - 驗證結果（2026-12-30）：完整驗證通過，E1～E11 都有測試。沒有在執行中的 `Tinycast Dev` 檢查卡片的外觀
