# 介面語言：設計

狀態：使用者已決定移除其他語系（2026-12-26），已實作。術語見 [glossary.md](glossary.md)。

## 目標

app 的介面只支援英文（`en`）與繁體中文（`zh-Hant`）。繁中譯文採用台灣用語，由上游的簡中譯文對照英文改寫而成。

### 不做

- 其他語系，包含只隱藏而不移除：使用者只需要這兩種。
- 香港用語的版本：香港的系統語言也使用同一份繁中譯文。
- 簡中使用者自動改成繁中，或任何語言設定的遷移：fork 只有使用者自己使用，重新選擇一次即可。
- `website/` 與上游文件的翻譯。

## 和上游文件的差異

上游文件不修改，以下以本文件為準：

| 上游文件 | 上游的描述 | fork |
|---|---|---|
| [standards.md](../../standards.md#localization) | 支援英文與八種翻譯，包含簡中 | 只有英文與繁中 |
| [settings-file.md](../../features/settings-file.md) | `general.language` 有九個值 | 只接受 `"en"` 與 `"zh-Hant"` |
| [emoji.md](../../features/emoji.md) | 表情符號關鍵字有八種語言，`zh-CN` 使用 `zh-Hans` | 只有 `zh-Hant`；其他語言只搜尋英文關鍵字 |

聽寫與快速動作可選的語言是辨識或翻譯的對象，不是介面語言，不受影響。辨識其他 app 在地化名稱的邏輯（[launcher.md](../../features/launcher.md) 的 `SystemLanguages`）也不變，仍會讀取簡中與其他語言的名稱。

## 已知差異

以下文字由上游寫死為英文，不在字串目錄中，選繁中時仍顯示英文。翻譯它們需要修改上游的程式碼，這次不改：

- 計算機答案下方的單位名稱，例如 Kilometers、Celsius（`CalcUnitCatalog.swift`）。
- 設定的延伸功能頁的 Developer Mode 區段（`ExtensionsSettingsView.swift`）。

## 行為規則

- **第一次啟動**：依系統的第一個偏好語言決定。繁中（`zh-Hant`、`zh-TW`、`zh-HK`，不分地區）使用繁中，其他語言一律使用英文，不看第二個以後的偏好語言。
- **已儲存的語言被移除**：以英文啟動，啟動時把儲存的值改寫為 `en`。已儲存 `zh-Hans` 也是如此，即使系統語言是繁中；要用繁中時在設定的「一般」頁選擇「繁體中文」，重新啟動後生效。原因：系統的語言比對不會用繁中代替簡中，而已儲存的選擇優先於系統語言。
- **`settings.json` 的 `general.language`**：已移除的語言和其他無效值的處理相同，會提示這個設定的值無法使用，並保留這台 Mac 目前的語言；檔案中的其他設定照常套用。地區寫法（例如 `zh-TW`）也不接受。
- **備份檔**：其中的語言已移除時略過這一項，保留目前的語言，其他設定照常還原。
- **表情符號搜尋**：繁中關鍵字由 `Scripts/gen-emoji.js` 從 CLDR 的 `zh-Hant` 資料產生，不手改。

## 用英文搜尋介面文字

狀態：已實作，實機驗證通過（2026-12-27）。介面是繁中時，搜尋介面文字同時比對畫面顯示的文字與它的英文原文。task 見 [2026-12-26-english-search.md](../plans/archive/2026-12-26-english-search.md)。

問題：使用者的介面是繁中，但輸入英文比較快。在動作選單輸入 `edi` 找不到「編輯快速連結」，顯示「無結果」。成功條件：在下表「要改」的搜尋中，輸入英文或繁中都找得到同一個項目，「已知限制」列出的除外。

### 修改前

| 搜尋 | 修改前 | 這次 |
|---|---|---|
| 啟動器主搜尋：內建指令、系統動作、視窗指令、分類名稱 | 已經同時比對英文（`englishName`、`englishCategoryNames`） | 不改 |
| 表情符號 | 已經同時比對英文（E7） | 不改 |
| 動作選單、左下角的 app 選單，以及面板上有搜尋欄的篩選與選項選單 | 只比對顯示的文字。全部經過 `ActionMenuSearchQuery.score` | 要改 |
| 設定搜尋的設定列 | 英文是關鍵字，找得到，但排序低於名稱符合的結果 | 要改 |
| 設定搜尋的設定頁 | 顯示的 25 頁中有 22 頁用英文名稱找不到那一頁，例如 `notes` 找不到「筆記」頁 | 要改 |

### 不做

- 使用者自己的內容（快速連結名稱、筆記、剪貼簿、行程）的搜尋：內容不是介面文字。沒有標題的筆記顯示為「未命名」，用 `untitled` 仍找不到。
- 其他 app、extension 提供的文字（視窗標題、選單搜尋、extension 的清單與動作）：文字由對方提供，不在 Tinycast 的字串目錄中。
- 關閉這個行為的設定：除了「已知限制」列出的極短查詢，多比對英文不會讓原本找得到的項目消失，不需要選擇。
- 介面是英文時比對繁中：使用者沒有這個需求。
- 拼音或注音搜尋選單：和這次的問題無關。
- Raycast 延伸功能日期欄位的建議：`today`、`tomorrow`、`yesterday` 本來就能解析；「沒有日期」與星期的名稱仍只比對顯示的文字。
- 在結果旁顯示英文原文：顯示方式不變。

### 規則

- 畫面仍只顯示繁中。
- 每個項目取「顯示的文字」與所有「英文原文」中最高的分數，沿用原本的計分方式。預先選取的仍是分數最高的項目。
- 英文原文由 app 內的繁中翻譯表反查，不在各選單另外標註。
- 同一個譯文對應多個英文（例如「關閉」是 Close、Off、Turn Off、Dismiss），每一個都能找到它。
- 先找完全相同的譯文，找到就不再比對帶參數的翻譯。
- 帶參數的翻譯只反查「只有一個參數，而且是 `%@`，固定的部分至少有兩個文字（字母或漢字）」的，現有選單帶參數的翻譯都符合。原因：其他翻譯（例如「%@／%@」「%@後」）太容易對應到不相關的標題。
- 參數本身是完全相同的譯文時也換成英文，否則原樣代入：「釘選 表情符號」是 `Pin Emoji`，「貼到 Finder」是 `Paste to Finder`。
- 設定搜尋的設定頁、設定列名稱與路徑（頁 › 區段）都同時比對英文，名稱符合英文和符合繁中的排序相同。路徑的頁與區段分開反查。
- 設定搜尋輸入多個字詞時，每個字詞各自取顯示文字與英文原文中較好的一個，所以可以中英混用。
- 「在精簡模式顯示小工具」沒有自己的搜尋結果，只是小工具頁的關鍵字，所以它的英文原文直接列為關鍵字，不經過反查。
- 介面是英文時，行為和現在完全相同。

### 已知限制

- 小工具的「拷貝時間 · 城市」由程式把翻譯和城市接起來，反查不到，用 `copy` 找不到。
- 行程編輯器的開始時間與長度選單，除了「現在」以外都是系統產生的時間文字，不在翻譯表中，用 `min`、`hour` 找不到。
- 使用者或 extension 提供的標題剛好和某個譯文相同，或符合某個帶參數的翻譯時（例如「編輯 工作」符合「編輯 %@」），也能用那個英文找到。只會多出結果，不會讓項目消失。
- 設定搜尋最多列 50 筆，英文介面也是如此。三個字母以內的英文查詢（例如 `ac`、`per`）符合的項目可能超過 50 筆，部分原本列出的項目會被擠出清單，包括名稱符合的項目；多輸入一兩個字母就找得到。

### 介面

新增 `EnglishInterfaceText`（`Tinycast/Platform/Localization/`），藏住翻譯表的讀取、反查與參數代入：

```swift
struct EnglishInterfaceText: Sendable {
    /// Built once from the interface language's own table; empty when that is English.
    static let current: EnglishInterfaceText
    /// `localized` and `english` are the compiled tables, key to text.
    init(localized: [String: String], english: [String: String])
    /// Every English original other than the text itself; empty when there is none.
    func titles(for shown: String) -> [String]
}
```

呼叫端：

```swift
ActionMenuSearchQuery("edi").score("編輯快速連結")  // app 內，使用 .current
ActionMenuSearchQuery("edi", english: table).score("編輯快速連結")  // 測試注入
SettingsSearchCatalog.results(for: "notes", english: table)
```

- `ActionMenuSearchQuery.init` 與 `SettingsSearchCatalog.results` 各加一個 `english: @autoclosure () -> EnglishInterfaceText = .current` 參數，查詢不是空的時候才取值；`score` 的簽章不變，既有呼叫端不用改。
- 落選方案：在 `PopoverMenuItem` 加英文標題，由每個選單自己填。要改約 30 個上游檔案，每次合併都會衝突，上游新增的動作也會漏掉。
- 設定列已把英文 key 當成關鍵字，但頁與區段的標題只有翻譯後的字串，所以名稱與路徑一律用反查，不分兩種做法。
- 取捨：接受「使用者內容碰巧相同時多出結果」，換取只改兩個上游檔案，且上游新增的選單只要標題是單一的翻譯字串就自動支援。
- `current` 是不可變的翻譯資料，不是功能狀態，沒有違反「狀態有唯一的擁有者」。語言在重新啟動後才生效，不需要更新。

受影響的消費者：

- `RootPaletteView` 的 5 個 `ActionMenuSearchQuery` 呼叫點、`PopoverMenuContent.matching`、`RaycastExtensionCommandScreen` 的動作與篩選選單：經由 `score` 自動套用，程式碼不改。
- `SettingsSidebarView`：設定搜尋唯一的產品呼叫端，不改。設定視窗是另一個程序，會各自建立一份 `current`。
- 持久化資料、設定、備份、資料夾同步：不受影響，沒有新增設定或寫入資料。
- 字串目錄：沒有新增介面文字。

### 探針結果

2026-12-26，以 Debug 建置的 `Tinycast Dev.app` 內的翻譯表執行，沒有啟動 app：

- 掃描含有 `PopoverMenuItem` 或 `menuTitle` 的檔案：272 處非空的固定字串都在編譯後的繁中表中。定義在其他檔案的篩選與動作名稱沒有掃描，由 T1 的測試檢查。沒有缺少英文值的符號式 key（例如 `ai-web-search-off`）。
- 「貼到 Finder」「釘選 表情符號」都只反查到正確的英文；`maps`、「下班後」沒有結果。
- 沒有限制參數數量時，`maps` 會誤中 9 個翻譯，所以訂出上面的參數規則。
- 建立反查表約 20 ms（`swiftc -O`），每個程序只在第一次輸入搜尋文字時做一次，接受它在 main actor 執行：只有一次，約一到兩個畫面更新的時間。
- 查 300 個查不到的標題（150 個 SF Symbol 名稱、150 個中文名稱）：逐一比對 305 個帶參數的翻譯要約 61 ms，依固定部分的第一個或最後一個字分組後約 0.08 ms，結果相同。每次按鍵會比對兩次以上，所以不能逐一比對。
- 設定搜尋實作後，以 `swiftc -O` 編譯，搜尋一次 191 個項目的時間：繁中約 1.8 ms 變成 2.9 ms，英文約 1.6 ms 變成 2.0 ms。接受它：每次按鍵搜尋兩次以上，繁中約多 2 ms，低於一次畫面更新；快取路徑的英文只能再省約 0.1–0.2 ms，不值得增加程式碼。

## 移除語系後的建置

Xcode 與 SwiftPM 的增量建置不會刪除舊的 `.lproj` 與表情符號關鍵字，產物會殘留已移除的語系，E8 的測試也會因此失敗。移除語系後（包含合併上游之後），先對測試用的建置目錄執行一次 clean，再測試：

```fish
xcodebuild clean -project Tinycast.xcodeproj -scheme Tinycast -destination "platform=macOS,arch=arm64" -derivedDataPath build/DerivedData -quiet
```

安裝用的版本不必另外處理，[tdd.md §7](../../tdd.md#7-建置與安裝日常版本) 的建置指令每次都會先 clean。

## 翻譯規則

- 對照英文原文翻譯，不直接做簡繁字元轉換。
- macOS 有固定譯名的功能沿用 macOS 繁中版的用詞，讓說明和「系統設定」中看到的文字一致。
- 引號用「」，內層用『』。中文與英文、數字之間空一格。稱呼用「你」。
- 格式符號的種類、數量與順序要和英文相容，由 `Scripts/check-localizations.js` 檢查。

術語對照，同一概念在整個 app 使用相同譯法：

| 英文 | 繁中 | 說明 |
|---|---|---|
| file／folder／document | 檔案／資料夾／文件 | macOS 權限名稱「檔案和檔案夾」除外 |
| Copy／Duplicate／a copy | 拷貝／複製／副本 | 和 macOS 相同，用來區分兩種動作 |
| Add／New／Create | 新增 | 使用者新增一個項目時都用同一個詞；放進既有清單時譯為加入，例如加入喜好項目。例外：New Chat 譯為新聊天，因為它也是聊天的預設標題。索引、備份與「建立時間」仍用建立 |
| Undo／Restore／Reset | 還原／回復／重設 | |
| open／turn on／enable | 打開／開啟／啟用 | |
| shortcut、hotkey | 快速鍵 | |
| Apple Shortcuts | 捷徑 | Apple 的 app |
| Compact Shortcuts | 精簡模式快捷項目 | 精簡模式下的按鈕，不是鍵盤快速鍵 |
| quicklink／snippet／note | 快速連結／文字片段／筆記 | |
| action／quick action／system action | 動作／快速動作／系統動作 | |
| command／instructions | 指令／指示 | 指示是給 AI 模型的文字 |
| script／extension | 腳本／延伸功能 | |
| launcher／root search／fallbacks | 啟動器／主搜尋／備用動作 | |
| window／display／screen | 視窗／顯示器／螢幕 | |
| layout／room／space | 佈局／房間／空間 | |
| menu bar／sidebar／widget | 選單列／側邊欄／小工具 | |
| default／preset | 預設／預設組合 | |
| favorites／pinned | 喜好項目／已釘選 | |
| clipboard／Clipboard History | 剪貼簿／剪貼簿歷史記錄 | |
| import／export／backup | 匯入／匯出／備份 | |
| sign in／account | 登入／帳號 | |
| provider／server／connection | 供應商／伺服器／連線 | |
| chat／conversation／message／prompt | 聊天／對話／訊息／提示詞 | 刪除所有聊天的確認內文譯為聊天，和標題一致 |
| usage／limit／token | 用量／額度／token | 登入憑證的 token 譯為權杖 |
| calendar event／meeting | 行程／會議 | |
| access／permission | 取用、取用權限／權限 | access 當動詞時譯為取用，當名詞時譯為取用權限 |
| library | 文字片段庫，或依語意改寫 | 只有文字片段的畫面標題譯為文字片段庫，其他句子不譯出 library（例如「已存在」） |
| database | 資料庫 | 只用於真正的 database，不用來譯 library |
| Restart | 重新啟動 | macOS 用詞的例外：macOS 重新啟動電腦時稱為「重新開機」，但系統動作和延伸功能的程序重啟共用同一個 key，只能有一種譯法 |
| Activate（選單項目） | 執行 | |
| X of Y（進度、用量） | X／Y | |
| argument／variable／placeholder | 參數／變數／預留位置 | |
| support | 支援；贊助 Tinycast 時為支持 | |

系統名稱：輔助使用（Accessibility）、完全取用磁碟（Full Disk Access）、隱私權與安全性、輸入監控、裝置控制和資料取用、鑰匙圈、幕前調度（Stage Manager）、垃圾桶、快速查看（Quick Look）、大寫鎖定（Caps Lock）、變更鍵（Modifier Keys）。

## 驗收範例

| 編號 | 情境 | 預期結果 |
|---|---|---|
| E1 | 打開語言選單 | 只有「English」與「繁體中文」 |
| E2 | 第一次啟動，系統語言是 `zh-Hant-TW`、`zh-Hant-HK` 或 `zh-TW` | 使用繁中 |
| E3 | 第一次啟動，系統語言依序是 `it-IT`、`zh-Hant-TW` | 使用英文 |
| E4 | 已儲存 `de`，系統語言是繁中 | 以英文啟動，不當機，之後可以改選繁中 |
| E5 | 已儲存 `zh-Hans`，系統語言是繁中 | 同 E4 |
| E6 | `settings.json` 的 `general.language` 是 `"de"` 或 `"zh-Hans"` | 值被拒絕，保留目前的語言 |
| E7 | 系統語言是繁中，在表情符號搜尋輸入「貓」或 `cat` | 都找得到 🐱 |
| E8 | 檢查建置出的 app 與計算機的 bundle | 只有英文與繁中的資源 |
| E9 | 介面是繁中（E10–E18、E20–E23 相同），在啟動器選取快速連結 maps，打開動作選單，輸入 `edi` | 出現「編輯快速連結」，並預先選取它 |
| E10 | 同一選單輸入「編輯」 | 出現「編輯快速連結」，和修改前相同 |
| E11 | 同一選單輸入 `copy` | 出現「拷貝連結」「拷貝深層連結」，沒有「編輯快速連結」 |
| E12 | 剪貼簿的動作選單有「貼到 Finder」，輸入 `paste` 或 `finder` | 都找得到 |
| E13 | 選單有「關閉」，輸入 `off` 或 `close` | 都找得到 |
| E14 | 選單有使用者命名的 `maps` 與「我的工作」，輸入 `edit` | 兩者都不出現 |
| E15 | 選單輸入 `zzz` | 顯示「無結果」 |
| E16 | 設定搜尋輸入 `notes` | 第一個結果是「筆記」頁 |
| E17 | 設定搜尋輸入 `general language` | 找得到「語言」 |
| E18 | 設定搜尋輸入 `notes` | 「啟用筆記」排在只有關鍵字符合的「精簡模式快捷項目」之前 |
| E19 | 介面是英文，選單與設定搜尋輸入任何文字 | 結果與排序和修改前相同 |
| E20 | 表情符號的動作選單有「釘選 表情符號」，輸入 `pin emoji` | 找得到 |
| E21 | 設定搜尋輸入 `登入 launch` | 找得到「登入時打開」 |
| E22 | 設定搜尋輸入 `zzzz` | 沒有結果 |
| E23 | 設定搜尋輸入 `show widgets` | 找得到「小工具」頁 |

## 實機驗證結果

2026-12-26，M2，macOS 27.3.1，系統語言 `zh-Hant-TW`，Debug 建置的 `Tinycast Dev`，由 Claude 操作：

| 項目 | 結果 |
|---|---|
| 語言選單（E1） | 通過：只有「English」與「繁體中文」；選繁中並重新啟動後，介面變成繁中 |
| 已儲存 `zh-Hans` 時啟動（E5） | 通過：以英文啟動，儲存的值改寫為 `en`，沒有當機 |
| 表情符號搜尋（E7） | 通過：在繁中介面輸入「貓」與 `cat` 都找得到 🐱 |
| 啟動器、動作選單、選單列選單 | 通過：文字都是繁中 |
| 所有設定頁 | 沒有截字、重疊、殘留簡體或未代入的格式符號。有 4 處譯文不合語境（`Required`、`Joining`、`Fourths`、`Off also skips Tinycast's own prompt.`），已修正，修正後沒有重做實機驗證 |
| 計算機單位換算 | 數值與版面正常；單位名稱是英文，見「已知差異」 |

未檢查：

- 預設關閉的功能（例如 AI 與行事曆）啟用後的畫面，以及停用時打不開的選項選單。
- 歡迎導覽、設定頁的次層畫面與編輯視窗。
- 設定視窗在預設高度下的版面；驗證時把視窗加高，寬度不變。
- E2、E3、E4 與 E6 沒有實機操作，由單元測試驗證。
