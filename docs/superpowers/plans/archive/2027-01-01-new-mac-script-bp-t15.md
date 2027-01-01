# 新 Mac 的安裝腳本改用 Bellpull：task

共同背景見 [docs/task.md](../../../task.md#改名為-bellpull)。完成時要符合[完成條件](../../../tdd.md#6-完成條件)。

- [x] **BP-T15** 新 Mac 的安裝腳本改用 Bellpull
  - 狀態：已完成（2027-01-01）；選做
  - 來源：BP-T14 的 review 發現個人設定（chezmoi）的 `scripts/new-mac/` 仍使用舊名稱，使用者同意另開 task（2027-01-01）
  - 目的：在新 Mac 執行安裝腳本時，會取得、建置並安裝 Bellpull
  - 範圍（修改都在個人設定的 repo）：
    - [x] `bootstrap.sh` 的專案名稱、安裝路徑、建置腳本與產物改為 Bellpull
    - [x] `build-tinycast.sh` 改為 `build-bellpull.sh`，版本號、build 號與建置指令依 [tdd.md §7](../../../tdd.md#7-建置與安裝日常版本)，不再查詢上游
    - [x] `docs/new-mac.md` 的說明。換 bundle ID 之後 Bellpull 和官方版互不覆蓋，移除不能並存的限制與 Homebrew 檢查
  - 實際做法：
    - 版本號沿用已合併的最大 `bellpull-*` tag，沒有 tag 時用 `1.0.0`；要增加版本號時由使用者依 tdd.md 手動建置
    - 同一天的 `.2`、`.3` 只看這台已安裝的版本
    - 簽章設定以參數傳入，不需要 `Config/Local.xcconfig`。原因：全新 clone 沒有這個檔案
  - 依賴：BP-T11、BP-T12、BP-T14
  - 驗收：
    - [x] 沒有 `Bellpull` 資料夾時，從 GitHub clone 並建置出通過簽章檢查的 `Bellpull.app`；已有資料夾時不重複 clone。在暫存目錄執行，安裝目標也改到暫存目錄，沒有安裝到 `/Applications`
    - [x] 版本號與 build 號：沒有 tag、多個 tag、未合併的 tag，以及同一天重複建置都符合規則
    - [x] 個人設定中沒有指向舊資料夾、舊專案檔或舊產物的地方
