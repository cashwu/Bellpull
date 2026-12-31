# 改名為 Bellpull：task

共同背景與還沒開始的 task 見 [docs/task.md](../../../task.md#改名為-bellpull)。完成時要符合[完成條件](../../../tdd.md#6-完成條件)。

- [x] **BP-T2** 改寫開發規則，停止與上游同步
  - 狀態：完成；必要
  - 來源：使用者決定改名為 Bellpull，不再合併上游（2026-12-31）。`AGENTS.md` 仍要求定期合併上游、隱藏的功能保留程式碼，和新方向衝突
  - 目的：之後的 task 可以直接修改、搬移或刪除從上游接手的程式碼與文件
  - 範圍：
    - [x] `AGENTS.md`：以「和上游的關係」取代「與上游同步」；仍有效的規則移到「不可違反的設計約束」；還沒移除的功能列在「停用中的功能」，移除前保持停用
    - [x] `docs/tdd.md`：移除同步上游的步驟；版本號從 `1.0.0` 起，build 號用建置日期，tag 用 `bellpull-<版本號>-<建置日期>`
    - [x] `README.md` 與術語表的說法
    - [x] 移除本機的 `upstream` remote；上游的 `v*` tag 保留，每日排程靠它們判斷最後合併的版本
    - [x] 保留每天 08:50 的 T3 排程「Tinycast 上游新版本」，通知改為優先列出安全性與遺失資料的修正，並提到原生延伸功能 SDK 的消息
  - 不含：把設計文件中「和上游文件的差異」併回參考文件，等改到該功能時再做
  - 依賴：無

- [x] **BP-T3** 移除上游的官網、CI、發版與社群檔案
  - 狀態：完成；必要
  - 來源：使用者決定改名為 Bellpull，不再合併上游（2026-12-31）
  - 目的：repo 只留下自己會用到的檔案；看得到的功能不變
  - 範圍：
    - [x] `website/`（180 個檔案）、`.github/`（13 個）、`Config/Profiles/`
    - [x] 發版與簽章腳本：`build-dmg`、`make-dmg`、`dmg-layout`、`package-release`、`release-notes`、`sign-update`、`check-update-path`、`verify-signature`、`import-signing-identity`、`install-provisioning-profile`、`select-xcode`、`upload-website-media`；刪除前逐一確認沒有其他地方使用
    - [x] `CONTRIBUTING.md`、`CODE_OF_CONDUCT.md`、`SECURITY.md`、`CONTRIBUTOR_LICENSE_AND_FEEDBACK_AGREEMENT.md`、`docs/release.md`、`docs/signing.md`；`docs/README.md` 等處的連結一起更新
  - 不含：`LICENSE`、`NOTICE.md` 與各延伸功能的授權檔，授權要求保留；CloudKit 腳本由 `FS-T9` 移除
  - 依賴：BP-T2
  - 驗收：完整驗證通過；保留的文件沒有失效的本機連結；兩個 Node 檢查腳本、`sync-strings.sh`、`raycast-extension.js` 與產生資料的腳本仍可執行
  - 備註：`sync-extension-protocol.sh` 需要上游私有 repo 的存取權，下載時失敗，和這次刪除無關

- [x] **BP-T4** 移除自動更新
  - 狀態：完成；必要
  - 來源：使用者決定改名為 Bellpull，不再合併上游，並移除已停用的功能（2026-12-31）。更新來源是上游的正式版，一直停用
  - 目的：刪掉用不到的程式碼；使用者看不到差別
  - 範圍：
    - [x] `Features/Updates/` 與它的測試，`AppCore`、選單列、app 選單、設定、關於頁、面板選單與指令中的更新入口，以及 `Info.plist` 的 `TinycastUpdatePublicKey`
    - [x] `ToolRunner` 移到 `Platform/Processes/`；`UpdateReadiness` 移到 `Features/Support/Model/`，由 BP-T5 移除
    - [x] 只供更新使用的偏好設定、翻譯與 `docs/features/updates.md`；其中重新啟動的規則移到 `docs/architecture.md`
  - 不含：Raycast 延伸功能自己的 `checkForUpdates`，它檢查的是延伸功能的新版本
  - 依賴：BP-T2
  - 舊資料：
    - `settings.json` 中已移除的項目列在 `SettingsFileKey.removedPaths`，讀取時略過、不回報。原因：這些內容是 app 自己寫入的，鏡像開著時會在每次啟動都跳出提示
    - 備份與同步檔不需要另外處理：備份略過不認得的欄位，資料夾同步依[偏好設定同步](../../specs/2026-12-26-folder-sync-settings.md)的 R26 原樣保留
    - 舊的偏好設定值與快取檔 `update-check.json` 留在磁碟上，不再讀取
  - 驗收：完整驗證通過；含有舊更新設定的備份與同步檔仍能讀取；捷徑（Apple Shortcuts）仍能列出與執行

- [x] **BP-T5** 移除支持、聯絡與更新日誌入口
  - 狀態：完成；必要
  - 來源：使用者決定改名為 Bellpull，不再合併上游，並移除已停用的功能（2026-12-31）。這些入口指向上游作者，已經隱藏
  - 目的：刪掉用不到的程式碼；使用者看不到差別
  - 範圍：
    - [x] `Features/Support/`（含 `UpdateReadiness`）與它的測試、`AppCore.canInterruptUser` 與 `currentActivity`、`supportReminders` 設定、`command:support`、關於頁的連結與支持區段、面板選單的更新日誌
    - [x] 只供它們使用的翻譯、`AppWindowController.fitContent`、`TextInjector.isDelivering` 與 `docs/features/support.md`
  - 不含：關於頁的「© 2026 Abue Ammar · Released under AGPL-3.0」，授權要求保留；`BrandArtwork` 由歡迎頁使用，`BrandGitHub`、`BrandDiscord` 與 `BrandX` 由 `RaycastSymbolCatalog` 使用，都保留
  - 依賴：BP-T2
  - 舊資料：做法和 BP-T4 相同。`general.supportReminders` 與 `commands.builtIn.support` 列入 `SettingsFileKey.removedPaths`；舊的偏好設定值與 `support-reminder.json` 留在磁碟上，不再讀取
  - 驗收：完整驗證通過；含有 `supportReminders` 的舊備份、`settings.json` 與同步檔仍能讀取

- [x] **BP-T6** 移除 Raycast 匯出檔（`.rayconfig`）的匯入
  - 狀態：完成；必要
  - 來源：使用者決定改名為 Bellpull，不再合併上游，並移除已停用的功能（2026-12-31）。入口已經隱藏
  - 目的：刪掉用不到的程式碼；使用者看不到差別
  - 範圍：
    - [x] `Features/Backup/` 的 `RaycastImport`、`RaycastImportError`、`RaycastDecoder`、`RaycastImportReader`、`RaycastImportSelection`、`Scrypt`，以及只剩它使用的 `Platform/Compression/Zlib.swift`
    - [x] 只有它呼叫的 `RaycastClipboardImport`、`RaycastSnippetImport` 與 `RaycastQuicklinkImport`；`ClipboardStore.importEntries` 只剩測試使用，移到測試的 `Support/`
    - [x] 備份頁的區段、`command:import-from-raycast`、歡迎導覽的 `importData` 頁與測試、翻譯、`docs/features/raycast-import.md`
  - 不含：指令頁的「Import Raycast Scripts」、快速連結的「Import Quicklinks」（`QuicklinkArchive`）、Raycast 延伸功能頁的「Import from Raycast」，以及 `.tinycast` 備份
  - 依賴：BP-T2
  - 舊資料：
    - `commands.builtIn.import-from-raycast` 列入 `SettingsFileKey.removedPaths`；資料夾同步原樣保留，不套用
    - `.tinycast` 備份若含有這個指令的快捷鍵，還原時不套用，並計入匯入報告的「Shortcuts with missing targets」
    - 先前從 Raycast 匯入的剪貼簿、文字片段與快速連結不受影響
  - 驗收：完整驗證通過；`.tinycast` 備份的匯出與匯入不變；看過歡迎導覽的使用者不會再看到一次
