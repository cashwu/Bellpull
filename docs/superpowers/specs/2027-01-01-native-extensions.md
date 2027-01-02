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
