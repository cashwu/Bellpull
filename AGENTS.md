# AGENTS.md

本文件提供 AI coding agent 在 Bellpull（喚鈴）repository 工作時共用的背景與規則。

Bellpull 修改自 [abue-ammar/tinycast](https://github.com/abue-ammar/tinycast)（以下稱「上游」），現在獨立開發：只加使用者自己要的功能，不合併上游的更新，也不送 PR 回上游。使用者日常使用的就是這個 repo 建置的版本。改名還沒完成，app、程式碼與 bundle ID 仍使用 Tinycast 的名稱，文件提到程式碼時照目前的名稱寫。

文件：

- [docs/tdd.md](docs/tdd.md)：TDD 循環、測試隔離規則、驗證指令、完成條件與安裝方式。
- `docs/superpowers/specs/`：各功能的設計，包含不做清單、行為規則、介面變更與驗收範例；其中 `glossary.md` 是術語與對應的程式碼名稱，命名衝突時以它為準。規劃第一個功能時建立。
- [docs/task.md](docs/task.md)：還沒開始的 task，以及 task 的編號（`<功能前綴>-T<n>`）與必填欄位規則；新增 task 前先讀。
- `docs/superpowers/plans/`：開發中功能的 task，包含範圍、依賴、驗收條件與完成狀態。已完成的在其中的 `archive/`，只在追溯決定時查閱。
- 參考文件：[architecture.md](docs/architecture.md)（分層、程序與目錄）、[ui.md](docs/ui.md)（設計系統）、[standards.md](docs/standards.md)（Swift 寫法）、[docs/README.md](docs/README.md#features)（各功能的規則）。改到相關部分時才讀對應的段落。

參考文件是從上游接手的英文文件，還沒全部更新。內容衝突時，依序以本文件和 tdd.md、`docs/superpowers/specs/` 的設計文件、參考文件為準。`CONTRIBUTING.md`、發版、簽章與 PR 流程的文件不適用。

## 專案概觀

Bellpull 是原生 macOS 選單列啟動器（SwiftUI + AppKit，Swift 6，最低支援 macOS 26），沒有 Dock 圖示，也沒有第三方依賴。用 `Tinycast.xcodeproj` 建置 app；`Package.swift` 定義 `Sources/` 的共用 module，也供編輯器索引與測試使用。

設計文件描述的是目標，不是現況；進度以 task 文件的勾選狀態為準。不要假設還沒實作的元件已經存在，也不要在沒被要求時做超出目前 task 範圍的功能。

## Repository 結構

```text
tinycast/
├── Tinycast/              # app 本體
│   ├── App/               # 啟動流程與 AppCore（組裝共用服務）
│   ├── Features/<功能>/   # 各功能的 model、service、設定與畫面
│   ├── Palette/           # 啟動器面板
│   ├── DesignSystem/      # Theme 與共用元件
│   ├── Platform/          # 跨功能的系統整合
│   ├── Windows/           # 其他視窗
│   └── Resources/         # 翻譯與資料檔
├── Sources/               # app 與 helper 共用的 module
├── Packages/              # 計算機與語法上色，各自有測試
├── Helpers/               # OCR、聽寫與檔案索引的獨立程序
├── RaycastExtensions/     # 內建 Raycast 延伸功能的原始碼、來源與授權；建置結果在 Tinycast/Resources/RaycastExtensions/
├── Tests/                 # TinycastTests（單元）與 TinycastEndToEndTests（操作桌面）
├── Config/                # xcconfig；Local.xcconfig 是本機簽章設定，不進版控
├── Scripts/               # 產生資料、同步翻譯，以及不再使用的發版腳本
├── website/               # 上游的官網，不再使用
└── docs/                  # 參考文件與開發文件
```

## 和上游的關係

- 不合併上游的 commit 或 tag，也不加回 `upstream` remote。上游修正了安全性或遺失資料之類的重大問題時，先向使用者說明，同意後參考它的做法，在這個 repo 自己實作。原因：兩邊的功能、名稱與 bundle ID 會越差越多，合併的成本高於自己修。
- 複製或改寫上游之後的程式碼時，保留它的版權聲明，並確認來源的授權。原因：上游採 AGPL-3.0，其他來源可能不同。
- 保留 repo 中上游的 `v*` tag，自己的版本不用 `v` 開頭的 tag（[tdd.md](docs/tdd.md#7-建置與安裝日常版本)）。原因：每天檢查上游新版本的排程靠它們判斷最後合併的是哪一版。
- `LICENSE`、`NOTICE.md`、關於頁的原作者版權與 AGPL-3.0 字樣不能移除。原因：授權要求保留。

## 停用中的功能

以下功能預定移除，範圍與狀態見 [docs/task.md](docs/task.md)；標示「待釐清」的，先由使用者確認才能動工。移除之前保持停用或隱藏，設定搜尋也不列出；移除某一項時，同時刪掉這裡的對應規則。

- **自動更新**：`AppCore` 建立 `UpdateCheckStore` 時指定 `.development`，介面上的更新入口依 `updatesItself` 隱藏。原因：更新來源是上游的正式版，安裝後會蓋掉 Bellpull；測試在 `Tinycast Dev` 內執行，本來就不會更新，抓不到這項設定被改掉。
- **iCloud 同步**：`CloudSyncCoordinator.start()` 呼叫 `CloudSyncAvailability.keepsSyncOn`，沒有 iCloud 權限時關閉開關；`SettingsSection.tabs` 不列出它的設定頁。原因：本機憑證拿不到 iCloud 權限，而且啟動時的接線沒有測試。
- **Raycast 匯出檔（`.rayconfig`）的匯入**：`BackupSettingsView.offersRaycastImport`、`AppIndex.hiddenCommands` 的初始值、`OnboardingModel.Step.allCases`。指令頁的「Import Raycast Scripts」是另一個功能，不隱藏。
- **備份頁的 Not Included 與 Settings File**：前者（`BackupSettingsView.offersExclusions`）不顯示；後者（`offersSettingsFile`）只在 `settings.json` 鏡像仍開著時顯示，讓使用者能關閉它。原因：偏好設定由資料夾同步（[設計](docs/superpowers/specs/2026-12-26-folder-sync-settings.md)），同一份設定不能有兩套同步。
- **筆記與文字片段選擇資料夾**：`NotesSettingsView.offersFolder`、`SnippetsSettingsView.offersFolderChoice`；`notes.folder` 與 `snippets.folder` 不透過資料夾同步。原因：選了同步資料夾時，兩者固定放在其中（[設計](docs/superpowers/specs/2026-12-26-content-in-sync-folder.md)）。
- **聯絡、支持與更新日誌**：`AboutView.offersLinks`、`SupportCoordinator.isOffered`、`RootPaletteView.offersChangelog`、`AppIndex.hiddenCommands` 的初始值。

## 開發流程

- 每個 task 或修正開始前先執行 `git pull --rebase`，細節見 tdd.md 的[開發循環](docs/tdd.md#2-開發循環)。原因：從舊版本開始會重做已完成的工作，push 前才發現衝突。
- 可以修改、搬移或刪除從上游接手的程式碼與文件，但只做 task 需要的部分。大範圍的搬移、改名或重新排版（例如會改寫整個專案的 `Scripts/format.sh`）獨立成一個 task 或 commit。原因：和行為修改混在一起時，看不出真正改了什麼。
- 依 [tdd.md](docs/tdd.md) 的 Red／Green／Refactor 開發，修 bug 前先寫能重現問題的測試。原因：先看到測試以預期原因失敗，才能確認它真的驗到新行為。
- 會開啟視窗、搶走鍵盤焦點或改動系統狀態的操作（啟動 app、end-to-end 測試、實機驗證、安裝），執行前先說明要跑什麼、大約多久，取得使用者同意才開始。每次執行都要重新問，等使用者回覆後才開始：先前的同意只涵蓋那一次，修正後重做同樣的檢查也要再問，只發通知不算取得同意。原因：執行期間會打斷使用者手上的工作，使用者的點擊或按鍵也可能落到測試視窗上，讓結果作廢。單元測試不顯示視窗，不需要先問。
- 每個 task 完成實作與檢查後，交給 sub-agent review，修正成立的問題。原因：實作的人容易漏看自己的假設。只改動回報指出的句子時不必重審，動到行為或介面時重審。
- 目前 task 範圍內、不需要使用者決定的步驟直接繼續。引入第三方套件、修改「不可違反的設計約束」、commit、push，或需求牴觸該約束時，先問使用者。

## 不可違反的設計約束

- **狀態有唯一的擁有者**：`AppCore` 組裝共用服務，功能的狀態由該功能的 coordinator、store 或 session 持有，操作經由 coordinator。不另建 singleton。
- **程序權限**：只有 Tinycast 自己的程式碼能以 `ProcessRole` 執行，因為它持有隱私授權、鑰匙圈與偏好設定；其他程序只和主程式溝通。
- **設定視窗是另一個程序**：設定視窗在 `UserDefaults` 以外寫入的 store 需要 `SharedDomain`，否則主程式會用舊資料蓋掉新資料（architecture.md 的 Processes）。
- **Model 保持純粹**：`Model/`、`Sources/`、package，以及 `.swiftlint.yml` 的 `model_purity` 列出的檔案不 import AppKit、SwiftUI、Cocoa；時鐘、匯率等環境輸入用注入的，這樣才能獨立測試。
- **嚴格並行檢查**：遵守 Swift 6 strict concurrency，不為了通過編譯關閉檢查。耗時工作離開 main actor；每個 task 要有擁有者並處理取消，`await` 之後重新確認狀態是否還有效。
- **保護使用者資料**：安裝版目前仍和官方版 Tinycast 共用 bundle ID、設定與資料，升級時不能遺失。持久化資料依 `Bundle.main.bundleIdentifier` 分開，讓開發用的 `Tinycast Dev` 碰不到日常資料。需要資料遷移時先說明做法，並把移除條件記在該功能的設計文件。
- **設定項目**：新增偏好設定時，分別決定要不要進備份與 `settings.json`；加入 `settings.json` 的設定也會透過資料夾同步到其他 Mac，各台不同的位置要在 `SettingsFolderSyncSource` 排除。備份與 `settings.json` 都不能用來授予權限，使用者內容和這台電腦專屬的狀態不寫進 `settings.json`。新增的設定頁要列在 `SettingsSection.tabs`，漏列時頁面不會出現，測試也不會失敗（[backup.md](docs/features/backup.md)、[settings-file.md](docs/features/settings-file.md)）。
- **網路**：使用私有的 `.ephemeral` session 並設 `urlCache = nil`，不用 `URLSession.shared`。
- **介面**：設計數值用 `Theme.swift`。詢問用 `DialogController`，回報用 `HUDPresenter`，設定頁用 SwiftUI 的 `confirmationDialog` 或 `alert`；不用 `NSAlert`。不修改 `DesignSystem/Scrolling/` 的 `EdgeDissolve.swift` 與 `ThinScrollbar.swift`。
- **啟動器分類**：區段與顯示分類依 `AppEntry.Kind`，不從 entry ID 推斷。
- **介面文字要有翻譯**：介面只有英文與繁體中文，新增的文字兩種都要有，用詞依[設計](docs/superpowers/specs/2026-12-26-languages.md)。原因：使用者只需要這兩種語言，漏翻會讓繁中介面夾雜英文。
- **兩份建置設定保持同步**：修改 target、resource 或依賴時，`Tinycast.xcodeproj` 與 `Package.swift` 一起改，否則 app 建置或 SwiftPM 測試會壞掉。
- **內建 Raycast 延伸功能的打包設定**（[設計](docs/superpowers/specs/2026-12-27-bundled-raycast-extensions.md)）：`Tinycast.xcodeproj` 的 `explicitFolders` 與 `Package.swift` 的 `resources` 都列出 `Resources/RaycastExtensions`，`.gitignore` 最後保留它的例外，`AppCore` 建立 `RaycastExtensionManager` 時傳入 `.app`。原因：弄錯時內建的 extension 可能不會打包、部署或進版控，而且不一定有編譯錯誤。
- **產生的檔案不手改**：`*.generated.swift` 與 `Resources/EmojiKeywords/` 由 `Scripts/` 的腳本產生（[development.md](docs/development.md#generated-data)）。

需求和上述約束衝突時，先停下來問使用者，不要自行放寬。

## 文件同步

行為變更要在同一次修改中同步文件：

- 規則、介面或驗收範例改變 → 更新該功能的設計文件。
- 改到的行為和參考文件不符 → 更新該參考文件；設計文件若有「和上游文件的差異」表，把對應的列併回參考文件後刪除。設計文件中以合併上游為前提的步驟已不適用，改到該功能時一併刪除，其中描述的行為要求仍有效。原因：同一個行為只留一份現行說明。
- task 範圍、依賴或狀態改變 → 更新該功能的 task 文件。
- 功能的必要 task 都完成 → 在同一次修改中把 task 文件移到 `archive/`，沒做的選做項目移到 `docs/task.md`，並更新相關連結。原因：`plans/` 只留開發中的功能，才看得出還有什麼沒做完。
- 新增、移除或隱藏使用者看得到的功能 → 更新 `README.md` 的功能清單。
- 新增或改名的概念 → 更新 glossary.md。
- 驗證指令、測試規則或安裝方式改變 → 更新 tdd.md。
- 頂層目錄改變 → 更新本文件的「Repository 結構」。
- 給使用者自己執行的指令用 fish 語法。

## 收尾回報

task 收尾依序使用以下標題，沒有內容時寫「無」：

1. **需要你決定**：例如是否 commit、push，並附上建議的 commit message；以及需要使用者配合的實機驗證。
2. **變更**：修改內容與同步的文件。
3. **檢查結果**：sub-agent review，以及 tdd.md 完成條件各項的實際結果。
4. **未執行或未同步**：略過的檢查、沒做的實機驗證與沒同步的文件。

## Commit 慣例

Conventional Commits，描述用繁體中文，不加 AI 署名。scope 用功能名稱，例如 `launcher`、`clipboard`、`notes`；只改文件時用 `docs`，不帶 scope。

```text
feat(clipboard): 剪貼簿歷史加入來源 app 篩選
test(notes): 補齊筆記資料夾遺失時的案例
docs: 建立 tdd.md 與 AGENTS.md
```

- 直接在 `main` 開發，開分支前先問使用者。
- 每次 commit 前都要先取得使用者同意。task 完成後保留修改，附上建議的 commit message 等使用者決定。
- 每個 task 獨立 commit，不混入不屬於該 task 的修改。
- 每次 `git push` 前都要另外取得使用者同意。原因：GitHub 上的這個 repo 是公開的。
- 不改寫已 push 的歷史。原因：其他 Mac 與工作階段會從同一個遠端拉取。
- 每次 push 前先 `git pull --rebase`，再跑完整驗證，通過後才 push，做法見 [tdd.md](docs/tdd.md) 的「push 前的驗證」。原因：遠端常有其他工作階段或另一台 Mac 推上去的 commit，自動合併成功不代表合在一起仍然正確。

## 維護本文件

本文件每個 session 都會完整載入，只放跨 task 穩定、而且無法從程式碼或其他文件直接取得的資訊。規格放設計文件，任務放 task 文件，測試細節放 tdd.md，這裡只用連結指過去。新增規則時附上原因，寫成現行規則，不寫修改歷史、task 編號或驗證證據。

## 語言

文件、commit message 與對使用者的回覆使用繁體中文；從上游接手的英文參考文件修改時沿用英文，不逐份翻譯。程式碼註解使用英文，和既有程式碼一致；註解只說明程式碼無法表達的原因、限制與邊界。程式碼識別字和技術名詞維持英文。
