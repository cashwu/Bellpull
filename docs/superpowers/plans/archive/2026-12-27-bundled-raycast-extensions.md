# 內建 Raycast 延伸功能：task 文件

設計、規則（`R<n>`）與驗收範例（`E<n>`）見[設計文件](../../specs/2026-12-27-bundled-raycast-extensions.md)，術語見 [glossary.md](../../specs/glossary.md)。每個 task 完成時要符合[完成條件](../../../tdd.md#6-完成條件)。

順序：T1 → T2 → T3 → T4。T3 完成前不安裝日常版本。

- [x] **T1** Tinycast 支援內建 extension
  - 狀態：完成（2026-12-27）；必要。還沒有內建任何 extension，app 看不到變化
  - 範圍：
    - [x] `RaycastBundledExtensions`：清單、內容版本、部署與移除已拿掉的（R2–R4、R6、R8）
    - [x] 四種安裝方式拒絕同名（R5）；更新檢查與移除略過內建的（R3、R7）
    - [x] 設定頁、Store 畫面、匯入候選清單與動作選單（R5、R7），英文與繁中
    - [x] 建立只有 `.gitattributes` 的 `Tinycast/Resources/RaycastExtensions/`，加入 `Tinycast.xcodeproj` 與 `Package.swift`；`.gitignore` 的例外
    - [x] `AppCore` 傳入 `.app`
    - [x] 同步文件：`AGENTS.md`（「與上游同步」）、原設計與設計文件的狀態
  - 不含：腳本、實際的 extension
  - 介面變更：設計「模組與介面變更」中，除了腳本以外的各項；「受影響的消費者」中標示 T1 的各項由這個 task 處理
  - 依賴：無
  - 驗收：E1–E16、E23。`Package.swift` 的 resource 以 `swift package describe` 確認沒有錯誤
  - 驗證層級：
    - 單元測試（新增）：以暫存資料夾當作內建目錄與安裝位置，經過真正的 `RaycastExtensionManager` 與 JS runtime。正向 E1、E2，負向 E8、E13
    - E12 的安裝狀態與匯入候選、E14 的 `isBuiltIn` 以純函式與 manager 的單元測試驗證，畫面由 T3 實機確認
    - E13 驗證部署結果列出失敗的名稱；HUD 的顯示不測
    - end-to-end：不新增。原因：現有的 end-to-end 不涵蓋 Raycast 延伸功能，部署與拒絕安裝在上面這一層就使用真實的檔案與 runtime
- [x] **T2** 加入 extension 的腳本與檢查，內建 UUID Generator
  - 狀態：完成（2026-12-27）；必要
  - 範圍：
    - [x] `Scripts/raycast-extension.js` 的 `add` 與 `build`
    - [x] 測試 `RaycastBundledExtensionTests`：對 app 內每個 extension 檢查安裝與載入（R9），以後加入的不必改測試
    - [x] 用腳本加入 `uuid-generator`，並建立 `RaycastExtensions/.gitattributes`
    - [x] `AGENTS.md` 的 Repository 結構加上 `RaycastExtensions/`
    - [x] `docs/tdd.md`：腳本的用法，以及加入或修改內建 extension 後要跑的檢查
  - 不含：其他三個 extension
  - 介面變更：腳本的指令
  - 依賴：T1。原因：檢查要用打包與安裝的介面
  - 驗收：E17–E21
  - 驗證層級：
    - 單元測試（新增）：正向 E17，負向 E18
    - 本機執行腳本：E19–E21，需要網路，不放進自動測試；記錄指令與結果
  - 執行結果（2026-12-27，M5、macOS 27.3、Node 24）：
    - E19：`add` 設計中 UUID Generator 的 commit，8 秒完成；執行兩次的內容相同，沒有被忽略的檔案
    - E20：以本機的 git repo 當來源，6 種情況都以錯誤結束，repo 不變
    - E21：原始碼沒改時 `build` 的結果不變；改了之後只有建置結果跟著變
- [x] **T3** 內建 Safari、Speedtest 與 Image Modification，並實機驗收
  - 狀態：完成（2026-12-27）；必要
  - 範圍：
    - [x] 用腳本依設計「第一批 extension」的 commit 加入三個 extension
    - [x] 補上 `RaycastExtensions/sips/third-party/` 與 `RaycastExtensions/README.md` 的作者標示（設計「第一批 extension」）
    - [x] 量測 4 個 extension 都沒有變更時的部署時間，Debug 建置 5 次取中位數，目標 0.3 秒以內；超過時停下來和使用者討論
    - [x] Release 建置檢查（E22），不安裝
    - [x] 使用者在 `Tinycast Dev` 試用
  - 介面變更：無
  - 依賴：T2
  - 驗收：E17（4 個 extension、40 個指令）、E22；實機確認 E2、E12、E14，以及下列各項
  - 驗證層級：單元測試（當迴歸執行，案例隨內容增加）、本機 Release 建置、實機
  - 實機步驟，執行前先取得使用者同意，約 15 分鐘：
    1. Claude 啟動還沒內建 Safari 的 `Tinycast Dev`（T2 完成時的版本）。使用者先從 Store 安裝 Safari，設定一個別名。原因：新版不能安裝同名的
    2. Claude 換成新版並啟動。使用者確認別名還在、設定頁標示「內建」、Store 搜尋 Safari 沒有安裝按鈕、啟動器對 Safari 的指令按 ⌘K 沒有移除
    3. 使用者各執行至少一個指令：Safari 的 Search Bookmarks 或 Search History、Speedtest、UUID 的 Generate、Image Modification 的轉檔（包含轉成 WebP）
    4. Claude 確認轉檔後 `Tinycast Dev.app` 的簽章仍然有效，重新啟動後指令仍能使用
  - 執行結果（2026-12-27，M5、macOS 27.3、Node 24）：
    - 加入：Safari 141 秒、Speedtest 8 秒、Image Modification 9 秒。4 個 extension 共 40 個指令都能安裝與載入（E17）
    - 發現腳本把 `node_modules/` 的 source map 帶進建置結果，內含暫存路徑，每次建置都不同；已修正，重複建置的結果相同
    - 依使用者要求補上 npm 套件的授權：腳本產生 `THIRD-PARTY-LICENSES.txt`，4 個 extension 都已重新建置，其他檔案不變
    - 部署時間：0.030、0.027、0.026、0.027、0.026 秒，中位數 0.027 秒
    - E22：封鎖網路並把 npm、node 換成會失敗的程式後，Release 建置成功；簽章驗證通過，內容與執行權限和 repo 相同
    - 實機（使用者操作並回報）：Store 版 Safari 換成內建版後，別名與隱藏狀態都還在（E2）；設定頁標示「內建」、Store 沒有安裝按鈕（E12）、⌘K 沒有移除（E14）；Safari、Speedtest、UUID 的指令與轉成 JPEG 都正常
    - 轉成 WebP：使用者以 HEIC 試用，指令執行到 `cwebp` 後失敗，原因是它不支援 HEIC，Store 版的執行檔相同，結果也一樣，記在設計文件的已知問題。同一張圖的 JPEG 以同一個執行檔直接轉換成功，沒有再從介面操作
    - 上述操作刪除了安裝位置的 x86 執行檔；app 的簽章仍然有效，重新啟動後沒有重新部署
- [x] **T4** 新增個人 skill：給 GitHub 網址就加入 extension
  - 狀態：完成（2026-12-28）；必要
  - 位置：使用者的個人 skill 目錄，不在這個 repo，另外 commit
  - 範圍：
    - [x] 使用者給 GitHub 網址時：確認工作目錄狀態 → 查授權，附帶執行檔時列出並請使用者決定 → `add` → 跑 `RaycastBundledExtensionTests` → 取得同意後在 `Tinycast Dev` 試用 → 附上 commit message 等使用者決定
    - [x] 任何一步失敗時，把這次加入的檔案還原，並說明是哪個指令、什麼原因
    - [x] 只給 Store 網址或名稱時，找出對應的 GitHub 資料夾並請使用者確認
    - [x] 更新與從 repo 拿掉既有的內建 extension
  - 不含：修改 JS runtime 來支援新的 extension
  - 介面變更：無
  - 依賴：T3
  - 驗收：以一個還沒內建的小型 extension 走完整個流程，到 commit 前停止並還原；再以一個無法載入的 extension 確認會停止並還原。兩次結束後 repo 都沒有變化
  - 驗證層級：本機執行；啟動 `Tinycast Dev` 前先取得使用者同意
  - 執行結果（2026-12-28，M5、macOS 27.3、Node 24）。在 `/tmp` 的 repo 副本執行，內容和 T3 的 commit 相同，原因是當時 T3 還沒 commit：
    - 成功案例 `slugify`：加入 7 秒，`RaycastBundledExtensionTests` 7 項通過，沒有被忽略的檔案；使用者在 `Tinycast Dev` 試用兩個指令，都正常。到 commit 前停止並還原，副本和開始前相同
    - 失敗案例 `cyberpanel`：能建置，但 9 個指令在載入時都因缺少必填設定而出現 `Invalid URL`；測試失敗後還原，副本和開始前相同
    - 更新、拿掉與兩者的還原：在另一個副本執行指令確認，沒有建置 app，也沒有試用
