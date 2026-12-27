# Raycast 延伸功能：task 文件

目標：能再次安裝並執行 Raycast extension，和上游的原生 extension 並存。

設計見 [設計文件](../../specs/2026-12-26-raycast-extensions.md)，規則以 `R<n>`、驗收範例以 `E<n>` 引用。術語見 [glossary.md](../../specs/glossary.md)。各 task 完成時要符合[完成條件](../../../tdd.md#6-完成條件)。

順序是 T1 → T2 → T3 → T4 → T5。T1～T4 都完成前不安裝日常版本。

- [x] **T1** JS runtime 與 model
  - 狀態：完成（2026-12-26）；必要
  - 範圍：
    - [x] 恢復 `Scripts/raycast-runtime/` 與已提交的 `RaycastRuntime.generated.js`
    - [x] 移植 `Model/`：manifest、render tree、表單、連結、更新排程等
    - [x] 移植 `Service/Runtime/`：runtime、Node 相容層、HTTP、WebSocket、儲存
    - [x] 移植對應的舊測試
  - 不含：安裝、畫面、啟動器
  - 介面變更：新增檔案；`Package.swift` 加入 resource
  - 依賴：無
  - 驗收：E12（runtime 部分）；`Scripts/raycast-runtime` 的 JS 測試通過
  - 驗證層級：單元測試、JS fixtures

- [x] **T2** 安裝服務與設定項目
  - 狀態：完成（2026-12-26）；必要
  - 範圍：
    - [x] 移植 catalog、installer、Store client、版本紀錄、清理與圖示
    - [x] 四個偏好設定與排除備份、`settings.json`、同步
  - 不含：接到啟動器與面板；`RaycastExtensionManager`（依賴 coordinator，屬於 T3）
  - 介面變更：`AppSettings`、`SettingsBackupCoverage`
  - 依賴：T1
  - 驗收：E5、E6、E9、E10、E23、E25
  - 驗證層級：單元測試與使用暫存資料夾的整合測試

- [x] **T3** 執行、啟動器、面板、快速鍵與連結
  - 狀態：完成（2026-12-26）；必要。畫面的實機檢查範圍見 T5
  - 範圍：
    - [x] `RaycastExtensionManager`、選單列與背景更新
    - [x] `AppEntry.Kind`、`PaletteMode`、`HotKeyAction` 與啟動器項目
    - [x] 指令畫面、Form、動作面板、參數欄位
    - [x] `raycast://` 等連結與詢問
    - [x] `AppCore` 接線、entitlement 與 `Info.plist`
  - 介面變更：設計文件「對上游檔案的修改」中，除了設定頁以外的各項
  - 依賴：T2。和 T4 互相使用（連結與指令列會開啟設定頁），一起 commit
  - 驗收：E1、E3、E4、E7、E8、E11、E13～E22
  - 驗證層級：單元測試；畫面的實機檢查範圍見 T5

- [x] **T4** 設定頁與翻譯
  - 狀態：完成（2026-12-26）；必要。畫面的實機檢查範圍見 T5
  - 範圍：
    - [x] 設定頁、安裝畫面、每個 extension 的設定，以及和主程式的溝通
    - [x] 設定搜尋
    - [x] 英文與繁中
  - 介面變更：`SettingsTab`、`SettingsWire`、`MainAppStatus`、`SettingsAction`
  - 依賴：T3
  - 驗收：E2、E24；兩個 Node 檢查腳本通過
  - 驗證層級：單元測試；畫面的實機檢查範圍見 T5

- [x] **T5** 實機驗收
  - 狀態：完成（2026-12-26）；必要。使用者決定縮小驗收範圍，以日常試用取代逐項檢查
  - 範圍：
    - [x] 使用者在 `Tinycast Dev` 試用自己常用的 extension
  - 介面變更：無
  - 依賴：T4
  - 驗收（實機）：原訂逐項檢查 E2、E3、E11、E13、E14、E16、E18、E21、E24，改為使用者試用後接受
  - 驗證層級：實機
  - 實機結果（2026-12-26，M2，macOS 27.3，Debug 建置的 `Tinycast Dev`，由使用者操作）：
    - 使用者測試了幾個自己常用的 extension，都正常，並接受驗收。沒有記錄是哪些 extension 與哪些類型
    - 原訂的 21 步驗收清單沒有逐項執行，因此上述範例都不算逐項通過
  - 驗收當時未逐項實機驗證，之後使用者已確認沒有問題（2026-12-27）：
    - 開啟前的確認視窗按取消（E2）
    - 清單、表單、無畫面、選單列四種類型是否都測過（E11、E13、E14、E21）
    - 外部連結的詢問視窗、「永遠允許」，以及 Store 連結只開啟設定頁（E16、E18）
    - 關閉功能後，指令與選單列圖示消失、背景更新停止、連結提示功能已關閉；重新開啟後恢復（R2、R8）
    - 解除安裝後，指令與選單列圖示消失（R5、E21）
    - 和原生 extension 並存時互不影響（R1）
    - 設定頁與面板的英文畫面；繁中畫面沒有逐頁檢查（E24）
    - 離開歡迎導覽後的 CPU 用量。導覽顯示期間約 43%，取樣沒有看到 Raycast 功能的程式在執行

## 各 task 的檔案

用來分開 commit。T1 的儲存服務使用 T2 的檔名規則，單獨不能編譯，所以兩者一起 commit；測試共用 T3 的型別，放在最後一個 commit。`RE` 是 `Tinycast/Features/RaycastExtensions`，`RET` 是 `Tests/TinycastTests/Features/RaycastExtensions`。

| commit | 檔案 |
|---|---|
| T1＋T2 | `Scripts/raycast-runtime/`、`Tinycast/Resources/RaycastRuntime.generated.js`、`.gitignore`、`Package.swift`；`RE/Model/`、`RE/Service/` 中 manager 與選單列以外的檔案；`AppSettings.swift`、`AppSettingsKey.swift`、`SettingsBackupCoverage.swift` |
| T3＋T4 | 其餘檔案：`RE/Service/RaycastExtensionManager*.swift`、`RE/Service/RaycastExtensionMenuBar*.swift`、`RE/UI/`、`RE/Settings/`、上游檔案的接線、`Localizable.xcstrings`、`RET/` 與 `Tests/TinycastTests/Fixtures/RaycastExtensions/` |

## 驗收範例的檢查方式

| 範例 | 方式 |
|---|---|
| E1、E3、E4、E8、E12、E15、E20 | `RaycastExtensionManagerTests` |
| E5、E6 | `RaycastExtensionSettingsTests` |
| E7、E19 | `RaycastExtensionManagerTests`，驗到快速鍵；別名用相同的 key 保存，沒有另外測試 |
| E9、E10、E23、E25 | `RaycastExtensionCatalogTests` |
| E11、E13、E14 | 篩選、表單按鍵、送出的值與返回上一頁有移植的舊測試；整體操作沒有逐項實機檢查 |
| E16～E18 | `RaycastExtensionLinkTests` 驗連結的分類、要不要詢問與「一律允許」的範圍；詢問視窗、關閉時的提示與設定頁沒有實機檢查 |
| E21 | `RaycastExtensionTests+MenuBar` 驗選單內容與執行；選單列圖示沒有逐項實機檢查 |
| E22 | `RaycastExtensionSignInTests` 驗登入流程；面板隱藏後的行為沒有實機檢查 |
| E2、E24 | 沒有逐項實機檢查；E24 的翻譯完整性由 `check-localizations.js` 檢查 |
