# 本機資料夾改名為 Bellpull：task

共同背景見 [docs/task.md](../../../task.md#改名為-bellpull)。完成時要符合[完成條件](../../../tdd.md#6-完成條件)。

- [x] **BP-T14** 每台 Mac 的本機資料夾改名為 `Bellpull`
  - 狀態：已完成（2027-01-01）；選做
  - 來源：GitHub repo 改名後，使用者詢問本機資料夾與 T3 專案要不要一起改，決定等程式碼改名後再做（2026-12-31）
  - 目的：本機資料夾和 repo、程式碼使用同一個名稱
  - 範圍：M2 先做，確認正常後做 M5
    - [x] `~/Github/tinycast` 改為 `~/Github/Bellpull`，既有的 git worktree 用 `git worktree repair` 修復
    - [x] T3 專案的路徑與標題，沿用同一個專案
    - [x] `~/.claude/projects/` 中依路徑存放的專案記憶與對話紀錄
    - [x] 每天檢查上游新版本的 T3 排程（只有 M5 有），以及記錄這個排程的個人設定文件
    - 個人設定中的新 Mac 安裝腳本移到 [BP-T15](2027-01-01-new-mac-script-bp-t15.md)。原因：BP-T11 之後它已經無法建置，要連同版本號與產物名稱一起改，不只是替換路徑
    - [x] `AGENTS.md` 的 Repository 結構中的根目錄名稱
    - [x] 清除記錄舊路徑的建置快取並重新建置
  - 實際做法：
    - 從別的專案的工作階段執行。改名前確認沒有執行中的對話與建置、工作樹乾淨，並等舊資料夾的 Claude 程序自行結束。原因：程序還在時會繼續把對話紀錄寫到舊路徑
    - `~/.claude/projects/-Users-cash-Github-tinycast` 改名為 `-Users-cash-Github-Bellpull`，讓舊對話能續接、記憶讀得到
    - `~/.t3/worktrees/tinycast/` 與 `/private/tmp/review-loop/` 底下的 worktree 不搬也不改名，只修復連結。原因：T3 的對話記錄指向原本的位置
    - 排程的 prompt 只替換 repo 路徑，時間、專案與其他設定不變
    - 只清除 `build/DerivedData`、`build/Release` 的建置產物與 `.build`，保留 M2 的 app 壓縮檔與 `dist/`
  - 依賴：BP-T11
  - 驗收：
    - [x] M2：舊對話可以續接，新對話讀得到專案記憶
    - [x] 兩台的 T3 專案都沿用原本的 id，路徑與標題讀回正確，而且對應同一個 GitHub repo
    - [x] 兩台的專案在 T3 的側邊欄仍併在一起（使用者確認，2027-01-01）
    - [x] M5 新對話的專案記憶：原本就沒有記憶，不需要驗證
    - [x] M5：改名前開始的對話在新路徑續接，記得先前的內容
    - [x] `git worktree list` 沒有新增失效的路徑，`git status` 正常。改名前就失效的 `tinycast-L-2`、`tinycast-L-3`（M5）與 `tinycast-L-2`（M2）沒有處理
    - [x] 完整驗證通過：M2 與 M5 都是 4050 個測試，0 失敗、0 略過
    - [x] 每日排程能執行：2027-01-01 08:50 改名後第一次執行，讀取新路徑的 repo 並正確回報上游沒有新版本（最新 v0.23.0）
