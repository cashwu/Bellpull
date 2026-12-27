# Raycast 延伸功能：設計

狀態：已實作，使用者試用後接受驗收；驗收當時未逐項實機驗證的項目列在 task 文件的 T5，之後使用者已確認沒有問題（2026-12-27）。task 見 [2026-12-26-raycast-extensions.md](../plans/archive/2026-12-26-raycast-extensions.md)，術語見 [glossary.md](glossary.md)。

## 要解決的問題

上游在 `c5328552`（#2143）以自己的原生 extension 取代了執行 Raycast extension 的功能。這個 fork 要能再次安裝並執行 Raycast extension。

成功條件：

- 移除前能安裝、執行的 Raycast extension，在目前的版本也能用同樣的方式安裝、執行。
- 上游的原生 extension 不受影響，之後合併上游時，衝突只出現在少數接線的位置。

「舊版」指移除前的最後一個 commit `bb0f014c`。它的行為說明在 `git show bb0f014c:docs/features/extensions.md`，以下稱「舊版說明」。本文件沒有提到的行為都照舊版說明。

## 使用者的決定（2026-12-26）

- Raycast 支援與上游的原生 extension host 並存，不互相取代。
- Raycast 支援預設關閉，開啟前要確認，不會因為備份或資料夾同步而自動開啟。

## 不做

- **取代或移除原生 extension**：兩者並存是使用者的決定。上游也持續修改原生 extension，移除會讓每次合併都衝突。
- **沿用舊版已安裝的 extension 與資料**：需要重新安裝。原因：上游的 v0.23.0 在啟動時已刪除 `extensions/`、`extension-data/` 等舊資料，沒有內容可以沿用。
- **iCloud 同步 extension**（舊版的 `ExtensionSyncSource`）：這個 fork 已停用 iCloud 同步。
- **透過資料夾同步 extension、它的設定或快速鍵**：安裝了什麼是每台 Mac 自己的狀態，而且同步等於替另一台 Mac 同意執行第三方程式碼。
- **舊版要求使用者改用原生 extension 的提示**（`RaycastBackupNotice`）。
- **舊版說明「What isn't supported yet」列出的項目**：`AI`、`BrowserExtension`、`WindowManagement`、`net`／`tls`、串流 HTTP、`spawn` 的互動輸入、`tools/` 等，維持不支援。
- **更新 JS runtime 的依賴**：沿用舊版已提交的 `RaycastRuntime.generated.js`，不安裝 npm 套件，也不升級 React 或 `@raycast/api`。

## 做法

把舊版的程式碼移植到獨立的目錄 `Tinycast/Features/RaycastExtensions/`，型別加上 `Raycast` 前綴，並使用自己的識別碼與資料位置。上游既有的檔案只加接線，不改原生 extension 的程式碼。

落選的做法：

- **revert `c5328552`**：之後已有 55 個以上的 commit 修改同樣的檔案，而且會移除原生 extension。
- **讓原生 extension host 執行 Raycast 的 bundle**：原生 host 的協定、元件與權限模型都不同，等於重寫，也會跟著上游的協定改變。
- **沿用舊的名稱與位置**：型別會撞名；`extensions.json`、`hotkey.extensionCommand.*` 等位置也已由原生 extension 使用。

### 與原生 extension 的分界

| 項目 | 原生 extension（上游） | Raycast 延伸功能 |
|---|---|---|
| 程式碼 | `Features/Extensions/` | `Features/RaycastExtensions/` |
| 開關 | `extensionsEnabled` | `raycastExtensionsEnabled` |
| 項目 ID | `extension-command:<id>` | `raycast-extension:<extension>/<command>` |
| 啟動器分類 | `AppEntry.Kind.extensionCommand` | `AppEntry.Kind.raycastCommand` |
| 面板畫面 | `PaletteMode.extensionCommand` | `PaletteMode.raycastCommand` |
| 快速鍵 | `HotKeyAction.extensionCommand` | `HotKeyAction.raycastCommand` |
| 設定頁 | Extensions | Raycast Extensions |

### 舊版功能的取捨

| 舊版功能 | 這次 | 說明 |
|---|---|---|
| JavaScriptCore runtime、`@raycast/api` 與 Node 相容層 | 恢復 | 沿用已提交的 JS 檔 |
| List、Grid、Detail、Form、ActionPanel、搜尋列選單、Toast、HUD、確認視窗 | 恢復 | |
| 從 Raycast Store、GitHub、本機 Raycast、資料夾安裝 | 恢復 | |
| 檢查與安裝 Store 更新 | 恢復 | 只在打開設定頁時檢查 |
| 指令參數、偏好設定、OAuth 登入 | 恢復 | |
| 選單列指令、背景更新 | 恢復 | |
| 快速鍵、別名、最愛、隱藏、自訂圖示 | 恢復 | |
| `raycast://`、`com.raycast://` 與 `tinycast://extensions/…` 連結 | 恢復，但改為先詢問 | 見 R8 |
| 清理安裝殘留檔案 | 恢復 | |
| 備份帶入「顯示於啟動器」與自訂圖示 | 不恢復 | 見 R3 |
| iCloud 同步 | 不恢復 | 見「不做」 |

## 行為規則

- **R1 並存**：兩種 extension 的開關、安裝、資料、快速鍵、啟動器項目互不影響。同名的 extension 可以同時安裝在兩邊。啟動器中各有自己的區段與標籤。
- **R2 開關與同意**：
  - 預設關閉。關閉時不掃描磁碟、不顯示項目、不建立 JavaScript context，也不執行背景更新與選單列指令。
  - 開啟前要先確認，說明它會執行第三方程式碼；取消就維持關閉。
  - 執行中關閉時，停止執行中的指令，移除選單列圖示與啟動器項目；已安裝的檔案與設定保留，重新開啟後可以繼續用。
- **R3 不能由外部開啟**：
  - `raycastExtensionsEnabled`、`raycastExtensionsShowInLauncher`、`raycastExtensionPackageManager`、`raycastExtensionSearchPaths` 四個設定都不進備份、`settings.json` 與資料夾同步。匯入的檔案含有這些 key 時忽略。原因：第一個代表同意執行第三方程式碼；其他三個只和這台 Mac 安裝的內容與工具有關。
  - 自訂圖示同樣只留在這台 Mac。
- **R4 資料位置**：都在 `~/Library/Application Support/<bundle id>/` 之下，不和原生 extension 共用，也不碰舊版的位置：

  | 內容 | 位置 |
  |---|---|
  | 已安裝的 extension | `raycast-extensions/<name>/` |
  | 偏好設定、LocalStorage、Cache、OAuth token | `raycast-extension-data/<name>.json` |
  | extension 自己的檔案 | `raycast-extension-support/<name>/` |
  | 指令的副標題、背景更新與選單列狀態 | `raycast-extension-commands.json` |
  | 從 Store 安裝的版本 | `raycast-extension-versions.json` |

- **R5 移除 extension**：刪除 R4 中屬於它的內容，以及它的快速鍵、別名、最愛、隱藏狀態、排名與自訂圖示。其他 extension 和原生 extension 的不動。隨 app 打包的不能移除，也不能安裝同名的其他版本，見[內建 Raycast 延伸功能](2026-12-27-bundled-raycast-extensions.md)。
- **R6 安裝失敗或取消**：不留下安裝到一半的 extension；重新安裝失敗時，原本的版本保留。
- **R7 執行位置**：只在主程式執行。設定視窗的程序只讀取清單與狀態，修改都交給主程式。
- **R8 連結**：
  - `raycast://extensions/<owner>/<extension>/<command>`、`com.raycast://` 與 `tinycast://extensions/…` 執行已安裝的指令。連結來自 Tinycast 以外時，先詢問使用者，可以選擇一律允許；和其他 `tinycast://` 連結的規則相同。原因：上游後來規定所有會執行指令的外部連結都要詢問，這裡沒有理由例外。舊版不會詢問。
  - `raycast://extensions/<owner>/<extension>?source=webstore` 只開啟設定頁並找到該 extension，不會自動安裝；內建的標示「內建」，沒有安裝按鈕。
  - 功能關閉時不執行，提示到設定開啟。
  - 同時安裝 Raycast 時，由 macOS 決定 `raycast://` 由哪個 app 開啟。
  - extension 自己呼叫 `open("raycast://…")` 時留在 Tinycast 內處理，不詢問。
- **R9 關閉期間的快速鍵與別名**：保留，不清除，重新開啟後恢復作用。
- **R10 退出**：結束 Tinycast 時停止所有執行中的指令。
- **R11 翻譯**：新增的介面文字都有英文與繁中。介面稱為「Raycast 延伸功能」，和原生的「延伸功能」區分。extension 自己提供的文字不翻譯。

### 和舊版說明的其他差異

- 啟動器列的 extension 圖示比舊版略大：現在由啟動器共用的圖示元件顯示，Raycast 的圖示佔 83%，舊版是 76%。
- 設定頁打開時會讀取安裝目錄來顯示清單，即使功能關閉。R2 的「不掃描」指主程式。
- 關閉面板時依設定重設畫面，正在執行的指令不會因此停止，等計時重設時才停止。
- 啟用、移除 extension 與清理殘留檔案的確認，改用設定頁的確認視窗。
- extension 或指令的名稱會離開自己的資料夾時（例如 `..`），拒絕安裝。名稱和已安裝的另一個 extension 會對應到同一份資料時（例如 `hello` 與 `@hello`）也拒絕。
- 關閉設定視窗時，進行中的 Store 安裝與更新會繼續；從 GitHub 建置則會取消。
- 清理殘留檔案時略過正在進行的安裝。

## 權限與系統設定

- `Tinycast.entitlements` 加回 `com.apple.security.cs.allow-jit`。原因：沒有它，正式版（hardened runtime）的 JavaScriptCore 只能用較慢的直譯模式。它適用整個主程式。
- `Info.plist` 加回 `raycast` 與 `com.raycast` 兩個 URL scheme。
- extension 以 Tinycast 的身分執行，能使用 Tinycast 已取得的檔案、輔助使用等權限，沒有原生 extension 的逐項授權。這和舊版相同，所以需要 R2 的確認。

## 對上游檔案的修改

只在下列位置加接線；合併上游後要確認它們仍在：

- `AppCore`、`ProcessRole` 的使用處：建立與啟動 `RaycastExtensionManager`、`RaycastExtensionCoordinator`。
- `AppEntry.Kind`、`PaletteMode`、`HotKeyAction` 加上新的 case，以及編譯器要求補上的 `switch`。
- `RootPaletteView` 與 `PaletteScreen`、`PaletteState`、`PaletteWindowController`：新畫面、搜尋列選單、Form 的鍵盤處理與登入期間保留畫面。
- 設定：`SettingsTab`、設定搜尋、`SettingsWire`、`MainAppStatus`、`SettingsAction`、`AppSettings`。
- `Zlib`：舊版有而上游已移除的壓縮函式，放在新檔案，不改上游的檔案。

## 合併上游時的檢查

- 上游如果再次使用 `raycast-extension:` 或 `raycast` scheme，或移除 `JavaScriptCore` 所需的 entitlement，要重新確認本文件的分界。
- `Tinycast/Resources/RaycastRuntime.generated.js` 與 `Scripts/raycast-runtime/` 上游已刪除，合併時保留 fork 的版本。

## 驗收範例

沒有特別說明時，功能已開啟。

| 編號 | 情境 | 預期 | 規則 |
|---|---|---|---|
| E1 | 從沒開啟過這個功能 | 沒有讀取 extension 目錄，沒有啟動器項目，沒有 runtime | R2 |
| E2 | 在設定開啟，確認視窗按取消 | 開關維持關閉 | R2 |
| E3 | 開啟後目錄中有一個含兩個指令的 extension | 啟動器出現兩個項目，ID 是 `raycast-extension:<extension>/<command>` | R1 |
| E4 | 執行中的指令還沒結束時關閉功能 | 指令停止，項目消失；檔案與資料還在，再開啟後項目回來 | R2 |
| E5 | 匯入的備份或 `settings.json` 含 `raycastExtensionsEnabled: true` | 仍是關閉 | R3 |
| E6 | 匯出備份與產生 `settings.json` | 不含四個設定的任何一個 | R3 |
| E7 | 原生與 Raycast 各有一個 `hello/greet`，並各自設定快速鍵 | 按鍵各自執行自己的指令；移除 Raycast 的那個後，原生的快速鍵還在 | R1、R5 |
| E8 | 移除一個有偏好設定、快速鍵、別名、最愛的 extension | R4、R5 列出的內容都清除，另一個 extension 的資料不變 | R5 |
| E9 | 安裝的資料夾沒有建置好的指令檔 | 顯示錯誤，目錄中沒有新的 extension | R6 |
| E10 | 重新安裝時複製失敗 | 原本的版本仍可執行 | R6 |
| E11 | 執行一個 List 指令並輸入文字 | 顯示清單，依標題、副標題與關鍵字篩選，Enter 執行第一個動作 | |
| E12 | 執行會丟出錯誤的指令 | 顯示失敗畫面與訊息，app 繼續運作，下一個指令能正常執行 | |
| E13 | Form 填寫後按 ⌘↵ | extension 收到各欄位的值 | |
| E14 | 指令 `push` 一個畫面後按 Escape | 回到上一個畫面，搜尋文字與選取列恢復；再按一次離開指令 | |
| E15 | 缺少必填的偏好設定 | 不執行，提示前往設定 | |
| E16 | 外部 app 開啟 `raycast://extensions/a/hello/greet` | 詢問後才執行；取消就不執行 | R8 |
| E17 | 功能關閉時開啟同一個連結 | 不詢問也不執行，提示功能關閉 | R8 |
| E18 | 開啟 `raycast://extensions/a/hello?source=webstore` | 開啟設定頁並顯示該 extension，沒有安裝 | R8 |
| E19 | 功能關閉後重新啟動 app，再開啟功能 | 之前設定的快速鍵與別名仍有效 | R9 |
| E20 | `no-view` 指令宣告 `interval` 並啟用背景更新 | 到期時執行，只更新副標題，不顯示 Toast 或 HUD | |
| E21 | 執行 `menu-bar` 指令 | 選單列出現圖示與選單；移除 extension 後消失 | R5 |
| E22 | OAuth 登入等待瀏覽器時面板被隱藏 | 指令不會被重設；離開指令時登入取消 | |
| E23 | 從沒有連線的網路安裝 Store extension | 顯示錯誤，沒有留下檔案 | R6 |
| E24 | 介面切到繁中 | 設定頁與面板中這個功能的文字都是繁中 | R11 |
| E25 | 從本機的 Raycast 匯入 | 列出的 extension 複製到 `raycast-extensions/`，Raycast 的檔案不變 | R4 |
