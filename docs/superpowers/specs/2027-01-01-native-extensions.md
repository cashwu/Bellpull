# 原生延伸功能

[開發進度](../plans/2027-01-01-native-extensions.md) · [術語](glossary.md)

## Hello World

只供開發者試用信任的本機執行檔。從專案根目錄在 fish 執行以下指令，先關閉已開啟的 Bellpull Dev。

```fish
swift build --product BellpullHello
xcodebuild build -project Bellpull.xcodeproj -scheme Bellpull -configuration Debug -destination 'platform=macOS,arch=arm64' -derivedDataPath build/DerivedData -quiet
env BELLPULL_HELLO_EXECUTABLE="$PWD/.build/debug/BellpullHello" "build/DerivedData/Build/Products/Debug/Bellpull Dev.app/Contents/MacOS/Bellpull Dev"
```

- R1 只有 Debug 的啟動器在環境變數指定絕對路徑、搜尋文字為 `hello world` 時顯示範例。按 Return 才執行，不經 shell 或 `ProcessRole`，不繼承 Bellpull 的環境變數。這是開發者指定的本機程式，沒有沙盒隔離。沒有掃描、安裝、持久化或授權入口。
- R2 從本機 Tinycast `v0.23.0`（`9c27be6a`）的 `Tinycast/Features/Extensions/` 取用 `Model/Protocol/` 的 TinycastProtocol v1.0.0 與 `Service/ExtensionSession.swift` 的啟動、版本與停止邏輯，按範例裁減。© 2026 Abue Ammar，沿用 [AGPL-3.0](../../../LICENSE)。不修改產生檔，不依賴私有 SDK。
- R3 BellpullKit 透過標準輸入與輸出傳送 API 1.0 的 start、render、event 和 stop。使用 PipeFraming 的四位元組小端序長度與 JSON，每幀最多 8 MiB。只顯示 detail 純文字和單一動作。動作標題由範例依語言提供。動作帶回畫面版本，等待回覆時不重送；舊版本不能蓋過新畫面。
- R4 改變查詢、切換模式或隱藏面板就停止，500 毫秒後仍在執行則強制結束。正常退出 app 時立即終止執行中及等待停止的子程序。啟動失敗或異常退出顯示錯誤，允許重試。重試時立即清除錯誤並顯示載入狀態。維持 [舊資料處理](../../migrations.md#native-extension-leftovers)、Raycast 指令與深層連結。

## 本機套件

先依 [TDD 建置設定](../../tdd.md#簽章設定) 建置簽署過的 Bellpull Dev，再從專案根目錄執行下列指令。也可透過環境變數 `SIGN_IDENTITY` 指定同團隊的簽章身分。

```fish
Scripts/package-native-extension.sh BellpullHello demo
```

- R5 腳本建置指定 SwiftPM product 的 Release 版，將單一執行檔簽署為 `com.cash.bellpull.native.<id>`，產生 `build/native/<id>.bellpull`。識別碼以小寫英文字母起頭，可含小寫字母、數字和連字號，最長 63 字元。沿用 R3 的單一指令協定。
- R6 在設定的「原生延伸功能」選取檔案。安裝與執行時都檢查 Apple 簽章鏈、與目前 Bellpull 相同的 Team ID 及套件識別碼。相同識別碼取代舊版，失敗保留原版。每次安裝須重新在設定頁核准。套件在沙盒外執行，可存取使用者檔案與網路。
- R7 啟動器輸入完整的 `native demo`（其他套件用各自的識別碼）再按 Return。未核准只顯示提示。核准限該次安裝的檔案內容，撤銷或更新時主程式收到設定變更便停止工作階段。執行檔和核准清單放在各版 Application Support 的 `NativePackages`，不進備份或資料夾同步。舊資料及 Debug 範例入口不變。

## 驗收範例

- E1 指定範例並輸入 `hello world`，第一次 Return 顯示「哈囉，世界！」，再按一次顯示「哈囉，Bellpull！」。英文分別為 Hello, World! 和 Hello, Bellpull!。
- E2 離開後子程序結束。舊程序的遲到回覆不能改動新畫面。
- E3 指定執行後立即失敗的程式，顯示錯誤後仍可回到一般搜尋。
- E4 未指定、相對路徑或 Release 版不開啟範例。既有 Raycast 行為、舊資料處理不變。

- E5 安裝 demo，未核准不能啟動，核准後能看到問候並更新。再裝同一識別碼只保留一筆，須重新核准。
- E6 其他團隊、無效簽章或內容遭替換的套件不能執行。無效更新不破壞可用版本。
- E7 設定撤銷後，主程式不得沿用舊核准。取消安裝時保留原本狀態。

## 內建 UUID Generator

- R8 隨 app 內建，在「原生延伸功能」獨立核准一次，撤銷即停用。關閉 Raycast 仍可使用，不自動授權。沿用舊指令 ID、深層連結確認流程、偏好與 `uuidHistory`，不重複匯入。UUID 深層連結預設只找內建指令，未核准時不轉交同名套件。明確指定 `@scope` 時只找該套件。
- R9 數量空白預設 1，只接受 1～10,000 的十進位整數。批次以 CRLF 分隔。產生成功才增加紀錄，轉換不增加。錯誤或產生時取消不改剪貼簿與紀錄。
- R10 歷史由新到舊，單筆複製、全部依偏好複製或貼上、刪除選取的一筆、確認後清空。重複值保留未選取的紀錄。

| 舊指令（保留識別碼） | 原生動作 |
|---|---|
| generate | UUID v4 |
| generateV5 | 以名稱與設定的命名空間產生 UUID v5 |
| generateV7 | UUID v7，可選 Base32 |
| generateUlid | 依序產生 ULID |
| generateTypeID | 帶前綴的 TypeID |
| parseTypeID | 解碼為 UUID |
| packTypeID | 以 suffix 參數作前綴組裝 UUID |
| formatUuid | 保留原大小寫並補連字號 |
| viewHistory | 查閱與管理紀錄 |

- R11 程式隨 app 放在 `Contents/Helpers/UUIDGenerator`，每次執行啟動一個獨立程序。BellpullKit 的 `UUIDCommand` 經 PipeFraming 傳送指令、參數、大小寫、命名空間及 Base32 選項，回傳值清單或錯誤。主程式檢查核准、保存紀錄、顯示清單及交付結果。取消或撤銷後丟棄未完成的結果。
- R12 保留 `raycast-extension:uuid-generator/<command>`、既有 manifest 與圖示，沿用原本的參數欄位、快速鍵、別名、最愛、隱藏狀態、排名和自訂圖示。舊版部署換成只有資產和 manifest 的相容目錄；目錄清理不移除 UUID 資料。啟動器只使用 app 內的 manifest，舊 JS 即使殘留也不載入。
- R13 v5 相同輸入每筆都相同。ULID 保持大寫。ULID、UUID v7 與 TypeID 同批遞增。TypeID 解碼接受大寫輸出，回傳小寫 UUID。格式化沿用舊版移除非十六進位字元的規則。指令名稱可用英文或目前介面語言搜尋。

### 驗收範例

- E8 Raycast 關閉時在原生延伸功能核准，九個指令各出現一次。舊深層連結仍經外部確認。撤銷後即使 Raycast 開啟也不執行。
- E9 DNS 命名空間與 `www.example.com` 得 `2ed6657d-e927-568b-95e1-2665a8aea6a2`。批次 2 產生兩筆。0、2abc、10001 或取消操作不寫入。
- E10 歷史含兩筆相同值時只刪選中一筆。重新啟動或再次部署不重複寫入。損毀的歷史不得以空清單覆寫。

## 內建 Speedtest

- R14 在「原生延伸功能」獨立核准，撤銷即停止。保留 `raycast-extension:speedtest/index`（測試網路速度）和 `raycast-extension:speedtest/history`（測速歷史記錄），沿用 R8、R12 的連結確認、設定與相容部署方式。兩個指令都不載入 JS。
- R15 [官方 CLI 1.2.0](https://install.speedtest.net/app/cli/ookla-speedtest-1.2.0-macosx-universal.tgz) 隨附文件只列個人非商業命令列用途。確認整合授權前不開放實際測速，只以隔離假 CLI 驗收。Bellpull 不下載或散布 CLI。日後由使用者自行取得官方 macOS universal 執行檔，每次執行前核對固定 SHA-256（`0835368cb794a0b3652572e34cd6367b849adf66c5649ff6e209b248cd9c2af0`），只執行已驗證的副本。
- R16 首次測速須另行同意 [授權合約](https://www.speedtest.net/about/eula)、[使用條款](https://www.speedtest.net/about/terms) 與[資料處理](https://www.speedtest.net/about/privacy)。同意僅存本機，不備份、不同步，撤銷或 CLI 版本變動須重問。顯示延遲、下載及上傳進度，支援取消與重測。僅成功退出後記錄一次。省略儀表圖片和下載快取操作。
- R17 查閱歷史不需測速同意。沿用 `speedtest-history:` 各筆 JSON 與每秒位元組單位，依日期由新到舊顯示，日期與時間按本機時區及地區格式呈現，儲存仍用 ISO 8601。即時進度與摘要的延遲固定顯示一位小數（ms），速度最多兩位小數（Mbps）。支援拷貝摘要、開啟 Speedtest 結果、刪除及確認清空。保留 10、50（預設）、100 或自訂 1～1000 筆。天數 1～3650，空白或 0 不限。關閉儲存時仍清除到期紀錄。自訂筆數尚未填寫過時預設為 50。無效設定須指出範圍，儲存失敗仍顯示測速結果。確認清空時一併刪除無法解碼的測速歷史項目。

### 驗收

- E11 關閉 Raycast 仍可核准、查看並刪除舊紀錄。撤銷後指令消失。舊部署重跑不重複列出、不清除自訂設定。
- E12 拒絕條款或驗證失敗不啟動假 CLI。取消後程序退出，失敗或取消不記錄。重複成功訊息只記一次。
- E13 自訂筆數與天數依 R17 生效，設定無效不刪資料。一般建置的測速入口顯示授權待確認，不啟動 CLI。

## 內建 Safari

- R18 在「原生延伸功能」獨立核准，關閉 Raycast 仍可使用。撤銷時取消工作並關閉搜尋畫面。沿用 R8、R12 的深層連結確認與相容部署方式，保留 `raycast-extension:safari/<command>`、原始 manifest、圖示、捷徑、排名、偏好及 `bookmarkTagColor`。未核准不執行。明確指定 `@scope` 的連結只找該套件。
- R19 BellpullKit 的 `SafariCommand` 以唯讀方式搜尋本機資料。書籤與閱讀列表取自 Safari 的 Bookmarks.plist，iCloud 分頁取自本機 CloudTabs.db，瀏覽記錄依所選 Safari 或 Safari Technology Preview 讀取 History.db。搜尋不對外取得網站圖示。拼音預設關閉、模糊比對預設開啟。搜尋結果先依標題完全相符、連續字串相符、有限間距的模糊相符排序，再套用筆數上限。同網址的歷史紀錄保留最相符的一筆，同分取最新。搜尋期間重用成功讀取的分頁與書籤，分頁讀取失敗時於下一次查詢重試，分頁失效時中止操作並更新清單。缺少 iCloud 分頁資料庫視為沒有遠端分頁。閱讀列表預設依閱讀狀態分組，可隱藏已讀。依資料夾篩選書籤、修改標籤顏色。自動化與完全取用磁碟分別提示，部分資料無法取得時保留其他來源的結果。
- R20 使用 Safari 自動化操作分頁及視窗，私密視窗與回復上次視窗另需「系統事件」自動化與輔助使用。操作前重新核對視窗 ID、分頁順序、標題、網址與選取狀態；變動就中止。關閉其他分頁前顯示保留分頁與關閉數量，確認後再次核對。取消或失去核准不得繼續交付結果。
- R21 「將標題以連結形式拷貝到剪貼簿」的 AI 整理須另外在這台 Mac 啟用，不從舊偏好、備份或同步授權。只交給 Bellpull 已設定的預設模型一個標題，不附網頁內容或網址。未開啟、模型不可用或失敗時沿用原標題。撤銷後須重新啟用。其他拷貝動作不用 AI。

| 原指令 ID（原生版沿用） | 行為 |
|---|---|
| `cloud-tabs` | 搜尋本機分頁，可包含其他 iCloud 裝置，切換或關閉本機分頁 |
| `search-all` | 空查詢列分頁，輸入後整合分頁、書籤、瀏覽記錄，各最多 6、6、8 筆 |
| `reading-list` | 搜尋閱讀列表 |
| `search-bookmarks` | 搜尋書籤與篩選資料夾 |
| `search-history` | 搜尋瀏覽記錄，網址去重，最近的在前，最多 100 筆 |
| `add-to-reading-list`、`add-clipboard-to-reading-list` | 把目前分頁或剪貼簿中的單一網頁網址加入閱讀列表 |
| `copy-to-clipboard`、`copy-title-as-link-to-clipboard` | 拷貝目前網址或 Markdown 與 HTML 連結 |
| `copy-all-tab-urls`、`copy-all-tabs-as-links` | 拷貝最前方視窗全部有效分頁的網址或連結清單 |
| `close-other-tabs`、`duplicate-tab` | 保留目前分頁並關閉其他分頁，或複製目前分頁 |
| `new-window`、`new-private-window`、`reopen-last-session` | 新增視窗、私密視窗或重新打開上次的所有視窗 |

### 驗收

- E14 在 Raycast 停用時核准 Safari，搜尋隔離書籤，撤銷後查不到指令。升級不載入舊 JS 或 SafariTabs，不重複列出也不刪資料。
- E15 用暫存 plist、SQLite 和假分頁驗證搜尋、篩選、閱讀狀態及權限不足的部分結果。
- E16 假 Safari 在關閉確認期間切換或關閉分頁，原指令中止。使用者拒絕時不關閉。驗證各視窗操作與拷貝內容。
- E17 假 AI 未經另外啟用收不到標題，啟用後只收到目前標題，失敗仍能拷貝原連結。

## 內建圖片處理

- R22 獨立核准 13 個指令，沿用 sips 的指令識別碼、偏好、快捷鍵與深層連結確認。撤銷取消工作。輸入支援 Finder 和剪貼簿。剪貼簿優先讀取檔案網址，否則逐項處理圖片。同一項目依點陣圖、PDF、SVG 的順序選擇。舊快速連結保留目的格式、尺寸與圖樣，沿用純色值，其他圖樣使用原生效果，不執行連結中的腳本。
- R23 依可用編碼器處理靜態圖片，拒絕動畫和多頁。解碼失敗或可從檔頭長度、結尾標記辨認的截斷檔會中止整批，不交付結果。靜態 SVG 與單頁 PDF 的點陣處理另存 PNG，SVG 最佳化保留向量。不提供 DDS 輸出。保留 .heif 副檔名時使用 HEIC 編碼器。系統支援時可寫入 AVIF 和單張 HEICS，WebP 經 PNG 和隨附 cwebp，SVG 描圖使用隨附的 Potrace，在 Apple Silicon 上需要 Rosetta。JPEG XL 與 SVG 最佳化使用本機選裝的 cjxl 和 SVGO。缺工具時提示，不自動下載。壓縮率、色彩、檔案大小和效果可與舊版不同。
- R24 保留可用的 Core Image 濾鏡、九種圖樣、尺寸與預覽。旋轉支援數值、四則運算、括號與 π，沿用度或弧度偏好。
- R25 支援同資料夾、取代、剪貼簿、預覽程式、下載項目與桌面。未設定輸出方式時（含升級）預設另存同資料夾，已儲存的選擇不變，無來源資料夾時存下載項目。改格式一律另存，撞名自動編號。同格式取代逐批確認，全部處理成功才替換，保留相鄰備份。檔案輸出沿用來源的 POSIX 讀寫位元，無來源時採用系統預設權限。

### 驗收

- E18 核准後在停用 Raycast 時仍可啟用 13 個指令，撤銷後不能執行，不載入 JS。
- E19 以合成圖片驗證翻轉、旋轉、調整尺寸、縮放、補邊、濾鏡、產圖、去背、移除透明度、清除 EXIF 與最佳化。
- E20 HEIC 轉 WebP 可解碼，缺工具、解碼失敗與動畫或多頁分別提示。
- E21 驗證六種輸出、撞名、備份、拒絕、取消與部分失敗保護原檔。
