# Bellpull：TDD 與驗證

> 測試的寫法與隔離工具見 [testing.md](testing.md)，這裡寫開發要求和常用指令；兩者衝突時以本文件為準。

## 1. 適用範圍

- 決定行為的程式碼依本文件的 TDD 循環開發：`Model/`、store、coordinator、session，以及 `Packages/` 與 `Sources/` 的邏輯。
- 純視覺排版不強制 TDD，改以實機檢查，並遵守 [ui.md](ui.md)。
- 系統權限、全域快捷鍵、真實的視窗操作等自動測試到不了的行為，以 §5 的實機驗證為準。
- 問題只能在實機重現時，先記下重現步驟，修完照同樣步驟確認。

## 2. 開發循環

每個 task 或修正開始前（讀規格與寫測試之前），先執行 `git pull --rebase`，並看一下拉下來的 commit 有沒有改到這次的範圍。原因：這個 repo 會在多台 Mac 或多個 session 開發，從舊版本開始會重做已完成的工作，push 前才發現衝突。

- 工作樹有未 commit 的修改時不能 rebase。先確認是誰的修改，由使用者決定怎麼處理，不自行 stash 或還原。
- 拉取失敗或有衝突時先回報，不從舊版本開始。
- push 前還要再做一次，見 [push 前的驗證](#push-前的驗證)。

接著依序進行：

1. **Red**：先寫描述預期行為的測試，實際執行並確認它因為還沒實作而失敗。型別還沒定義、無法編譯時，先補最小的空殼，讓測試能編譯但斷言失敗。
2. **Green**：只寫足以通過測試的最小實作。
3. **Refactor**：測試保持通過，只整理這次新增或修改的程式碼。

每個循環只處理一個小而明確的行為。測試名稱要寫出情境和預期結果。

## 3. 測試規則

- 用 Swift Testing，寫法見 testing.md 的 [Writing a suite](testing.md#writing-a-suite)。
- 設定、檔案、剪貼簿與 Keychain 一律隔離，做法見 [Isolation](testing.md#isolation)。原因：測試由 `Bellpull Dev.app` 執行，沒有隔離時會碰到它的真實資料。
- 單元測試的偏好設定一律用 `ScratchDefaults`，不直接建立 `UserDefaults(suiteName:)`。`ScratchDefaults` 只把值放在記憶體，不產生設定檔。原因：寫入真的設定會讓 `cfprefsd` 為每個 domain 多開一個目錄約 10 秒，大量測試會超過它的上限，使所有 app 都無法儲存設定。
- 時鐘、網路回應和系統操作用注入的方式替換，不依賴外部網路或測試順序。
- 非同步與檔案流程要涵蓋成功、失敗，以及進行中被取消的情況。
- 設計文件的驗收範例要有對應測試，測試名稱或註解標出編號，例如 `E2`。
- 不能用刪除、略過或放寬有效斷言的方式讓實作通過。

## 4. 驗證指令

在專案根目錄執行（fish 也能直接用）。

### 簽章設定

使用本機的 Apple Development 憑證。`Config/Local.xcconfig` 不進版控，Debug 建置會自動讀取；換電腦時重新建立，內容如下，`DEVELOPMENT_TEAM` 填憑證所屬的 Team ID：

```text
CODE_SIGN_IDENTITY = Apple Development
DEVELOPMENT_TEAM = <Team ID>
```

專案檔中的 `Bellpull Self-Signed` 只是沒有 `Local.xcconfig` 時的預設值，不建立這個憑證。也不需要 SwiftLint。

### 測試

開發中只跑相關的測試，把 `PaletteSuite` 換成對應名稱：

```sh
xcodebuild test -project Bellpull.xcodeproj -scheme Bellpull -destination "platform=macOS,arch=arm64" -derivedDataPath build/DerivedData -parallel-testing-enabled NO -quiet -only-testing:BellpullTests/PaletteSuite
```

修改告一段落後跑完整驗證，約 7 分鐘。測試同時會建置 Debug app：

```sh
xcodebuild test -project Bellpull.xcodeproj -scheme Bellpull -destination "platform=macOS,arch=arm64" -derivedDataPath build/DerivedData -parallel-testing-enabled NO -quiet
python3 Scripts/check-uuid-generator.py "build/DerivedData/Build/Products/Debug/Bellpull Dev.app/Contents/Helpers/UUIDGenerator"
node Scripts/check-settings-search.js
node Scripts/check-localizations.js
git grep -nE 'import (AppKit|SwiftUI|Cocoa)$' -- 'Bellpull/**/Model/**' 'Packages/*/Sources/**' 'Sources/**'
git diff --check
```

- `git grep` 應該沒有輸出；有輸出表示 model 引入了介面 framework。

- 兩個 Node 腳本檢查設定搜尋的索引與缺少的翻譯。原因：這兩種遺漏都能通過編譯，執行時才會出現。
- `git diff --check` 不檢查未追蹤的檔案，有新檔案時先執行 `git add -N <檔案>`。
- 介面文字有變動時，先執行一次 `./Scripts/sync-strings.sh` 並補齊翻譯，再跑完整驗證。
- 加入或修改內建 Raycast 延伸功能後，先執行下方「內建 Raycast 延伸功能」的檢查。
- end-to-end 測試（`BellpullEndToEnd` scheme）會操作桌面並搶走焦點，不屬於平常的完整驗證。改到它涵蓋的流程時才跑，執行前先取得使用者同意，做法見 [End-to-end UI tests](testing.md#end-to-end-ui-tests)。
- end-to-end 的 `ChatSafariPageTests` 有三個測試會啟動或檢查 Safari，只在設定 `TEST_RUNNER_BELLPULL_TEST_SAFARI=1` 時執行。執行前先關閉 Safari，否則這三個會失敗；也先關閉系統設定，它開著時曾在測試輸入文字時跳到最前面，使測試失敗；測試開啟的 Safari 在結束後關閉。Safari 裡需要的分頁先存起來，因為之後「重新打開上次工作階段的所有視窗」可能只找得到測試開的那一次。第一次執行時由使用者允許 `Bellpull Dev E2E` 控制 Safari；允許過就不會再問，要再驗證詢問時先執行 `tccutil reset AppleEvents com.cash.bellpull.dev.e2e`。
- 針對螢幕截圖詢問 AI 的框選沒有 end-to-end 測試，改到時由使用者用 `Bellpull Dev` 實機驗證[設計](superpowers/specs/2027-01-01-chat-screenshot.md#驗收範例)的 E1 與 E3。原因：XCUITest 的滑鼠與鍵盤事件傳不進 macOS 的框選畫面，框選畫面會留著並攔住之後的輸入。
- 沒有執行測試的 CI，完整驗證都在本機跑。
- 完整測試出現失敗時，先在沒有修改的版本重跑同一組，分清是原本就有的失敗還是這次造成的，並在回報中列出。

### 原生延伸功能範例

執行包含 Hello World 的桌面測試前，先在同一份原始碼建置範例。先建置簽章的 Bellpull Dev，供打包腳本取得簽章身分。以下最後一個指令會操作桌面，依 §5 取得同意後再執行。

```fish
swift build --product BellpullHello
Scripts/package-native-extension.sh BellpullHello demo
Scripts/check-native-signature.sh
xcodebuild test -project Bellpull.xcodeproj -scheme BellpullEndToEnd -destination "platform=macOS,arch=arm64" -derivedDataPath build/DerivedData -parallel-testing-enabled NO -quiet -only-testing:BellpullEndToEndTests/DesktopTests/HelloWorldTests -only-testing:BellpullEndToEndTests/DesktopTests/NativePackageTests
```

### 內建圖片處理

`ImageModificationTests` 使用合成圖與隔離目錄，不讀寫日常剪貼簿。實際 Finder 選取、拷貝及預覽程式由使用者確認。下列測試會操作桌面，只驗證核准、尺寸選擇及撤銷，依 §5 逐次取得同意。

```fish
xcodebuild test -project Bellpull.xcodeproj -scheme BellpullEndToEnd -destination "platform=macOS,arch=arm64" -derivedDataPath build/DerivedData -parallel-testing-enabled NO -quiet -only-testing:BellpullEndToEndTests/DesktopTests/ImageModificationDesktopTests
```

### 內建 Safari

`SafariCommandTests` 使用暫存書籤、SQLite、假分頁、假剪貼簿與假 AI。只編譯 Safari 腳本，不執行。下列測試在隔離的 Library 建立書籤，會操作桌面，依 §5 逐次取得同意。日常 Safari 的自動化、私密視窗、回復上次視窗和系統權限由使用者實機確認。

```fish
xcodebuild test -project Bellpull.xcodeproj -scheme BellpullEndToEnd -destination "platform=macOS,arch=arm64" -derivedDataPath build/DerivedData -parallel-testing-enabled NO -quiet -only-testing:BellpullEndToEndTests/DesktopTests/SafariDesktopTests
```

### 內建 Speedtest

完整單元測試的 `SpeedtestTests` 用暫存假 CLI，不接受真實條款、不測速。下列指令會操作桌面，依 §5 逐次取得同意。

```fish
xcodebuild test -project Bellpull.xcodeproj -scheme BellpullEndToEnd -destination "platform=macOS,arch=arm64" -derivedDataPath build/DerivedData -parallel-testing-enabled NO -quiet -only-testing:BellpullEndToEndTests/DesktopTests/SpeedtestDesktopTests
```

### 內建 UUID 產生器

建置 Debug app 後，從專案根目錄檢查實際打包的執行檔。第二個指令會操作隔離桌面，依 §5 逐次取得同意。

```fish
python3 Scripts/check-uuid-generator.py "build/DerivedData/Build/Products/Debug/Bellpull Dev.app/Contents/Helpers/UUIDGenerator"
xcodebuild test -project Bellpull.xcodeproj -scheme BellpullEndToEnd -destination "platform=macOS,arch=arm64" -derivedDataPath build/DerivedData -parallel-testing-enabled NO -quiet -only-testing:BellpullEndToEndTests/DesktopTests/UUIDGeneratorDesktopTests
```

### push 前的驗證

每次 push 前依序執行，rebase 之前的測試結果不算數：

1. 工作樹沒有未 commit 的修改後，執行 `git pull --rebase`。
2. 有衝突時，兩邊的修改都要保留；牽涉行為取捨時由使用者決定。
3. 看一下拉下來的 commit 有沒有影響這次的修改，例如統一過的翻譯用詞或同一個畫面的新行為。
4. 跑上面的完整驗證。失敗時先修正，不 push。
5. 再執行一次 `git fetch`。遠端又有新的 commit 時，從步驟 1 重來。
6. 取得使用者同意後 push。

### 內建 Raycast 延伸功能

以下建置指令僅適用於新增的 JS 延伸功能。UUID Generator、Speedtest、Safari 和 Image Modification 已由 BellpullKit 執行，腳本會拒絕對這四個項目執行 `build` 或 `add --replace`。

規則見[設計](superpowers/specs/2026-12-27-bundled-raycast-extensions.md)。兩個指令都需要 git、npm 與網路，成功才寫入 repo，失敗時 repo 不變：

```sh
node Scripts/raycast-extension.js add https://github.com/<owner>/<repo>/tree/<ref>/<path>
node Scripts/raycast-extension.js build <name>
```

- `add` 加入新的 extension。更新既有的時加上 `--replace`，它的兩個資料夾要先沒有未 commit 的修改。`<ref>` 含有 `/` 時改用完整的 commit SHA。
- 來源不是 `raycast/extensions` 時，看一下 `RaycastExtensions/<name>/LICENSE` 的內容是不是授權全文。原因：`add` 以檔名找授權檔，`license-check.sh` 這類檔名也會被當成授權檔。
- `build` 用在修改 `RaycastExtensions/<name>/source/` 之後，只更新建置結果。建置結果不手改，下次建置會蓋掉。
- 兩者之後都要跑 `BellpullTests/RaycastBundledExtensionTests`，它安裝 app 內的每個 JS extension 並載入所有指令，但不執行指令。指令缺少 `.js` 或無法載入時，訊息會指出是哪個指令；無法載入的 extension 不 commit。UUID Generator、Speedtest、Safari 和 Image Modification 保留 manifest 和資產，測試確認沒有 JS，並確認 UUID 原生執行檔存在。
- 執行 `git status --ignored -- RaycastExtensions Bellpull/Resources/RaycastExtensions`，不應列出被忽略的檔案。
- 指令實際能不能用，依 §5 在 `Bellpull Dev` 試用。

## 5. 需要使用者配合的驗證

步驟、執行的人與結果（日期、環境、觀察到的現象）記在該功能的 task 文件。需要檢查的項目可參考 testing.md 的 [Manual regression sweep](testing.md#manual-regression-sweep)。

- 每次執行前都先說明範圍、大約多久和需要使用者做的事，等使用者同意後才開始；重做同樣的檢查也要再問一次，不沿用先前的同意。
- 開發中用 Debug 建置的 `Bellpull Dev.app` 驗證。它的設定和資料與日常版本分開，但共用鍵盤：不要在兩邊設定同一個快捷鍵，Hyper Key 也只在其中一邊開啟。
- 沒有執行的項目在收尾時列在「未執行或未同步」，不能寫成通過。

## 6. 完成條件

一項修改至少符合以下條件才算完成：

- §1 適用 TDD 的行為有測試，而且這些測試先以預期原因失敗過；其他行為依 §5 驗證。
- §4 的完整驗證通過，沒有新增編譯警告或新的測試失敗。只改文件時，只檢查連結、文件中的指令與 `git diff --check`。
- 對應的驗收範例已有測試或實機驗證結果；還沒驗證的項目明確列出。
- 新增或修改的測試沒有讀寫使用者的設定、資料或剪貼簿。
- sub-agent review 成立的問題都已修正。
- 設計、task 與術語文件已同步。

## 7. 建置與安裝日常版本

日常版本是 Release 建置的 `Bellpull.app`，bundle ID 是 `com.cash.bellpull`。

| 項目 | 格式 | 範例 |
|---|---|---|
| 版本號 | `<主>.<次>.<修訂>`，從 `1.0.0` 起，由使用者決定何時增加 | `1.0.0` |
| build 號 | `<建置日期>` | `20270115` |
| git tag | `bellpull-<版本號>-<建置日期>` | `bellpull-1.0.0-20270115` |

同一天的第二版起，build 號與 tag 都在最後加上 `.2`、`.3`，例如 `20270115.2`。設定的「關於」頁會顯示 `Version 1.0.0 (20270115)`。`cash-` 開頭的是獨立開發之前的 tag，保留不刪。

用 `git tag -l 'bellpull-*' --sort=-creatordate` 查上一版的版本號。建置（fish）：`app_version` 填這次的版本號；同一天的第二版起，把 `suffix` 改成 `.2`、`.3`。

```fish
set app_version 1.0.0
set suffix ''
xcodebuild clean -project Bellpull.xcodeproj -scheme Bellpull -configuration Release -destination "platform=macOS,arch=arm64" -derivedDataPath build/Release -quiet
and xcodebuild build -project Bellpull.xcodeproj -scheme Bellpull -configuration Release -destination "platform=macOS,arch=arm64" -derivedDataPath build/Release -xcconfig Config/Local.xcconfig MARKETING_VERSION=$app_version CURRENT_PROJECT_VERSION=(date +%Y%m%d)$suffix -quiet
and codesign --verify --deep --strict build/Release/Build/Products/Release/Bellpull.app
```

- 建置前先 clean，它只刪除 `build/Release` 中的建置產物，不影響其他檔案。原因：增量建置不會刪除已移除語系的 `.lproj` 與表情符號關鍵字，它們會跟著裝進日常版本。
- 版本號以參數傳入，不寫進專案檔。原因：build 號每次建置都不同，寫進專案檔就要多一個 commit；專案檔的版本固定是 `0.1.0`。
- 從已 commit、沒有未提交修改的狀態建置，安裝後在該 commit 打附註 tag（`git tag -a`）。原因：tag 要能對應到實際安裝的程式碼。
- tag 不用 `v` 開頭。原因：`vX.Y.Z` 是上游的 tag，每天檢查上游新版本的排程靠它判斷最後合併的版本。push tag 和 `git push` 一樣，要先取得使用者同意。
- 安裝前取得使用者同意，由使用者結束目前安裝的版本。把該版本的 app、`~/Library/Application Support/com.cash.bellpull` 與 `~/Library/Preferences/com.cash.bellpull.plist` 備份到 `~/bellpull-backup-<日期>`。
- 備份還要包含設定中自訂的筆記與 snippets 資料夾（`defaults read com.cash.bellpull` 的 `notesFolder`、`snippetsFolder`）。
- 鑰匙圈中的 API key 不在備份內，讀不到時要重新輸入。

### 從 Tinycast 換過來

每台 Mac 第一次安裝 `com.cash.bellpull` 的版本時做一次，規則見[設計](superpowers/specs/2027-01-01-bundle-id.md)。上面的備份改成備份舊的內容：`/Applications/Tinycast.app`、`~/Library/Application Support/com.abueammar.tinycast`、`~/Library/Preferences/com.abueammar.tinycast.plist`，以及 `defaults read com.abueammar.tinycast` 中的筆記與 snippets 資料夾。

1. 在 Tinycast 的設定關閉「登入時打開」。原因：兩個 app 都在登入時啟動會搶用快速鍵。
2. 安裝並打開 `Bellpull.app`。Tinycast 還在執行時會先詢問是否結束它。
3. 在設定重新輸入 API key、自訂標頭與 MCP 密鑰，開啟「登入時打開」，並授予輔助使用等隱私權限。
4. 確認剪貼簿的圖片、AI 聊天、快速連結與延伸功能都在，再移除 `Tinycast.app`。用 Homebrew 安裝的由使用者決定何時移除，不加 `--zap`，原因：它會刪除舊資料。
5. 舊的資料夾、偏好設定與鑰匙圈項目不會自動刪除，確認一段時間後由使用者決定。同步資料夾中的 `com.abueammar.tinycast/` 等所有 Mac 都換完才刪。
