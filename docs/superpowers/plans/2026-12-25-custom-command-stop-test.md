# 偶爾失敗的測試：task 文件

各 task 完成時要符合[完成條件](../../tdd.md#6-完成條件)。

## T1 的問題：停止自訂指令

`CustomCommandTests` 的 `stoppingKillsTheWholeCommandTreeAndSaysItStopped` 在電腦忙碌時偶爾失敗。

- 失敗的斷言：停止指令並收到 `.finished` 後，兩個子程序都應該已經不存在（`kill(pid, 0) == -1 && errno == ESRCH`），但 `kill(pid, 0)` 仍然成功。
- 出現頻率（2026-12-25，macOS 27.3，load average 約 21）：單獨依序執行 25 次都通過；同時執行 6 個、共 36 次，有 3 次失敗。同一份程式碼跑兩次完整測試，一次失敗、一次通過。

影響：完整驗證偶爾多一個失敗，要重新分辨是不是新問題。

原因（2026-12-27 確認）：測試檢查得太早，停止指令沒有留下子程序。

- 子程序終止時會先關閉 pty，之後 pid 才消失。`ShellCommandRunner` 等 pty 全部關閉才回報 `.finished`，測試剛好在這段空檔檢查。
- 證據：同時執行 6 個、共 360 次，有 67 次失敗。`kill(pid, 0)` 仍找得到的 86 個子程序中，82 個帶有正在終止的旗標（`P_WEXIT`），另外 4 個在讀取狀態時已經消失；最久 8.3 ms 後消失，沒有一個還在正常執行。
- 上游最新的正式版 v0.23.0 與當時的 `main` 都沒有修正。

做法（使用者決定）：只改測試，子程序已消失、正在終止或等待回收都算已停止，還在正常執行就失敗。子程序沒有被終止時會一直占著 pty，`.finished` 不會送出，這時由這組測試既有的 1 分鐘上限讓測試失敗。

重現時要同時執行多個，單獨執行通常會通過：

```sh
xcodebuild test -project Tinycast.xcodeproj -scheme Tinycast -destination "platform=macOS,arch=arm64" -derivedDataPath build/DerivedData -parallel-testing-enabled NO -quiet -only-testing:TinycastTests/CustomCommandsSuite/CustomCommandTests
```

## T2 的問題：資料夾同步的 E42

`FolderSyncSessionTests` 的 `anEditMadeWhileFilesAreReadSurvivesQuitting` 在高負載時偶爾以 `CancellationError` 失敗（2026-12-25，load average 約 37～118，10 次中有 1 次）。

測試要在合併結果存檔的期間模擬結束 app，原本以 `Task.yield()` 反覆檢查合併結果是否出現。

原因（2026-12-27 確認）：只有存檔的那幾毫秒看得到合併結果，之後套用時會換成使用者剛才的修改。`Task.yield()` 會先到執行緒池排隊再回到 main actor，這段比存檔慢時就會錯過，檢查一直等到被取消。這是測試的問題，產品的行為正確。

- 自然執行沒有重現：同時執行 6～8 個，共 860 次都通過（load average 約 5～18）。
- 只把每次檢查延遲 8 ms，10 次都以相同的 `CancellationError` 失敗。

做法：來源開始合併時，把模擬結束的 task 排進 main actor。從合併到開始存檔之間不會暫停，所以它一定在存檔期間執行，不需要反覆檢查；測試也會確認當時已合併、還沒套用。

## T3 的問題：登入 callback 的 listener

`CallbackListenerTests` 的 `aCancelledSessionsCallbackCannotCompleteTheNextSignIn` 在一次完整測試中以 `listenerUnavailable` 失敗（2026-12-25）。之後單獨執行 40 次與再跑一次完整測試都通過，還沒有重現的方法。

測試關閉第一個 listener 後，立刻以同一個 port 4962 開啟下一個。可能的原因，還沒確認：

- `close()` 返回時系統還沒釋放 port。這種情況是產品的行為，取消登入後立刻重試也可能失敗。
- 其他程序正連著這個 port，例如會探測新 port 的開發工具。

## Task

- [x] **T1** 查出子程序還在的原因並處理
  - 狀態：已完成（2026-12-27）；必要
  - 範圍：
    - [x] 失敗時記下子程序的狀態（執行中，或已終止但還沒回收），判斷是測試檢查得太早，還是停止指令後真的留下子程序
    - [x] 確認上游較新的正式版有沒有修正。已修正時等下次同步，不自己改，以減少合併衝突
    - [x] 上游沒有修正時，把原因與做法交給使用者決定，再修改
  - 不含：自訂指令的其他行為
  - 介面變更：無
  - 依賴：無
  - 驗收：以上述的並行方式執行至少 100 次都通過；子程序沒有被終止時測試仍會失敗；不以固定的 sleep、重試整個測試或略過斷言達成
  - 驗證層級：單元測試，最後跑完整驗證

- [x] **T2** 讓資料夾同步的 E42 測試不受負載影響
  - 狀態：已完成（2026-12-27）；非必要
  - 範圍：
    - [x] 確認失敗的原因，改成能確定在存檔期間執行的做法
  - 介面變更：無
  - 依賴：無
  - 驗收：高負載下執行至少 50 次都通過；結束時把還沒套用的合併結果記成已套用時，測試仍會失敗；不以固定的 sleep、重試整個測試或略過斷言達成
  - 驗證層級：整合測試

- [ ] **T3** 查出 callback listener 重新開啟失敗的原因並處理
  - 狀態：未開始；非必要
  - 範圍：
    - [ ] 找出重現的方法，失敗時記下是誰占用 port，判斷是產品的行為還是外部程序造成
    - [ ] 確認上游較新的正式版有沒有修正。已修正時等下次同步
    - [ ] 上游沒有修正時，把原因與做法交給使用者決定，再修改
  - 介面變更：無
  - 依賴：無
  - 驗收：能重現的情況下，修正後執行至少 100 次都通過；不以固定的 sleep、重試整個測試或略過斷言達成
  - 驗證層級：單元測試，最後跑完整驗證
