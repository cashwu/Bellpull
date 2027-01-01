# 移除 iCloud 同步：task 文件

資料夾同步的規則見[原設計](../../specs/2026-12-24-folder-sync.md)與[偏好設定的設計](../../specs/2026-12-26-folder-sync-settings.md)，術語見 [glossary.md](../../specs/glossary.md)。

- [x] **FS-T9** 移除 iCloud 同步
  - 狀態：已完成（2027-01-01）；選做
  - 來源：使用者決定之後不再合併上游，停用的 iCloud 同步不需要再留（2026-12-31）；起因是它的測試在完整驗證時偶發失敗
  - 目的：刪掉用不到的程式碼與測試，減少維護與偶發失敗；看得到的功能與資料夾同步的行為都不變
  - 範圍：
    - [x] 資料夾同步共用的 `SyncSource`、`SyncChanges`、`SyncPayload`、`SyncVersion`、`RecordSyncSource` 與 `SyncEntryKey` 移到 `Features/FolderSync/`；`SyncSettingScope` 與 `SyncFileName` 移除後沒有人使用，直接刪除
    - [x] CloudKit 的連線、狀態、設定頁與 `AppCore` 的組裝，以及只供 iCloud 使用的同步來源、store 方法與測試
    - [x] 設定格式中資料夾同步不使用的部分：`SettingsFileFormat.parse` 的 `issues`、`SettingsFileKey.removedPaths`，以及快捷鍵、別名與啟動器項目的 key 和寫入。視窗版面、room 與自訂尺寸的輸出和移除前逐位元組相同，否則升級會被當成修改並蓋掉其他 Mac
    - [x] `TinycastCloud.entitlements`、`Config/CloudKit/`、CloudKit 腳本、建置設定與 99 個字串
    - [x] 同步 `AGENTS.md`、`README.md`、`tdd.md`、術語表與參考文件
  - 舊資料（使用者決定在升級時清除，2026-12-31；移除條件見 [migrations.md](../../../migrations.md#icloud-sync-leftovers)）：
    - 主程式啟動時清除 `iCloudSyncEnabled`、`iCloudSyncDisabledCategories`、`iCloudSyncOptedInCategories` 與 Application Support 中的 `CloudSync/`
    - 等待清單（`launcherWaitingRecords`）留在原處，不再讀取或套用
    - 備份從來不包含這三個鍵，舊備份照常匯入
  - 依賴：BP-T2、BP-T3
  - 驗收：
    - [x] `Bellpull/`、`Sources/` 與 `Tests/` 沒有 `import CloudKit`，也沒有 iCloud 同步的設定與介面文字
    - [x] 資料夾同步、筆記、文字片段、備份與設定的測試全部通過，完整驗證通過
    - [x] end-to-end 測試 E65（精簡與展開面板）通過
    - [x] 實機：用移除前的設定、備份與同步資料夾啟動，資料不遺失，兩台 Mac 之間仍能同步。使用者以日常版（1.0.0，build 20270101）實機確認設定與資料都在，快速連結的新增與刪除能在兩台之間同步（2027-01-01）；沒有實機匯入移除前的備份，使用者決定結案
