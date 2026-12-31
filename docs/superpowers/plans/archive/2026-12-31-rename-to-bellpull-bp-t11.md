# 程式碼、target 與檔名改為 Bellpull：task 文件

共同背景與後續的 task 見 [docs/task.md](../../../task.md#改名為-bellpull)。完成時要符合[完成條件](../../../tdd.md#6-完成條件)。

- [x] **BP-T11** 程式碼、target 與檔名改為 Bellpull
  - 狀態：完成；必要
  - 來源：共同背景
  - 目的：程式碼與專案檔使用同一個名稱；看得到的行為不變
  - 範圍：
    - [x] 目錄與專案：`Tinycast/`、`Tests/TinycastTests/`、`Tests/TinycastEndToEndTests/`、`Tinycast.xcodeproj`、scheme、target、`tinycast.icon`、`Tinycast.xcconfig`、entitlements、`Package.swift`、`.swiftlint.yml`、`.gitignore`、`.vscode/`；`Tinycast.xcodeproj` 與 `Package.swift` 同時改
    - [x] 型別、函式、建置設定（`TINYCAST_*`）、佇列與記錄的識別碼，以及 Raycast 執行環境的 `__tinycast…` 與 `onTinycast…`；最後這組要連同 `Scripts/raycast-runtime/` 一起改並重新產生
    - [x] 送給其他程式的識別碼：MCP 與 Codex 的 `clientInfo.name`、送給 Google 的 `tinycast-oai` 直接改名；環境變數改為 `BELLPULL=1`，並保留 `TINYCAST=1`，`custom-commands.md` 改用新名稱。原因：使用者的 shell 設定檔可能已用 `TINYCAST` 判斷，拿掉後判斷會無聲失效（使用者決定，2026-12-31）
    - [x] 仍有效的文件、`AGENTS.md`、`tdd.md` 的指令與連結
    - [x] 目錄搬移用 `git mv`，和內容修改分開 commit。原因：git 才能追蹤檔案的歷史
  - 不含：會影響已存資料的識別碼，由 BP-T12 處理；`plans/archive/` 的歷史文件不改
  - 依賴：BP-T3～BP-T9、BP-T13、[`FS-T9`](../2026-12-31-remove-icloud-sync.md)；BP-T10
  - 驗收：
    - [x] 完整驗證與 `Scripts/raycast-runtime/` 的測試通過
    - [x] `git grep -i tinycast` 剩下的每一處都有保留的理由（授權、來源、相容舊資料、歷史文件）
