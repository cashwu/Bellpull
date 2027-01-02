# 內建 Raycast 延伸功能：設計

狀態：完成（2026-12-28）。task 見 [2026-12-27-bundled-raycast-extensions.md](../plans/archive/2026-12-27-bundled-raycast-extensions.md)，術語見 [glossary.md](glossary.md)。安裝與執行 Raycast 延伸功能的既有規則見[原設計](2026-12-26-raycast-extensions.md)，以下寫成「原 R<n>」。

## 已移到原生執行的指令

UUID Generator 已改依[內建 UUID Generator](2027-01-01-native-extensions.md#內建-uuid-generator) 的規則核准、建置和執行。下文的四個來源保留供追溯，JS 建置與載入只適用於 Image Modification。[Safari](2027-01-01-native-extensions.md#內建-safari)、[Speedtest](2027-01-01-native-extensions.md#內建-speedtest) 與 UUID 的 manifest 與圖示仍隨 app 部署，保留同名保護及 R3 的資料，不走 R4 退役清除。

## 要解決的問題

使用者想逐步不再依賴 Raycast 的 extension 來源。目前常用的 4 個 extension 都是從 Raycast Store 下載的建置結果：每台 Mac 要各自安裝，來源改版或下架時無法控制，也沒有可以修改的原始碼。

例子：在另一台 Mac 裝好 Bellpull 後，要再到設定逐一搜尋並安裝 Safari、Speedtest 等 extension；期望是裝好 Bellpull、開啟 Raycast 延伸功能後就能用。

成功條件：

- 4 個 extension 的原始碼與建置結果都在這個 repo，建置 Bellpull 時自動打包，不需要 npm 或網路。
- 內建的 extension 不能再以同名的其他版本安裝。
- 換成內建版時，原本的偏好設定、快速鍵、別名與紀錄都保留。
- 使用者給一個 GitHub 網址，Claude 就能照固定流程確認它能建置、安裝與執行，再加入 repo。

## 使用者的決定（2026-12-27）

- repo 同時保存原始碼與建置結果。
- 內建的 extension 固定存在，設定頁不提供移除與更新；要拿掉時從 repo 刪除並重新打包。
- 新 skill 放在個人的 skill 目錄，不進這個 repo；機械性的步驟寫成 repo 的腳本。
- 從 repo 拿掉內建 extension 後，清除它的快速鍵、別名、最愛與隱藏狀態，保留偏好設定與紀錄（R4）。
- Image Modification 附帶的執行檔保留，並補齊授權資訊。

由 Claude 決定：

- 4 個 extension 使用目前安裝的版本（同一個 commit），不順便更新。原因：來源和使用者正在用的相同。打包方式和 Store 版不同（探針 P1），實際行為由 T3 試用確認。
- 沿用「Raycast 延伸功能」的開關與開啟前的確認（原 R2），內建的也要開啟後才會執行。原因：內建不代表使用者同意執行第三方程式碼，也不必多一套開關。
- 部署失敗時以 HUD 提示，不擋住其他 extension（R6）。

## 不做

- **移除 Raycast Store、GitHub、本機 Raycast 與資料夾等安裝方式**：使用者要逐步移除，還沒內建的 extension 仍需要它們。
- **改寫成原生功能**：這次只換來源，仍由既有的 JS runtime 執行。
- **打包 Bellpull 時建置 extension**：需要 npm 與網路，Safari 還要編譯 Swift（實測約 3 分鐘）。
- **停用或移除單一內建 extension**：使用者決定。不想看到的指令可以用既有的方式個別隱藏。
- **自動檢查內建 extension 的新版本**：要更新時重新給 GitHub 網址即可。
- **原始碼中的 `metadata/` 與 `media/`**：商店的宣傳圖，三個 extension 共約 21 MB。其餘原始碼都保留，包含 `src/tools/`、`src/widgets/`，它們是建置的進入點。
- **建置結果中的 `tools/`、`widgets/`、`plugin.json` 與 source map**：Bellpull 不會使用，原本的安裝也不複製。
- **支援不是用 `ray` 建置的 extension，或含 Rust 的 extension**：目前沒有需要；腳本遇到時報錯停止。
- **掃描第三方程式碼的安全性**：不在需求內。skill 只確認授權與能否執行。
- **補齊 JS runtime 缺少的 API**：維持原設計的「不做」；用到不支援 API 而無法載入的 extension 不加入。

## 做法

1. 腳本從 GitHub 下載 extension、以 npm 與 `ray` 建置，把原始碼與建置結果放進 repo。
2. Xcode 把建置結果整個資料夾打包進 app。
3. 功能開啟時，Bellpull 把內建 extension 複製到既有的安裝位置（部署），之後的清單、執行、設定與資料都走原本的流程。
4. 使用者安裝的入口拒絕同名的 extension。

### 檔案位置

| 內容 | 位置 |
|---|---|
| 建置結果（會打包進 app） | `Bellpull/Resources/RaycastExtensions/<name>/`：`package.json`、每個指令的 `.js`、`assets/`、`node_modules/`（有才放）、`THIRD-PARTY-LICENSES.txt`（有打包 npm 套件才有） |
| 原始碼（不打包） | `RaycastExtensions/<name>/source/` |
| 來源紀錄 | `RaycastExtensions/<name>/source.json`：GitHub 的 repo、路徑與完整 commit SHA |
| 授權 | `RaycastExtensions/<name>/LICENSE`：來源 repo 的授權全文；附帶的執行檔另外放在 `RaycastExtensions/<name>/third-party/` |

`THIRD-PARTY-LICENSES.txt` 是打包進這些檔案的 npm 套件的授權全文，由腳本產生。原因：`ray` 把套件編進 JS 時不會附上授權。

`<name>` 是 manifest 的 `name`，其中的 `/` 換成 `-`，和既有的安裝資料夾相同。

兩個目錄各有一個 `.gitattributes`，內容是 `* -whitespace`；`.gitignore` 在最後依序加上 `!/Bellpull/Resources/RaycastExtensions/**` 與 `.DS_Store`。原因：第三方檔案有 578 行 `git diff --check` 的輸出，會讓完整驗證失敗；`node_modules/` 被忽略，Speedtest 需要的 `tar` 就不會進 repo。

### 第一批 extension

| 名稱 | `<name>` | `raycast/extensions` 的 commit | 授權 |
|---|---|---|---|
| Safari | `safari` | `1859b4a589d9a942663a061d47db82ba494100df` | MIT |
| Speedtest | `speedtest` | `7fd2e866541a09288f827d1f39d26f7a1af59d12` | MIT |
| UUID Generator | `uuid-generator` | `886cbd73fe377ad1d8f0c17083e6cd4c96748a33` | MIT |
| Image Modification | `sips` | `ea4cb20d29f5da2575983aff223640fceb97f576` | MIT；附帶的執行檔見下方 |

`sips` 附帶三種執行檔，這個 repo 是公開的，放進來就是再散布。`assets/` 內原有的授權檔保留，另外在 `RaycastExtensions/sips/third-party/` 補上：

| 執行檔 | 授權 | 要補的內容 |
|---|---|---|
| `potrace` 1.16（和官方發布的 x86_64 執行檔相同） | GPLv2 | 同版本的原始碼壓縮檔 |
| `pngout` | 只允許在免費散布的非商業專案中再散布，並在一般使用者看得到的地方標示作者 | 作者姓名與網站，寫在 `RaycastExtensions/README.md`；這份 README 只放這類標示，不列出內建清單 |
| `cwebp`、`dwebp` 1.3.2（和 Google 發布的 macOS 執行檔相同） | libwebp 是 BSD。兩者都靜態連結 libpng 1.6.39 與 zlib 1.2.13；`cwebp` 另含 libjpeg-turbo 2.1.5.1、libtiff、Zstandard 1.5.5、LERC、liblzma 5.4.3 與 libdeflate | 上述各套件的授權全文，libwebp 含 `PATENTS`、LERC 含 `NOTICE` |

`cwebp`、`dwebp` 的版本由 `-version` 確認，extension 附的 README 寫的 1.3.0 不正確。其中靜態連結的套件由執行檔中的字串判斷；沒有發現 GPL 的 jbigkit。libtiff、LERC 與 libdeflate 查不到確切版本，授權全文分別取自 4.5.1、4.0.0 與 1.18。

Safari 編譯出的 `SafariTabs` 使用 Raycast 的 `extensions-swift-tools` 1.0.5，它的 repo 沒有授權檔，沒有內容可以補（2026-12-27 查）。

## 行為規則

- **R1 打包**：`Bellpull/Resources/RaycastExtensions/` 中的每個資料夾就是一個內建 extension，加入或移除資料夾不必改專案檔或 Swift 程式碼。內容與執行權限原樣進入 app。
- **R2 部署**：功能開啟時（包含啟動時已開啟），先部署再掃描清單。
  - 安裝位置沒有這個 extension、有的是使用者安裝的版本、內容版本和 app 內的不同，或缺少 `package.json`、任何一個指令的 `.js` 時，以內建版整個取代。
  - 正規化後同名的資料夾（R5 的比對規則，例如內建 `hello` 時的 `@hello`）也移除，並比照 R4 清除它的快速鍵等。原因：兩者共用同一份資料，不能並存。內建版部署成功後才移除；在不分大小寫的磁碟上和內建版是同一個資料夾時，已經被取代，不再刪除。
  - 內容版本相同時不寫入。
  - 只從安裝位置執行，不從 app 內執行。原因：extension 可以改寫自己的檔案，例如 `sips` 轉 WebP 時會刪除另一種架構的執行檔；在 app 內這樣做會讓簽章失效。
  - extension 改寫自己的 `assets/` 後，不會因此重新部署。真的損壞時的修復方式：關閉功能、刪除安裝位置中它的資料夾、再開啟功能；資料不受影響。
- **R3 保留資料**：部署只換程式，不動偏好設定、LocalStorage、OAuth token、extension 自己的檔案、快速鍵、別名、最愛、隱藏狀態與自訂圖示。取代只差大小寫的版本後，「清理殘留檔案」也不會把這些資料當成殘留。同時清掉它的 Store 版本紀錄，不再檢查更新。
  - 例外：取代前的版本有、內建版沒有的指令，比照 R4 清除它的快速鍵、別名、最愛、隱藏狀態與排名。原因和 R4 相同。
- **R4 從 repo 拿掉後**：下次部署時，移除由部署產生、但已不在 app 內的 extension 程式。
  - 一併清除它的快速鍵、別名、最愛、隱藏狀態、排名、自訂圖示與背景更新狀態。原因：留著的快速鍵會繼續占用按鍵，而且沒有地方可以清除。
  - `raycast-extension-data/` 與 `raycast-extension-support/` 中的資料保留，可用既有的「清理殘留檔案」清除。
  - 清除只影響這台 Mac：資料夾同步本來就不包含 Raycast 指令的快速鍵、別名與最愛。
  - 使用者自己安裝的不受影響。app 內找不到內建目錄時什麼都不做。
- **R5 不能安裝同名的版本**：從 Store、GitHub、本機 Raycast 或資料夾安裝時，名稱和內建的相同就拒絕，原本的內建版不變。
  - 名稱比對沿用原設計的規則：去掉 `@`、`/` 換成 `-`，不分大小寫。和作者無關。
  - Store 的搜尋結果與 `raycast://…?source=webstore` 開啟的畫面標示「內建」，沒有安裝或重新安裝按鈕。
  - 從本機 Raycast 匯入時，候選清單不列出內建的。
  - 從 GitHub 安裝時，下載後、建置前就拒絕。
- **R6 部署失敗**：某個 extension 部署失敗時，保留安裝位置原本的內容，其他 extension 照常部署，並以 HUD 列出失敗的名稱。下次啟動或重新開啟功能時再試。
- **R7 不能移除或更新**：內建的 extension 在設定頁標示「內建」，沒有移除與更新按鈕；啟動器的動作選單沒有「移除延伸功能」。設定視窗送來的移除要求也不執行。偏好設定、圖示、別名、快速鍵、隱藏與背景更新照舊。
- **R8 功能關閉**：不部署，也不移除已部署的檔案（原 R2）。
- **R9 加入 repo 的條件**：建置成功、能以既有的安裝流程安裝，而且每個指令的模組都能在 Bellpull 的 JS runtime 載入。載入檢查不執行指令。原因：有些指令一執行就有副作用，例如 Safari 的 Close Other Tabs。指令實際能不能用，由使用者在 `Bellpull Dev` 試用確認。

## 模組與介面變更

### 新模組 `RaycastBundledExtensions`（`Features/RaycastExtensions/Service/`）

擁有「app 內有哪些內建 extension」與「怎麼讓安裝位置和它一致」。呼叫端不需要知道內容版本怎麼算、記在哪裡、什麼時候要取代。

```swift
struct RaycastBundledExtensions: Sendable {
    static let app: Self    // 這個 app 打包的
    static let none: Self   // 測試用
    init(root: URL?)
    func contains(_ name: String) -> Bool
    func deploy(into directory: URL) -> DeployResult
    // deployed：這次換過的名稱；retired：不再存在的指令的項目 ID，以及被移除的 extension 名稱；failed：失敗的標題
}
```

呼叫端用法：

- 主程式開啟功能時：`let result = bundled.deploy(into: locations.extensions)`，在 main actor 以外執行；之後清掉 `result.deployed` 的 Store 版本紀錄、依 `result.retired` 清除快速鍵等（沿用 `onDidUninstall`）、以 HUD 顯示 `result.failed`，再 `refresh()`。
- 使用者安裝：`try RaycastExtensionCatalog.install(from: folder, in: directory, excluding: bundled)`，同名時丟出 `InstallError.builtIn`。
- 設定頁與啟動器：分別以 `library.isBuiltIn(name)` 與 `manager.isBuiltIn(name)` 決定要不要顯示移除、更新與安裝按鈕。

只處理內建目錄下的子資料夾，略過 `.gitattributes` 之類的檔案。名稱的正規化只有一份，和 `RaycastExtensionCatalog.install` 檢查 `nameTaken` 時共用。

內容版本由 app 內檔案（不含 `.DS_Store`）的相對路徑、執行權限與內容計算，和程式一起放進安裝位置中該 extension 的隱藏檔 `.tinycast-bundled`，隨資料夾一次換上。原因：另外記在別的檔案時，舊版 Bellpull 重新安裝 Store 版後，紀錄仍會說已是最新。這個檔案也用來分辨 R4 的「由部署產生」。

### 其他介面

| 介面 | 變更 |
|---|---|
| `RaycastExtensionCatalog.install` | 加上必填的 `excluding:`；`InstallError` 加上 `builtIn` |
| `RaycastExtensionInstaller.init` | 加上必填的 `excluding:`，供安裝與建置前的檢查使用 |
| `RaycastExtensionManager.init` | 加上必填的 `bundled:`，`AppCore` 傳入 `.app`；提供 `isBuiltIn(_:)` 給動作選單 |
| `RaycastExtensionLibrary` | 提供 `isBuiltIn(_:)`；匯入候選清單的篩選抽成接受候選與 `bundled` 的純函式 |
| `RaycastExtensionStorePanel` 的安裝狀態 | 抽成純函式並加上「內建」，才能測試 |
| `Scripts/raycast-extension.js` | 新增，見下節 |

### 腳本 `Scripts/raycast-extension.js`

```text
node Scripts/raycast-extension.js add <GitHub 網址> [--replace]
node Scripts/raycast-extension.js build <name>
```

- `add`：接受 `https://github.com/<owner>/<repo>` 與 `…/tree/<ref>/<path>`。把 `<ref>` 換成完整 commit SHA，只下載該資料夾與授權檔，建置後寫入兩個目錄。
  - 授權取來源 repo 根目錄的檔案；根目錄沒有時，才用該 extension 資料夾中的。原因：extension 資料夾中的授權檔可能只涵蓋附帶的圖示。
  - 已存在同名的內建 extension 時停止；加上 `--replace` 才取代，而且這兩個資料夾有未 commit 的修改時仍然停止。
  - 以下情況以錯誤結束：不是 Raycast extension、不支援 macOS、`package.json` 沒有授權或來源沒有授權檔、沒有 `package-lock.json`、`<ref>` 含有 `/` 而無法判斷、正規化後和其他內建的同名、缺少任何一個指令的 `.js`、有檔案會被這個 repo 的 `.gitignore` 忽略。
- `build`：從 repo 內的原始碼重新建置，只更新建置結果。修改原始碼後使用。
- 兩個指令都會產生 `THIRD-PARTY-LICENSES.txt`：從 source map 找出實際打包的 npm 套件，收錄套件中的授權檔與 `NOTICE`。套件沒有附授權檔時，寫出它的 `package.json` 宣告的授權。少了 source map、找不到套件，或無法判斷來源屬於哪個套件時以錯誤結束；為此建置前先移除套件自帶、來源不在該套件資料夾內的 source map。
  - 限制：只檢查套件中名為 `*.js.map`（含 `.cjs.map`、`.mjs.map`）的檔案。套件把來源錯誤的 source map 內嵌在 JS、用其他檔名，或只列出它內嵌的別的套件時，可能漏列而不報錯。目前的 4 個 extension 沒有這種情況；加入新的 extension 後，對照 `package.json` 的 `dependencies` 看一次清單。
  - 套件發布時已內嵌的其他套件，列出的是 npm 安裝的版本。
- 原始碼取自剛下載、還沒建置的內容，因為 `ray` 會在原始碼中產生檔案。被 extension 自己的 `.gitignore` 忽略的檔案不放進來，例如 `raycast-env.d.ts`，`ray` 建置時會重新產生。
- 先篩選出要存進 repo 的原始碼，再以同一份內容做上述檢查與建置。原因：這樣才能保證之後 `build` 用得了；例如 `package-lock.json` 被 extension 自己的 `.gitignore` 忽略時，`add` 會以缺少該檔的錯誤結束。
- 忽略規則在暫存的 git 目錄中檢查：放入這個 repo 的 `.gitignore`，檔案放在最後的相對路徑。原因：巢狀的 `.gitignore` 只在實際位置才有作用。`third-party/` 不受 `--replace` 影響。
- 都在暫存目錄建置並檢查完，才寫入 repo；包含替換到一半失敗的情況，失敗時 repo 都和執行前相同。npm 以 `--ignore-scripts` 執行，不執行相依套件的安裝腳本。

### 落選的做法

- **直接從 app 內執行**：不必複製，但 `sips` 會刪除自己的檔案，讓 app 簽章失效（探針 P4）。
- **複製到另一個專用資料夾，掃描兩個位置**：不會取代使用者安裝的版本，但清單、設定頁、指令標題與清理都要改成讀兩個位置並決定同名時誰優先。選擇共用原本的位置，接受「使用者安裝的同名版本會被取代」，換取這些流程都不用改。
- **以版本號或 commit 判斷要不要取代**：修改原始碼後重新建置，commit 不變，容易忘記改版本而沒有更新。

### 受影響的消費者

| 消費者 | 影響 | task |
|---|---|---|
| `RaycastExtensionManager` 的 `setEnabled`、四種安裝、`checkForUpdates`、`update`、`uninstall` | 部署、拒絕同名、略過更新、拒絕移除 | T1 |
| `RaycastExtensionInstaller`（Store 與 GitHub） | 拒絕同名 | T1 |
| `RaycastExtensionCoordinator` 的動作選單 | 內建的不顯示移除 | T1 |
| 設定頁的已安裝清單、`RaycastExtensionStorePanel`、匯入候選清單 | 標示與按鈕 | T1 |
| 既有測試中 `RaycastExtensionCatalog.install`、`RaycastExtensionInstaller` 與 `RaycastExtensionManager` 的呼叫 | 補上 `.none` | T1 |
| `Localizable.xcstrings` | 新文字的英文與繁中 | T1 |
| `Bellpull.xcodeproj` 的 `explicitFolders`、`Package.swift` 的 `resources` | 加入 `Resources/RaycastExtensions` | T1 |
| `RaycastExtensionCleanup` 的「清理殘留檔案」 | 比對名稱改為不分大小寫 | T1 |
| `raycast-extension-versions.json` | 部署後移除該 extension 的紀錄，格式不變 | T1 |
| 已安裝 Store 版的 Mac（`raycast-extensions/<name>/`） | 第一次部署時取代，資料保留 | T1，T3 實機確認 |
| `.gitignore`、兩個 `.gitattributes` | 見「檔案位置」 | T1；`RaycastExtensions/` 的由 T2 |
| `AGENTS.md` 的「不可違反的設計約束」與 Repository 結構 | 上游檔案的接線；新的頂層目錄 | T1；T2 |
| 原設計的 R5、R8 與「落選」以外的描述 | 加上連到本文件的說明：內建的不能移除、不能安裝同名版本 | T1 |

查過不受影響：

- 項目 ID `raycast-extension:<name>/<command>` 不變，所以快速鍵、別名、最愛與排名仍然有效。
- 資料、偏好設定與 `supportPath` 以名稱為 key，不在安裝資料夾內。
- 備份、`settings.json` 與資料夾同步都不含已安裝的 extension。
- 快速切換開關時不會同時部署兩次：`RaycastExtensionCoordinator.applyEnabled` 會等前一次切換完成。

## 驗收範例

沒有特別說明時，功能已開啟，內建的是 `hello`。

| 編號 | 情境 | 預期 | 規則 |
|---|---|---|---|
| E1 | 安裝位置是空的，開啟功能 | `hello` 出現在安裝位置與啟動器，指令能執行 | R1、R2 |
| E2 | 已從 Store 安裝另一個版本的 `hello`，有偏好設定，兩個指令 `greet`、`old` 各有快速鍵與別名；內建版只有 `greet`，開啟功能 | 程式換成內建版；偏好設定與 `greet` 的快速鍵、別名不變，`old` 的清除；不再檢查它的更新 | R2、R3 |
| E3 | 內容相同，重新啟動 | 安裝位置沒有寫入 | R2 |
| E4 | 部署後，extension 刪掉自己的一個 asset，再重新啟動 | 不重新部署；改成刪掉一個指令的 `.js` 時會重新部署 | R2 |
| E5 | 新版 app 的 `hello` 改了一個檔案，或只替一個檔案加上執行權限 | 重新部署，內容與權限和 app 內相同 | R2 |
| E6 | 新版 app 不再包含 `hello` | 安裝位置的 `hello` 移除，它的快速鍵與別名清除，偏好設定檔還在；使用者安裝的 `other` 與它的快速鍵不變 | R4 |
| E7 | app 內沒有內建目錄 | 安裝位置沒有任何變化 | R4 |
| E23 | 使用者已安裝 `@hello`，新版 app 內建 `hello` | 只剩內建的 `hello`，沿用原本的偏好設定；`@hello` 的快速鍵清除 | R2 |
| E8 | 從資料夾安裝名為 `hello` 或 `@Hello` 的 extension | 顯示它是內建的而拒絕，內建版不變 | R5 |
| E9 | 從 GitHub 安裝名為 `hello` 的 extension | 下載後就拒絕，沒有執行套件管理工具 | R5 |
| E10 | 從 Store 安裝或從本機 Raycast 匯入 `hello` | 拒絕；同一批匯入的 `other` 成功 | R5 |
| E11 | 安裝名為 `other` 的 extension | 和以前一樣安裝成功 | R5 |
| E12 | 在 Store 搜尋到 `hello` | 標示「內建」，沒有安裝按鈕；匯入清單沒有 `hello` | R5 |
| E13 | 兩個內建 extension，其中一個複製失敗，安裝位置有它的舊版 | 舊版還在且可以執行，另一個部署成功，HUD 列出失敗的名稱 | R6 |
| E14 | 設定頁展開 `hello`，並在啟動器對它的指令按 ⌘K | 沒有移除與更新，其他設定可以使用；`other` 仍有移除 | R7 |
| E15 | 設定視窗要求移除 `hello` | 檔案與資料都還在 | R7 |
| E16 | 功能關閉時啟動 app | 不部署，安裝位置沒有寫入 | R8 |
| E17 | 對 app 實際打包的每個 extension 執行檢查 | 至少有一個 extension；manifest 的每個指令都有 `.js`，都能安裝與載入，而且沒有執行指令 | R9 |
| E18 | 對一個 `require` 不存在模組的 extension 執行同樣的檢查 | 檢查失敗，指出是哪個指令 | R9 |
| E19 | `add` 一個 GitHub 網址 | 兩個目錄出現內容，`source.json` 記錄完整 commit SHA，`git status --ignored` 在兩個目錄都沒有列出被忽略的檔案。來源含有被自己的 `.gitignore` 忽略的 `raycast-env.d.ts` 時也一樣 | 腳本 |
| E20 | `add` 已存在的 extension；`add` 一個不是 extension 的資料夾；建置失敗；有檔案會被這個 repo 忽略；`package-lock.json` 被 extension 自己的 `.gitignore` 忽略；`--replace` 寫入到一半失敗 | 都以錯誤結束，repo 沒有變化 | 腳本 |
| E21 | 修改 repo 內的原始碼後執行 `build` | 只有建置結果改變 | 腳本 |
| E22 | Release 建置 | 不需要網路與 npm；`codesign --verify --deep --strict` 通過，app 內的檔案與執行權限和 repo 相同 | R1 |

## 探針結果與待驗證

腳本與輸出在 `/tmp/tc-probe.BhcY`（2026-12-27，M5、macOS 27.3、Node 24），規劃結束後不保留。

| 編號 | 問題 | 結果 |
|---|---|---|
| P1 | 4 個 extension 能不能從安裝時的 commit 建置 | 能。`npm ci --ignore-scripts` 加 `ray build -e dist` 都成功；UUID 5 秒、Speedtest 6 秒、`sips` 13 秒、Safari 193 秒（含編譯 Swift）。本機建置的 Safari 與 `sips` 把相依套件包進 JS，Store 版則放在 `node_modules/`，所以檔案內容和大小差很多。去掉 `metadata/`、`media/` 的原始碼也能建置，4 個都已確認 |
| P2 | Xcode 能不能只靠資料夾打包 | 能。`explicitFolders` 加一行後，Release 建置的內容和 repo 完全相同，7 個執行檔保留權限，簽章驗證通過（以 ad hoc 簽章測試） |
| P3 | 指令能不能在 Bellpull 的 JS runtime 載入 | 4 個 extension 共 40 個指令都能載入。檢查時要帶入 manifest 的偏好設定預設值，否則 Safari 有 5 個指令會失敗 |
| P4 | 能不能直接從 app 內執行 | 不能。刪除 app 內 `sips` 會刪的一個檔案後，`codesign` 回報 `a sealed resource is missing or invalid` |
| P5 | 每次啟動計算內容版本的成本 | 用 `shasum` 計算全部 19 MB 約 0.07 秒（沒有保留輸出）。Swift 的實作在 4 個 extension 都沒有變更時，Debug 建置 5 次的中位數是 0.027 秒；第一次部署 0.06 秒（T3） |
| P6 | 只下載單一 extension 的方法 | sparse checkout 需 2～9 秒。partial clone 中用 `git archive` 會抓整個 repo 的內容，10 分鐘沒有完成（沒有保留輸出），不要使用 |
| P7 | 增量建置能不能反映資料夾的增減 | 能。新增資料夾、新增與移除檔案後，Debug 增量建置（4 秒）的內容和 repo 相同（含 `.gitattributes`），簽章驗證通過 |
| P8 | 只有 `.gitattributes` 的內建目錄能不能打包 | 能。Debug 建置的 app 內有這個目錄與檔案，`swift package describe` 沒有錯誤（T1 確認） |

待驗證：

- 每個指令實際執行的結果。載入檢查不執行指令；T3 試用了每個 extension 的部分指令，其餘的在日常使用中發現問題時，先和 Store 版比較，是原本就有的問題就記錄下來，不擋住交付。

已知問題（Store 版也有）：

- Image Modification 不能把 HEIC 直接轉成 WebP，會顯示 `Cannot read input picture file`。原因：它把 HEIC 原檔交給 `cwebp`，而附帶的 `cwebp` 不支援這個格式。先轉成 JPEG 或 PNG 再轉即可。

其他：

- HUD 的顯示（R6）沒有自動測試；單元測試只驗證部署結果列出失敗的名稱。
