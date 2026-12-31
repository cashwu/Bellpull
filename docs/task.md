# 待辦任務

這裡只列還沒開始的 task，例如選做或待釐清的。開發中的功能見 [plans/](superpowers/plans/)，已完成的見 [plans/archive/](superpowers/plans/archive/)。

## 規則

- **編號**：`<功能前綴>-T<n>`，例如 `SS-T5`。前綴是 2～4 個大寫字母，第一次使用時登記在下表；同一個前綴的編號接續往下編，移動文件時不改，用過的不重複使用。原因：每個功能都從 T1 編起，沒有前綴會分不出是哪一個。
- **適用範圍**：這份文件與新的 `plans/` 文件都用這種編號。已封存的文件保留原本的 `T<n>`，需要引用時加上前綴，例如截圖的 T5 就是 `SS-T5`。
- **必填欄位**：
  - 狀態：`待釐清`（還有問題要使用者決定）或 `可開工`（範圍已確認），並註明必要或選做
  - 來源：誰在什麼時候、因為什麼提出，並附上相關文件的連結
  - 目的：完成後使用者會看到什麼改變
  - 範圍：要做的事；待釐清時改列「開工前要確認」的問題
  - 依賴：要先完成的 task 編號，沒有就寫「無」
  - 驗收：怎樣算完成；待釐清時可以先不寫
- **開工**：先更新設計文件，再把 task 移到 `plans/` 的 task 文件，保留編號。
- **決定不做**：從這裡移除，並把編號與原因寫進設計文件的「不做」。

| 前綴 | 功能 | 設計文件 | 已用到 |
|---|---|---|---|
| `SS` | 搜尋截圖 | [2026-12-27-screenshots.md](superpowers/specs/2026-12-27-screenshots.md) | T7 |
| `AI` | AI 功能 | [2026-12-28-chat-preset-launcher.md](superpowers/specs/2026-12-28-chat-preset-launcher.md)（T1～T4、T9）、[2026-12-29-edit-sent-message.md](superpowers/specs/2026-12-29-edit-sent-message.md)（T10）、[2026-12-29-chat-content-search.md](superpowers/specs/2026-12-29-chat-content-search.md)（T11）、[2026-12-29-paste-last-response.md](superpowers/specs/2026-12-29-paste-last-response.md)（T12）、[2026-12-30-claude-web-search.md](superpowers/specs/2026-12-30-claude-web-search.md)（T13）、[2026-12-30-chat-date.md](superpowers/specs/2026-12-30-chat-date.md)（T14）、[2026-12-30-quick-action-follow-up.md](superpowers/specs/2026-12-30-quick-action-follow-up.md)（T15）、[2026-12-30-chat-preset-hotkey.md](superpowers/specs/2026-12-30-chat-preset-hotkey.md)（T5）、[2026-12-30-chat-subtitles.md](superpowers/specs/2026-12-30-chat-subtitles.md)（T7）、[2026-12-30-chat-safari-page.md](superpowers/specs/2026-12-30-chat-safari-page.md)（T37）、[2026-12-30-chat-earlier-attachments.md](superpowers/specs/2026-12-30-chat-earlier-attachments.md)（T35）、[2026-12-31-chat-selected-text.md](superpowers/specs/2026-12-31-chat-selected-text.md)（T26） | T38 |
| `FS` | 資料夾同步 | [2026-12-24-folder-sync.md](superpowers/specs/2026-12-24-folder-sync.md)、[2026-12-26-folder-sync-settings.md](superpowers/specs/2026-12-26-folder-sync-settings.md) | T9 |
| `LN` | 啟動器 | [2026-12-29-hotkey-action.md](superpowers/specs/2026-12-29-hotkey-action.md)（T1） | T8 |
| `CB` | 剪貼簿 | [2026-12-29-clipboard-delete-recent.md](superpowers/specs/2026-12-29-clipboard-delete-recent.md)（T1）、[2026-12-29-clipboard-rename.md](superpowers/specs/2026-12-29-clipboard-rename.md)（T2）、[2026-12-30-clipboard-qr-code.md](superpowers/specs/2026-12-30-clipboard-qr-code.md)（T3） | T6 |
| `FL` | 檔案搜尋 | [2026-12-29-file-open-with.md](superpowers/specs/2026-12-29-file-open-with.md) | T6 |
| `NT` | 筆記 | [2026-12-30-daily-note.md](superpowers/specs/2026-12-30-daily-note.md)（T1） | T8 |
| `SN` | 文字片段 | [2026-12-29-text-replacement-import.md](superpowers/specs/2026-12-29-text-replacement-import.md)（T1） | T5 |
| `QL` | 快速連結 | 尚無 | T2 |
| `EM` | 表情符號 | 尚無 | T1 |
| `WM` | 視窗管理與切換視窗 | [2026-12-29-window-switch-close.md](superpowers/specs/2026-12-29-window-switch-close.md)（T1）、[2026-12-31-window-switch-windowless.md](superpowers/specs/2026-12-31-window-switch-windowless.md)（T6） | T6 |
| `MB` | 搜尋選單列項目 | [2026-12-29-menu-item-ranking.md](superpowers/specs/2026-12-29-menu-item-ranking.md)（T1） | T1 |
| `SY` | 系統動作 | 尚無 | T6 |
| `CA` | 行事曆 | [2026-12-29-event-editor-fields.md](superpowers/specs/2026-12-29-event-editor-fields.md)（T1） | T2 |
| `CC` | 計算機 | [2026-12-29-calculator-dates.md](superpowers/specs/2026-12-29-calculator-dates.md)（T1、T4）、[2026-12-30-calculator-unix-dbm.md](superpowers/specs/2026-12-30-calculator-unix-dbm.md)（T3） | T4 |
| `WG` | 小工具 | 尚無 | T1 |
| `BP` | 改名為 Bellpull | 尚無 | T13 |

## 待辦

### 從 Sift 移入的 AI 功能

以下都來自使用者要把 Sift 的主要功能逐步移入 Tinycast（2026-12-28），使用者決定先討論再做。AI-T1～T4 與 AI-T9 見[從啟動器呼叫聊天預設組合](superpowers/plans/archive/2026-12-28-chat-preset-launcher.md)，AI-T7 見[在對話附加字幕檔](superpowers/plans/archive/2026-12-30-chat-subtitles.md)。

- [ ] **AI-T6** 貼上網址，摘要網頁內容
  - 狀態：待釐清；選做
  - 來源：使用者在 Sift 的主要用途之一；大多數網頁是透過 Firecrawl 取得
  - 目的：在套用 preset 的對話貼上網址，就能摘要該頁的正文
  - 開工前要確認：
    - 取得網頁的方式：直接下載、本機的 `firecrawl-local`、Firecrawl 雲端（要 API key 與費用），或用現有的 MCP 伺服器，不寫新的擷取功能
    - 何時擷取：訊息只有一個網址時自動擷取，或由 preset 決定
    - 失敗時的行為；Sift 的規則是不依網址猜內容
    - 是否需要 Safari 的分享選單與背景摘要
  - 依賴：AI-T1
- [ ] **AI-T8** preset 的 prompt 讀取 skill 資料夾
  - 狀態：待釐清；選做
  - 來源：使用者在 Sift 唯一的自訂指令就是讀取含 `SKILL.md` 的資料夾
  - 目的：prompt 只維護一份，修改 `SKILL.md` 後不用重新貼到 preset
  - 開工前要確認：各台 Mac 的資料夾位置不同時如何同步；是否也需要 Sift 在送出前後執行本機指令的功能
  - 依賴：無

### AI 功能（和 Raycast 比較）

以下來自使用者要求比較 Raycast 的 AI 功能，找出 Tinycast 可以調整或新增的地方，並全部列為 task（2026-12-28）。比較對象是當天的 Raycast 官方手冊與 v2.13～v2.18 更新日誌；「現況」來自閱讀 `b14007af` 的文件與程式碼，沒有實機操作。全部是選做，開工前先由使用者選定並確認問題。

#### 小調整

- [ ] **AI-T16** 用其他模型重新產生
  - 狀態：待釐清；選做
  - 來源：和 Raycast 比較（2026-12-28）；Raycast 的[說明](https://manual.raycast.com/ai/quick-ai)
  - 目的：一個動作就能比較另一個模型的回答
  - 現況：要先切換模型，再按 ⌘R
  - 開工前要確認：
    - 選過的模型是否成為這個對話之後的模型，以及新的預設模型
    - 兩個回答都保留，或取代原本的
    - 快速 AI 與視窗是否都要
  - 依賴：無
- [ ] **AI-T17** 背景回答完成的提示
  - 狀態：待釐清；選做
  - 來源：和 Raycast 比較（2026-12-28）；Raycast 的[說明](https://manual.raycast.com/ai/chat)
  - 目的：離開對話或關閉視窗後，知道回答已完成或失敗
  - 現況：只有側邊欄的轉圈；完成後消失，沒有其他提示
  - 開工前要確認：
    - 使用系統通知、`HUDPresenter` 或側邊欄的未讀標記
    - 什麼情況才提示；預設是否開啟
    - 需要使用者允許工具執行時是否也提示
  - 依賴：無
- [ ] **AI-T18** AI 聊天視窗保持在最上層
  - 狀態：待釐清；選做
  - 來源：和 Raycast 比較（2026-12-28）；Raycast 的[說明](https://manual.raycast.com/ai/chat)
  - 目的：一邊看其他 app 一邊對話
  - 現況：沒有這個選項；筆記視窗已使用 `.floating`
  - 開工前要確認：
    - 放在動作選單、設定，或兩者都有
    - 是否記住狀態；是否透過資料夾同步
  - 依賴：無
- [ ] **AI-T19** 收合過長的提問
  - 狀態：待釐清；選做
  - 來源：和 Raycast 比較（2026-12-28）；Raycast 的[說明](https://manual.raycast.com/ai/chat)
  - 目的：貼上長文後，捲動對話時容易找到回答
  - 現況：提問一律完整顯示
  - 開工前要確認：
    - 超過多少行才收合；Raycast 是 10 行
    - 在對話中尋找時，收合的內容有符合處要自動展開
    - 快速 AI 是否也收合
  - 依賴：無
- [ ] **AI-T20** 調整聊天文字大小
  - 狀態：待釐清；選做
  - 來源：和 Raycast 比較（2026-12-28）；Raycast 的[說明](https://manual.raycast.com/ai/chat)
  - 目的：用 ⌘+、⌘-、⌘0 放大或縮小聊天內容
  - 現況：沒有獨立的縮放
  - 開工前要確認：
    - 只影響視窗，或包含快速 AI
    - 只縮放文字，或包含輸入區與側邊欄
    - 和現有介面大小設定的關係；是否同步
  - 依賴：無
- [ ] **AI-T21** 附件支援更多文字檔
  - 狀態：待釐清；選做
  - 來源：和 Raycast 比較（2026-12-28）；核對 Tinycast 程式碼時發現，不是來自 Raycast 的功能
  - 目的：常用的文字檔可以直接拖進對話
  - 現況：`AIAttachmentPolicy` 不接受 `.fish`、`.vue`、`.tex`、`.rst` 等副檔名
  - 開工前要確認：
    - 要加入哪些副檔名；沒有副檔名的檔案（例如 `Dockerfile`）是否支援
  - 依賴：無
- [ ] **AI-T22** 刪除對話後可以復原
  - 狀態：待釐清；選做
  - 來源：和 Raycast 比較（2026-12-28）；Raycast 的[說明](https://manual.raycast.com/ai/chat)
  - 目的：誤刪對話時救得回來
  - 現況：`ChatHistoryStore.remove` 直接從資料庫刪除
  - 開工前要確認：
    - 提供「最近刪除」清單，或只有刪除後短時間內可以復原
    - 保留多久；Raycast 是 60 天
    - 「刪除所有對話」與依保留期限清除時是否也適用
  - 依賴：無
- [ ] **AI-T23** 用 ⌘1～⌘9 切換對話
  - 狀態：待釐清；選做
  - 來源：和 Raycast 比較（2026-12-28）；Raycast 的[說明](https://manual.raycast.com/ai/chat)
  - 目的：直接跳到側邊欄前九個對話
  - 現況：只有 ⌃⇥ 與 ⌃⇧⇥ 依序切換
  - 開工前要確認：
    - 編號依目前顯示的清單，或固定依全部對話
    - 按住 ⌘ 時是否顯示編號
  - 依賴：無
- [ ] **AI-T24** 在快速 AI 切換最近的對話
  - 狀態：待釐清；選做
  - 來源：和 Raycast 比較（2026-12-28）；Raycast 的[說明](https://manual.raycast.com/ai/quick-ai)
  - 目的：不用打開對話歷史就能回到上一個對話
  - 現況：要先按 ⌘Y 打開歷史再選擇
  - 開工前要確認：
    - 快捷鍵；Raycast 用 ⌘[ 與 ⌘]
    - 視窗正在使用的對話要略過，或打開視窗
    - 回答到一半時切換，是否在背景繼續
  - 依賴：無
- [ ] **AI-T25** 複製預設組合
  - 狀態：待釐清；選做
  - 來源：和 Raycast 比較（2026-12-28）；Raycast 的[說明](https://manual.raycast.com/ai/presets)
  - 目的：以現有的 prompt 為基礎，改出另一個版本
  - 現況：只能新增空白的預設組合，再自行貼上內容
  - 開工前要確認：
    - 入口放在設定頁的清單或編輯畫面
    - 名稱的預設寫法；別名不複製
  - 依賴：無

#### 較大的功能

- [ ] **AI-T27** 把螢幕截圖送到 AI
  - 狀態：待釐清；選做
  - 來源：和 Raycast 比較（2026-12-28）；Raycast 的[說明](https://manual.raycast.com/ai/screen-awareness)
  - 目的：框選畫面或選擇視窗後直接提問，不用先截圖再貼上
  - 現況：只能貼上或拖入已有的圖片
  - 開工前要確認：
    - 範圍：框選區域、單一視窗、整個螢幕
    - 需要螢幕錄製權限；何時要求、拒絕時怎麼處理
    - 模型不支援圖片時怎麼處理
    - 只傳圖片，不讀取視窗的文字內容，是否足夠
  - 依賴：無；開啟位置可參考 [AI-T26](superpowers/specs/2026-12-31-chat-selected-text.md) 的決定：快速 AI 的新對話
- [ ] **AI-T28** 從剪貼簿、筆記與截圖搜尋詢問 AI
  - 狀態：待釐清；選做
  - 來源：和 Raycast 比較（2026-12-28）；Raycast 的[說明](https://manual.raycast.com/ai/chat)
  - 目的：找到內容後，直接在動作選單把它帶進對話
  - 現況：這三個功能的程式碼都沒有 AI 入口；要自行拷貝或拖入
  - 開工前要確認：
    - 先做哪一個來源
    - 也要不要在輸入區的「+」選單加入，像 Raycast 一樣
    - 圖片與過長文字的處理
    - 敏感的剪貼簿項目是否排除
  - 依賴：無；開啟位置可參考 [AI-T26](superpowers/specs/2026-12-31-chat-selected-text.md) 的決定：快速 AI 的新對話
- [ ] **AI-T29** 快速動作支援變數
  - 狀態：待釐清；選做
  - 來源：和 Raycast 比較（2026-12-28）；Raycast 的[說明](https://manual.raycast.com/ai/ai-commands)
  - 目的：同一個快速動作可以在執行時填入語言、語氣，或帶入剪貼簿
  - 現況：自訂快速動作只有固定的指示；文字片段與快速連結已有 `SnippetTemplateEngine`
  - 開工前要確認：
    - 支援哪些變數，例如 `{argument}`、`{clipboard}`、`{date}`
    - 從快捷鍵執行時，在哪裡填寫 `{argument}`
    - 既有指示中剛好有大括號時不能改變意思
    - 沒有選取文字時能否只靠變數執行
  - 依賴：無
- [ ] **AI-T30** 從某則訊息分出新對話
  - 狀態：待釐清；選做
  - 來源：和 Raycast 比較（2026-12-28）；Raycast 的[說明](https://manual.raycast.com/ai/chat)
  - 目的：換個方向繼續問，同時保留原本的對話
  - 現況：沒有這個功能
  - 開工前要確認：
    - 從任一則訊息，或只從目前的結尾分出
    - 模型、預設組合與附件是否一起帶過去
    - 新對話的標題
  - 依賴：無。[AI-T10](superpowers/specs/2026-12-29-edit-sent-message.md) 編輯提問時直接取代後續訊息，要保留原本的對話由這個 task 處理
- [ ] **AI-T31** 長對話自動摘要
  - 狀態：待釐清；選做
  - 來源：和 Raycast 比較（2026-12-28）；Raycast 的[說明](https://manual.raycast.com/ai/chat)
  - 目的：對話很長時，模型仍記得前面的重點
  - 現況：超過歷史上限（雲端路線約 100 KB）時，`ChatSession.boundedContext` 直接略過較舊的訊息
  - 開工前要確認：
    - 先確認使用者的對話是否真的會超過上限；很少發生就不做
    - 由哪個模型摘要，以及額外的用量
    - 摘要是否顯示在對話中，能否查看或重做
    - 失敗時退回目前的做法
  - 依賴：無
- [ ] **AI-T32** 用語音直接問 AI
  - 狀態：待釐清；選做
  - 來源：和 Raycast 比較（2026-12-28）；Raycast 的[說明](https://manual.raycast.com/ai/dictation)
  - 目的：按快捷鍵說話，就能提問，不用先打開輸入區
  - 現況：AI 聊天輸入區有麥克風，但沒有從任何 app 直接提問的入口
  - 開工前要確認：
    - 轉成文字後直接送出，或先讓使用者確認
    - 開在快速 AI 或視窗；是否每次都開新對話
    - 聽寫功能關閉或沒有模型時怎麼處理
  - 依賴：無
- [ ] **AI-T33** 聽寫後用 AI 整理
  - 狀態：待釐清；選做
  - 來源：和 Raycast 比較（2026-12-28）；Raycast 的[說明](https://manual.raycast.com/ai/dictation)
  - 目的：去除贅字、修正標點與文法，再貼到 app
  - 現況：聽寫只依前後文調整空格與大小寫（`DictationTextFormatter`），不改寫內容
  - 開工前要確認：
    - 整理程度；Raycast 有不改、輕微、大幅三級
    - 使用的模型；預設應避免每次聽寫都使用付費服務
    - 增加的等待時間是否可以接受
    - 聽寫會分段貼上，整理是等全部說完或逐段進行；失敗時貼上原文
  - 依賴：無
- [ ] **AI-T34** 翻譯畫面
  - 狀態：待釐清；選做
  - 來源：和 Raycast 比較（2026-12-28）；Raycast 的[說明](https://manual.raycast.com/translate)
  - 目的：在啟動器輸入或貼上文字就能翻譯，不用先在其他 app 選取
  - 現況：快速動作的「翻譯」只處理選取的文字；上游[不做](not-planned.md)自動判斷方向的輸入式翻譯
  - 開工前要確認：
    - 使用 Apple 翻譯或 AI 模型
    - 是否自動判斷方向，例如中文翻成英文、其他語言翻成中文
    - 動作：拷貝、貼上、交換語言、接到 AI 聊天
    - 是否已有預設組合或其他工具能滿足需求
  - 依賴：無
- [ ] **AI-T36** 讓 Claude 與 Codex 透過本機 MCP 使用 Tinycast
  - 狀態：待釐清；選做
  - 來源：和 Raycast 比較（2026-12-28）；Raycast 的[更新日誌](https://www.raycast.com/changelog/macos)
  - 目的：在 Claude Code 或 Codex 裡使用 Tinycast 的資料與動作
  - 現況：Tinycast 可以連到其他 MCP 伺服器，沒有把自己提供成伺服器
  - 開工前要確認：
    - 要開放哪些資料與操作，例如筆記、文字片段、剪貼簿或執行指令
    - 剪貼簿等私人內容會送到模型，預設開放到什麼程度；是否逐項詢問
    - 只允許本機連線，以及怎麼驗證連線的程式
  - 依賴：無
- [ ] **AI-T38** 用 Safari 擴充功能取得網頁正文
  - 狀態：待釐清；選做
  - 來源：使用者詢問能否像 Raycast 一樣寫 Safari 擴充功能（2026-12-31）；Raycast Companion 的[說明](https://manual.raycast.com/browser-extension)
  - 目的：⌘⇧A 附加的網頁只有正文，並保留標題、連結與表格，不夾雜選單與頁尾
  - 現況：[AI-T37](superpowers/specs/2026-12-30-chat-safari-page.md) 用 AppleScript 讀取整頁的純文字。Raycast Companion 在網頁內執行 JavaScript，用 Defuddle 取正文並轉成 Markdown，透過本機 WebSocket 傳給主程式（看 Chrome 版 2.0.3 的程式碼，沒有拆開 Safari 版）
  - 開工前要確認：
    - 先用不併入 Tinycast 的小測試確認以下兩項，任一項不通過就重新討論：
      - 以 Apple Development 憑證簽章、不開啟「允許未簽章的擴充功能」時，Safari 能否載入，重開 Safari 後是否仍啟用。社群的說法互相矛盾，Apple 的文件沒有寫明
      - 主程式能否隨時取得目前分頁的內容，包含擴充功能的背景程式休眠時。先試 Apple 的 [native messaging](https://developer.apple.com/documentation/safariservices/messaging-between-the-app-and-javascript-in-a-safari-web-extension)，不行再考慮本機 WebSocket
    - 是否同意引入 Defuddle（第三方套件），或用其他方式取正文
    - 擴充功能沒有啟用或沒有網站權限時，是否退回 AppleScript
    - 第一版是否只做目前分頁；選擇其他分頁、YouTube 字幕與讓 AI 操作網頁另開 task
  - 依賴：無；以 AI-T37 的附加流程為基礎

### 其他功能（和 Raycast 比較）

以下來自使用者要求比較 Raycast 的非 AI 功能，並全部列為 task（2026-12-28）。比較對象是當天的 Raycast 官方手冊與 v2.9～v2.18 更新日誌；「現況」來自閱讀 `b14007af` 的文件與程式碼，沒有實機操作，只有計算機以引擎的複本實際試算。全部是選做，開工前先由使用者選定並確認問題。編號不連續的部分已移到 `plans/`。

#### 啟動器

- [ ] **LN-T2** 更多 app 動作
  - 狀態：待釐清；選做
  - 來源：和 Raycast 比較（2026-12-28）；Raycast 的[說明](https://manual.raycast.com/applications)
  - 目的：不用離開啟動器就能取得 app 的資訊
  - 現況：有打開、重新啟動、結束、強制結束、解除安裝與在 Finder 顯示；沒有拷貝路徑、名稱、Bundle ID，也沒有顯示簡介、顯示套件內容與隱藏
  - 開工前要確認：
    - 要加入哪幾項；選單太長時怎麼分組
    - 顯示簡介需要控制 Finder 的權限，是否接受
  - 依賴：無
- [ ] **LN-T3** 在動作選單管理備用動作
  - 狀態：待釐清；選做
  - 來源：和 Raycast 比較（2026-12-28）；Raycast 的[說明](https://manual.raycast.com/search-bar)
  - 目的：直接在啟動器加入、移除或排序備用動作
  - 現況：只有「設定備用動作…」，會打開設定頁（`FallbackActionsMenu`）
  - 開工前要確認：
    - 哪些項目可以加入
    - 排序用選單或快捷鍵
  - 依賴：無
- [ ] **LN-T4** 集中檢視所有快捷鍵與別名
  - 狀態：待釐清；選做
  - 來源：和 Raycast 比較（2026-12-28）；Raycast 的[說明](https://manual.raycast.com/command-aliases-and-hotkeys)
  - 目的：在一頁看到全部設定，找出衝突或已經忘記的快捷鍵
  - 現況：分散在各功能的設定頁
  - 開工前要確認：
    - 放在設定的新分頁，或做成啟動器指令
    - 只檢視，或也能編輯與移除
    - 是否建議快捷鍵給常用的項目
  - 依賴：無
- [ ] **LN-T5** 用 ⌥↑／⌥↓ 翻頁
  - 狀態：待釐清；選做
  - 來源：和 Raycast 比較（2026-12-28）；Raycast 的[更新日誌](https://www.raycast.com/changelog/macos)
  - 目的：結果很多時可以快速移動
  - 現況：在面板程式碼沒查到 Page Up／Page Down 或 ⌥ 加方向鍵的處理
  - 開工前要確認：
    - 先實機確認目前按下的結果，並確認 Raycast 的實際按鍵
    - 快捷鍵是否和輸入框移動游標或 `EmojiScreen` 的操作衝突
    - 一次移動幾列；是否適用所有清單
  - 依賴：無
- [ ] **LN-T6** 叫回搜尋紀錄、在區段間跳轉
  - 狀態：待釐清；選做
  - 來源：和 Raycast 比較（2026-12-28）；Raycast 的[說明](https://manual.raycast.com/search-bar)
  - 目的：用 ↑ 重複先前的搜尋，用 ⌘↑／⌘↓ 直接到下一個區段
  - 現況：沒有；上游[不做](not-planned.md)，理由是啟動器已會把常用項目往前排
  - 開工前要確認：
    - 兩項是否都需要
    - 搜尋紀錄保留多久、是否能清除，哪些內容不記錄
    - ↑ 在收合的面板是否已有其他用途
  - 依賴：無
- [ ] **LN-T7** 搜尋聯絡人
  - 狀態：待釐清；選做
  - 來源：和 Raycast 比較（2026-12-28）；Raycast 的[更新日誌](https://www.raycast.com/changelog/macos)
  - 目的：在啟動器找到聯絡人並打電話、寄信或拷貝資料
  - 現況：沒有；上游[暫緩](not-planned.md)，考慮另做外掛
  - 開工前要確認：
    - 需要通訊錄權限，是否接受；何時詢問
    - 可搜尋的欄位與動作
    - 是否用現有的 Raycast 延伸功能就足夠
  - 依賴：無
- [ ] **LN-T8** 直接輸入查詢天氣、航班與股價
  - 狀態：待釐清；選做
  - 來源：和 Raycast 比較（2026-12-28）；Raycast 的[說明](https://manual.raycast.com/calculator)
  - 目的：輸入 `weather in London` 之類的文字就看到答案
  - 現況：天氣與航班只有小工具；股價沒有資料來源
  - 開工前要確認：
    - 要支援哪幾種
    - 股價的資料來源、費用與延遲
    - 輸入的文字會送到外部服務，何時才送出
    - 中文輸入怎麼辨識
  - 依賴：無

#### 剪貼簿

- [ ] **CB-T4** 保留 RTF 與 HTML 格式
  - 狀態：待釐清；選做
  - 來源：和 Raycast 比較（2026-12-28）；Raycast 的[說明](https://manual.raycast.com/clipboard-history)
  - 目的：從歷史貼上時保留粗體、連結與表格
  - 現況：只存純文字；只有富文字時會轉成純文字（[clipboard.md](features/clipboard.md)）
  - 開工前要確認：
    - 資料量與保留期限；新增欄位的升級方式
    - 預設貼上保留格式或純文字
    - 編輯過的項目怎麼處理
  - 依賴：無
- [ ] **CB-T5** 依序貼上的重設與選項
  - 狀態：待釐清；選做
  - 來源：和 Raycast 比較（2026-12-28）；Raycast 的[說明](https://manual.raycast.com/clipboard-history)
  - 目的：貼錯時可以重新開始，也能調整等待時間
  - 現況：逾時固定 60 秒（`PasteSequence.idleTimeout`），沒有重設指令
  - 開工前要確認：
    - 要加入哪幾項：重設指令、可調逾時、貼上後換行
    - 選項放在哪裡，是否進備份與 `settings.json`
  - 依賴：無
- [ ] **CB-T6** 分享項目
  - 狀態：待釐清；選做
  - 來源：和 Raycast 比較（2026-12-28）；Raycast 的[說明](https://manual.raycast.com/clipboard-history)
  - 目的：把項目直接用 AirDrop 或訊息送出
  - 現況：沒有；檔案搜尋已有「分享…」
  - 開工前要確認：
    - 能否沿用檔案搜尋的做法
    - 文字、圖片與檔案是否都支援
  - 依賴：無

#### 檔案搜尋

- [ ] **FL-T2** 建立副本與存成快速連結
  - 狀態：待釐清；選做
  - 來源：和 Raycast 比較（2026-12-28）；Raycast 的[說明](https://manual.raycast.com/file-search)
  - 目的：在檔案搜尋完成常見的整理動作
  - 現況：沒有這兩項
  - 開工前要確認：
    - 副本的命名規則；是否只在同一個資料夾建立
    - 快速連結是否先打開編輯畫面
  - 依賴：無
- [ ] **FL-T3** 從動作選單排除檔案或資料夾
  - 狀態：待釐清；選做
  - 來源：和 Raycast 比較（2026-12-28）；Raycast 的[說明](https://manual.raycast.com/file-search)
  - 目的：看到不想要的結果時，直接讓它不再出現
  - 現況：有自訂忽略規則，要到設定頁輸入
  - 開工前要確認：
    - 排除單一路徑、整個資料夾或同名項目
    - 是否提供復原
  - 依賴：無
- [ ] **FL-T4** 瀏覽資料夾時選擇排序
  - 狀態：待釐清；選做
  - 來源：和 Raycast 比較（2026-12-28）；Raycast 的[說明](https://manual.raycast.com/file-search)
  - 目的：可以依名稱、日期或大小找檔案
  - 現況：沒查到選擇排序的功能，開工前先確認目前的順序
  - 開工前要確認：
    - 要提供哪些排序；是否記住選擇
    - 搜尋結果是否維持依相關程度排序
  - 依賴：無
- [ ] **FL-T5** 遵守 `.gitignore`
  - 狀態：待釐清；選做
  - 來源：和 Raycast 比較（2026-12-28）；Raycast 的[說明](https://manual.raycast.com/file-search)
  - 目的：搜尋時不出現專案的建置產物
  - 現況：`FileSearchIgnoreList` 的語法和 gitignore 相似，但程式碼沒有讀取專案的 `.gitignore`
  - 開工前要確認：
    - 是否預設開啟；忽略的檔案仍需要時怎麼找
    - 巢狀規則與 `!` 例外要支援到什麼程度
    - 對索引速度的影響
  - 依賴：無
- [ ] **FL-T6** 搜尋檔案內容
  - 狀態：待釐清；選做
  - 來源：和 Raycast 比較（2026-12-28）；Raycast 的[說明](https://manual.raycast.com/file-search)
  - 目的：只記得內容、不記得檔名時也找得到
  - 現況：沒查到搜尋檔案內容的功能；上游把檔案搜尋定位成只找檔案
  - 開工前要確認：
    - 使用 Spotlight 的索引，或自行建立；磁碟與電力用量
    - 要支援的格式與檔案大小上限
    - 和檔名結果放在一起，或另設模式
  - 依賴：無

#### 筆記

- [ ] **NT-T2** 釘選筆記並用 ⌘0～⌘9 打開
  - 狀態：待釐清；選做
  - 來源：和 Raycast 比較（2026-12-28）；Raycast 的[說明](https://manual.raycast.com/notes)
  - 目的：常用的筆記固定在前面，一個快捷鍵就打開
  - 現況：沒有釘選
  - 開工前要確認：
    - 釘選狀態存在哪裡，是否透過資料夾同步
    - 數字鍵和現有的 ⌘ 快捷鍵是否衝突
  - 依賴：無
- [ ] **NT-T3** 在看過的筆記間前後切換
  - 狀態：待釐清；選做
  - 來源：和 Raycast 比較（2026-12-28）；Raycast 的[說明](https://manual.raycast.com/notes)
  - 目的：用 ⌘[／⌘] 回到剛才的筆記
  - 現況：沒有；要打開切換清單
  - 開工前要確認：
    - 只記錄這次打開視窗後的順序，或跨重新啟動保留
    - 筆記刪除後怎麼處理
  - 依賴：無
- [ ] **NT-T4** 移動清單項目，完成的待辦移到下方
  - 狀態：待釐清；選做
  - 來源：和 Raycast 比較（2026-12-28）；Raycast 的[說明](https://manual.raycast.com/notes)
  - 目的：不用剪下貼上就能整理清單
  - 現況：沒有這兩項
  - 開工前要確認：
    - 快捷鍵；巢狀項目是否一起移動
    - 完成後自動移動，或另設指令；是否能復原
  - 依賴：無
- [ ] **NT-T5** `/` 插入選單與 `:` 插入表情符號
  - 狀態：待釐清；選做
  - 來源：和 Raycast 比較（2026-12-28）；Raycast 的[說明](https://manual.raycast.com/notes)
  - 目的：不記得快捷鍵也能插入格式與表情符號
  - 現況：格式在格式列與快捷鍵；沒有這兩種選單
  - 開工前要確認：
    - 觸發條件，避免輸入路徑、網址或時間時誤開
    - 和中文輸入法同時使用時的行為
  - 依賴：無
- [ ] **NT-T6** 螢光標記、收合標題、文字縮放
  - 狀態：待釐清；選做
  - 來源：和 Raycast 比較（2026-12-28）；Raycast 的[說明](https://manual.raycast.com/notes)
  - 目的：長筆記較容易閱讀與標示重點
  - 現況：沒有這三項
  - 開工前要確認：
    - 要加入哪幾項，分開做或一起做
    - 螢光標記的 Markdown 寫法，以及其他編輯器能否顯示
    - 收合與縮放的狀態是否保存
  - 依賴：無
- [ ] **NT-T7** 螢幕分享時隱藏筆記視窗
  - 狀態：待釐清；選做
  - 來源：和 Raycast 比較（2026-12-28）；Raycast 的[說明](https://manual.raycast.com/notes)
  - 目的：開會分享畫面時不會露出筆記
  - 現況：沒有這個設定
  - 開工前要確認：
    - 先確認目前的 macOS 與會議軟體仍會遵守視窗的排除設定
    - 預設開啟或關閉；是否也套用到其他視窗
  - 依賴：無
- [ ] **NT-T8** 插入圖片
  - 狀態：待釐清；選做
  - 來源：和 Raycast 比較（2026-12-28）；Raycast 的[更新日誌](https://www.raycast.com/changelog/macos)
  - 目的：把截圖或圖片放進筆記
  - 現況：沒有圖片附件
  - 開工前要確認：
    - 圖片存放位置與 Markdown 的引用方式
    - 如何[透過同步資料夾](superpowers/specs/2026-12-26-content-in-sync-folder.md)同步；刪除筆記時是否刪除圖片
    - 大小上限；是否載入網路圖片
  - 依賴：無

#### 文字片段、快速連結與表情符號

- [ ] **SN-T2** 調整關鍵字的展開時機
  - 狀態：待釐清；選做
  - 來源：和 Raycast 比較（2026-12-28）；Raycast 的[說明](https://manual.raycast.com/snippets)
  - 目的：減少打一般文字時誤觸發
  - 現況：輸入完關鍵字就展開；沒查到其他選項
  - 開工前要確認：
    - 提供哪些模式：只在完整單字時、輸入空白或標點後
    - 全域設定或每個片段各自設定；存在哪裡
    - 分隔字元是否保留；中文輸入時怎麼判斷單字
  - 依賴：無
- [ ] **SN-T3** 指定 app 停用展開
  - 狀態：待釐清；選做
  - 來源：和 Raycast 比較（2026-12-28）；Raycast 的[說明](https://manual.raycast.com/snippets)
  - 目的：在終端機或密碼管理程式等 app 不會展開
  - 現況：沒查到這個設定
  - 開工前要確認：
    - 停用所有片段，或可以個別指定
    - 清單是否同步到其他 Mac
  - 依賴：無
- [ ] **SN-T4** 建立片段副本與展開音效
  - 狀態：待釐清；選做
  - 來源：和 Raycast 比較（2026-12-28）；Raycast 的[說明](https://manual.raycast.com/snippets)
  - 目的：快速建立相似的片段，並知道展開成功
  - 現況：動作選單有編輯、新增、在 Finder 顯示與刪除，沒有副本；也沒有音效
  - 開工前要確認：
    - 兩項是否都需要
    - 副本的關鍵字留空，或要求輸入新的
    - 音效預設關閉或開啟
  - 依賴：無
- [ ] **SN-T5** 片段與快速連結的標籤
  - 狀態：待釐清；選做
  - 來源：和 Raycast 比較（2026-12-28）；Raycast 的[說明](https://manual.raycast.com/snippets)
  - 目的：數量變多時可以分類與篩選
  - 現況：兩者都沒有標籤
  - 開工前要確認：
    - 標籤存在哪裡；片段檔案增加欄位後，官方版能否讀取
    - 片段與快速連結是否共用同一組標籤
    - 是否用名稱前綴或資料夾就足夠
  - 依賴：無
- [ ] **QL-T1** 自動帶入目前分頁的網址
  - 狀態：待釐清；選做
  - 來源：和 Raycast 比較（2026-12-28）；Raycast 的[說明](https://manual.raycast.com/quicklinks)
  - 目的：建立快速連結時不用回瀏覽器拷貝
  - 現況：沒查到自動帶入的功能
  - 開工前要確認：
    - 支援哪些瀏覽器，以及控制它們所需的權限
    - 標題是否一起帶入
    - 剪貼簿也有網址時優先用哪個
  - 依賴：無
- [ ] **QL-T2** 優先切換到已開啟的分頁
  - 狀態：待釐清；選做
  - 來源：和 Raycast 比較（2026-12-28）；Raycast 的[說明](https://manual.raycast.com/quicklinks)
  - 目的：重複打開同一個連結時不會累積分頁
  - 現況：每次都打開連結，不檢查現有分頁
  - 開工前要確認：
    - 網址完全相同，或只比對網域
    - 每個連結各自設定，或全域設定
    - 支援哪些瀏覽器與所需權限
  - 依賴：無；和 QL-T1 相關
- [ ] **EM-T1** 自訂關鍵字、指定膚色貼上與拷貝 Unicode
  - 狀態：待釐清；選做
  - 來源：和 Raycast 比較（2026-12-28）；Raycast 的[說明](https://manual.raycast.com/emoji-symbols)
  - 目的：用自己習慣的詞找到表情符號，也能臨時換膚色
  - 現況：有釘選、常用與縮放；沒有這三項動作
  - 開工前要確認：
    - 要加入哪幾項
    - 自訂關鍵字存在哪裡，是否同步
    - Unicode 用 `U+1F44D` 或其他格式
  - 依賴：無

#### 視窗管理

- [ ] **WM-T2** 六分之一格
  - 狀態：待釐清；選做
  - 來源：和 Raycast 比較（2026-12-28）；Raycast 的[說明](https://manual.raycast.com/window-management)
  - 目的：在寬螢幕一次排六個視窗
  - 現況：沒有六分之一格的指令；上游認為視窗工具已完成
  - 開工前要確認：
    - 3 × 2 的六個位置是否都要；直立螢幕怎麼排
    - 能否用現有的自訂大小滿足需求
  - 依賴：無
- [ ] **WM-T3** 循環切換同一個 app 的視窗、最小化目前顯示器的視窗
  - 狀態：待釐清；選做
  - 來源：和 Raycast 比較（2026-12-28）；Raycast 的[說明](https://manual.raycast.com/window-management)
  - 目的：不打開清單就能切換或清空畫面
  - 現況：沒有這兩個指令
  - 開工前要確認：
    - 和系統的 ⌘` 有什麼不同，是否仍需要
    - 最小化後是否能一次還原；其他 Space 的視窗是否包含
  - 依賴：無
- [ ] **WM-T4** 套用佈局時處理其他視窗
  - 狀態：待釐清；選做
  - 來源：和 Raycast 比較（2026-12-28）；Raycast 的[說明](https://manual.raycast.com/window-management)
  - 目的：套用佈局後，畫面只留下需要的視窗
  - 現況：佈局不處理其他視窗；[Rooms](features/window-rooms.md) 進入時會隱藏其他 app，並把其他視窗移出畫面
  - 開工前要確認：
    - Rooms 是否已能滿足需求
    - 最小化、隱藏或關閉；是否只限同一個顯示器
    - 每個佈局各自設定，或全域設定
  - 依賴：無
- [ ] **WM-T5** 用 ⌘Tab 切換視窗
  - 狀態：待釐清；選做
  - 來源：使用者詢問能否用「切換視窗」換掉內建的 ⌘Tab（2026-12-29）
  - 目的：按 ⌘Tab 時打開 Tinycast 的「切換視窗」，不是系統的 app 切換器
  - 現況（來自閱讀程式碼，沒有實際試按）：
    - ⌘Tab 由 macOS 保留，會先被系統攔下；`SpotlightShortcut` 已用非公開的介面停用 Spotlight 的快速鍵，做法可以沿用
    - 按一次只打開清單，按第二次再放開修飾鍵才會切換（[navigation.md](features/navigation.md#stepping-with-the-shortcut)）
    - 清單以視窗為單位，沒有視窗的 app 不會出現；使用者已決定列出（2026-12-31），由 [WM-T6](superpowers/plans/2026-12-31-window-switch-windowless.md) 處理
  - 開工前要確認：
    - 先用 ⌥Tab 試用後，是否仍需要取代 ⌘Tab
    - 按一下就放開時，是否直接切換到上一個視窗；只限 ⌘Tab，或所有快速鍵都改
    - 系統的 ⌘Tab 與 ⌘⇧Tab 何時停用與恢復；Tinycast 當掉或非公開的介面失效時怎麼補救
  - 依賴：無

#### 系統動作

- [ ] **SY-T1** 結束所有 app 時保留部分 app
  - 狀態：待釐清；選做
  - 來源：和 Raycast 比較（2026-12-28）；Raycast 的[說明](https://manual.raycast.com/system-commands)
  - 目的：一次結束其他 app，保留正在用的或指定的 app
  - 現況：只固定排除 Finder 與 Tinycast（`AppLauncher.quitAllExclusions`）；上游[不做](not-planned.md)「結束其他所有 app」
  - 開工前要確認：
    - 保留最前面的 app、使用自訂清單，或兩者都要
    - 清單是否同步到其他 Mac
    - 是否沿用現有的確認對話框
  - 依賴：無
- [ ] **SY-T2** 重新啟動最前面的 app
  - 狀態：待釐清；選做
  - 來源：和 Raycast 比較（2026-12-28）；Raycast 的[說明](https://manual.raycast.com/applications)
  - 目的：目前的 app 出問題時，一個指令就重新啟動
  - 現況：可以在啟動器找到該 app 後重新啟動，沒有直接作用於最前面 app 的指令
  - 開工前要確認：
    - 是否先詢問
    - app 因未儲存的內容而沒有結束時怎麼處理
  - 依賴：無
- [ ] **SY-T3** 選擇音訊輸出與輸入裝置
  - 狀態：待釐清；選做
  - 來源：和 Raycast 比較（2026-12-28）；Raycast 的[說明](https://manual.raycast.com/system-commands)
  - 目的：不用打開系統設定就能切換耳機、喇叭與麥克風
  - 現況：有音量與麥克風靜音，沒有切換裝置
  - 開工前要確認：
    - 做成清單，或每個裝置各是一個可設快捷鍵的指令
    - 裝置中斷連線後怎麼處理
  - 依賴：無
- [ ] **SY-T4** Wi-Fi 開關與切換網路
  - 狀態：待釐清；選做
  - 來源：和 Raycast 比較（2026-12-28）；Raycast 的[說明](https://manual.raycast.com/system-commands)
  - 目的：在啟動器開關 Wi-Fi 或連到其他網路
  - 現況：有藍牙開關，沒有 Wi-Fi
  - 開工前要確認：
    - 只做開關，或也能切換已儲存的網路
    - 讀取網路名稱可能需要定位權限，是否接受
    - 能否不保存或顯示密碼
  - 依賴：無
- [ ] **SY-T5** 專注模式
  - 狀態：待釐清；選做
  - 來源：和 Raycast 比較（2026-12-28）；Raycast 的[說明](https://manual.raycast.com/focus)
  - 目的：在一段時間內封鎖會分心的 app 與網站
  - 現況：沒有；上游[不做](not-planned.md)計時與專注功能
  - 開工前要確認：
    - 是否用 macOS 的專注模式加上捷徑就足夠
    - 封鎖網站的方式與所需權限
    - 臨時解除與提早結束的規則
  - 依賴：無
- [ ] **SY-T6** 自動結束閒置的 app
  - 狀態：待釐清；選做
  - 來源：和 Raycast 比較（2026-12-28）；Raycast 的[說明](https://manual.raycast.com/auto-quit)
  - 目的：太久沒用的 app 自動結束，釋放記憶體
  - 現況：沒有；上游[不做](not-planned.md)，結束 app 一律由使用者操作
  - 開工前要確認：
    - 適用的 app 與閒置時間
    - 有未儲存的內容、播放中或背景工作時怎麼處理
    - 是否先通知
  - 依賴：無

#### 行事曆

- [ ] **CA-T2** 回覆邀請、拷貝空檔與封鎖時段
  - 狀態：待釐清；選做
  - 來源：和 Raycast 比較（2026-12-28）；Raycast 的[說明](https://manual.raycast.com/calendar)
  - 目的：不用打開行事曆 app 就能處理會議安排
  - 現況：沒有這三項
  - 開工前要確認：
    - 先確認系統 API 能否回覆邀請；不能時只做另外兩項
    - 空檔的範圍、工作時間與拷貝格式
    - 拷貝空檔是否先獨立完成
  - 依賴：無

#### 計算機與小工具

- [ ] **CC-T2** 顏色計算
  - 狀態：待釐清；選做
  - 來源：和 Raycast 比較（2026-12-28）；Raycast 的[說明](https://manual.raycast.com/calculator)
  - 目的：直接混色、檢查對比度、調亮或調暗
  - 現況：輸入色碼會顯示顏色卡並可換格式；`mix red and blue`、`contrast #fff on #12F999`、`lighten #12F999 by 10%`、`tomato at 50%`、`#12F999 as rgb` 沒有結果
  - 開工前要確認：
    - 要支援哪幾種運算與寫法
    - 對比度是否標示 WCAG 等級
  - 依賴：無
- [ ] **WG-T1** 用指令顯示或隱藏小工具
  - 狀態：待釐清；選做
  - 來源：和 Raycast 比較（2026-12-28）；Raycast 的[說明](https://manual.raycast.com/widgets)
  - 目的：需要時才顯示小工具，平常保持面板精簡
  - 現況：沒查到對應的指令
  - 開工前要確認：
    - 先確認現有設定；隱藏全部，或個別切換
    - 隱藏時是否停止更新資料
    - 狀態是否同步到其他 Mac
  - 依賴：無

### 資料夾同步

- [ ] **FS-T8** app 不在時加入資料夾，舊別名不蓋掉新的
  - 狀態：待釐清；選做
  - 來源：AI-T3 的 review 讀程式碼時發現（2026-12-28），尚未重現；使用者同意列為 task。聊天預設組合的別名已在 AI-T3 修正
  - 目的：裝回 app 後，它在這台的舊別名不會蓋掉其他 Mac 較新的別名，符合[偏好設定同步](superpowers/specs/2026-12-26-folder-sync-settings.md)的 R28
  - 開工前要確認：
    - 先寫失敗測試重現：B 留有某個 app 的別名但 app 不在，加入還沒有這個別名的資料夾；A 之後修改別名；B 在讀到 A 的修改之前裝回 app 並同步
    - 快捷鍵與隱藏狀態是否有同樣的問題，要不要一起修
    - 比照 AI-T3 的做法時，已解除安裝的 app 留下的別名也會寫進資料夾，是否可以接受
  - 依賴：無
- [ ] **FS-T9** 移除 iCloud 同步
  - 狀態：待釐清；選做
  - 來源：使用者決定之後不再合併上游，停用的 iCloud 同步不需要再留（2026-12-31）；起因是它的測試在完整驗證時偶發失敗
  - 目的：刪掉用不到的程式碼與測試，減少維護與偶發失敗；看得到的功能與資料夾同步的行為都不變
  - 現況：
    - `Features/CloudSync/` 約 2,500 行。app 沒有 iCloud 權限，設定頁已隱藏，開關會在啟動時關閉
    - 資料夾同步共用其中的 `SyncSource`、`SyncChanges`、`SyncPayload`、`RecordSyncSource`、`SyncVersion`、`SyncSettingScope` 與 `SyncEntryKey`；筆記與文字片段共用 `SyncFileName`，不能整個資料夾直接刪除
    - 測試 `queuedSavesCannotReadFromAReplacementFolder` 更換資料夾的步驟，和已刪除的偶發失敗測試相同，會隨這個 task 移除
  - 範圍：
    - 把上述共用型別移出 `Features/CloudSync/`，只保留還有人使用的部分
    - 移除 CloudKit 的連線、狀態、設定頁與 `AppCore` 的組裝，以及只供 iCloud 使用的同步來源與測試；資料夾同步仍在用的來源保留
    - 移除 `TinycastCloud.entitlements`、`Config/CloudKit/` 與 CloudKit 腳本，以及只供它使用的翻譯與設定搜尋項目
    - 同步 `AGENTS.md`、`README.md`、`tdd.md` 與術語表
  - 開工前要確認：
    - 舊的偏好設定（`iCloudSyncEnabled` 等三個鍵）與本機的同步狀態檔：留著不管，或在升級時清掉；要先確認讀取含這些鍵的舊備份不會失敗
  - 依賴：BP-T2（改寫「保留不刪」的規則）、BP-T3（移除引用 CloudKit 腳本的發版流程）
  - 驗收：
    - `Tinycast/`、`Sources/` 與 `Tests/` 沒有 `import CloudKit`，也沒有 iCloud 同步的設定與介面文字
    - 資料夾同步、筆記、文字片段、備份與設定的測試全部通過，完整驗證通過
    - 用移除前的設定、備份與同步資料夾啟動，資料不遺失，兩台 Mac 之間仍能同步

### 改名為 Bellpull

共同背景：使用者決定改名為 Bellpull，不再合併上游，並移除已停用的功能（2026-12-31）。建議順序是 T2 → T3～T9、T13 與 `FS-T9` → T10、T11、T12 → T1。先移除再改名，要改的檔案比較少。T10～T12 都完成之前不安裝日常版本，原因：只改名稱、還沒換 bundle ID 的版本會和舊的 `Tinycast.app` 被 macOS 當成同一個 app。

- [ ] **BP-T2** 改寫開發規則，停止與上游同步
  - 狀態：可開工；必要
  - 來源：共同背景。`AGENTS.md` 仍要求定期合併上游、隱藏的功能保留程式碼，和新方向衝突
  - 目的：之後的 task 可以直接修改、搬移或刪除上游的程式碼與文件
  - 範圍：
    - `AGENTS.md`：移除「與上游同步」一節，其中仍有效的規則（內建 Raycast 延伸功能的打包設定、只保留兩種語言）移到「不可違反的設計約束」；改寫開頭、文件清單與結構中「上游」「fork」的說法
    - `docs/tdd.md` §7：版本號從 `1.0.0` 起，build 號用 `<建置日期>`，git tag 用 `bellpull-<版本號>-<建置日期>`；同一天的第二版起，build 號與 tag 加上 `.2`、`.3`。tag 不用 `v<版本號>`，原因：會和上游的 tag 撞名，每天檢查上游版本的排程也會把它誤認成已合併的上游版本
    - `docs/` 的上游文件改由這個 repo 維護：設計文件中「上游文件不修改，以本文件為準」的差異表，等改到該功能時再併回，不在這個 task 一次處理
    - 移除 `upstream` remote
    - 保留每天 08:50 檢查上游新版本的 T3 排程「Tinycast 上游新版本」，只當作參考：有重大問題的修正時，自己實作到這個 repo，不合併。通知內容要跟著改：拿掉「說『同步上游』」，改為優先列出安全性與會遺失資料的修正，並提到原生延伸功能 SDK 的消息
  - 注意：排程用上游的網址查詢，不需要 `upstream` remote；它靠 repo 中上游的 `v*` tag 判斷最後合併的版本，所以這些 tag 保留不刪
  - 依賴：無

- [ ] **BP-T3** 移除上游的官網、CI、發版與社群檔案
  - 狀態：可開工；必要
  - 來源：共同背景
  - 目的：repo 只留下自己會用到的檔案；看得到的功能不變
  - 範圍：
    - `website/`（180 個檔案）、`.github/`（13 個）、`Config/Profiles/`
    - 發版與簽章腳本：`build-dmg`、`make-dmg`、`dmg-layout`、`package-release`、`release-notes`、`sign-update`、`check-update-path`、`verify-signature`、`import-signing-identity`、`install-provisioning-profile`、`select-xcode`、`upload-website-media`；刪除前逐一確認沒有其他地方使用
    - `CONTRIBUTING.md`、`CODE_OF_CONDUCT.md`、`SECURITY.md`、`CONTRIBUTOR_LICENSE_AND_FEEDBACK_AGREEMENT.md`、`docs/release.md`、`docs/signing.md`；`docs/README.md` 等處的連結一起更新
  - 不含：`LICENSE`、`NOTICE.md` 與各延伸功能的授權檔，授權要求保留；CloudKit 腳本由 `FS-T9` 移除
  - 依賴：BP-T2
  - 驗收：完整驗證通過；保留的文件沒有失效的本機連結；兩個 Node 檢查腳本、`sync-strings.sh`、`raycast-extension.js` 與產生資料的腳本仍可執行

- [ ] **BP-T4** 移除自動更新
  - 狀態：可開工；必要
  - 來源：共同背景。更新來源是上游的正式版，一直停用
  - 目的：刪掉用不到的程式碼；使用者看不到差別
  - 範圍：
    - `Features/Updates/`（約 1,200 行）與它的測試，`AppCore`、選單列、app 選單、設定、關於頁、面板選單與指令中的更新入口，以及 `Info.plist` 的 `TinycastUpdatePublicKey`
    - `ToolRunner` 也由 `AppleShortcutRunner` 使用，移到共用位置後保留；`UpdateReadiness` 還由 `AppCore.canInterruptUser` 使用，而後者只剩支持提醒（BP-T5）在用，兩個 task 中較晚做的那個移除它們
    - 只供更新使用的偏好設定、翻譯、設定搜尋項目與 `docs/features/updates.md`
  - 不含：Raycast 延伸功能自己的 `checkForUpdates`，它檢查的是延伸功能的新版本
  - 依賴：BP-T2
  - 驗收：完整驗證通過；含有舊更新設定的備份與同步檔仍能讀取；捷徑（Apple Shortcuts）仍能列出與執行

- [ ] **BP-T5** 移除支持、聯絡與更新日誌入口
  - 狀態：可開工；必要
  - 來源：共同背景。這些入口指向上游作者，已經隱藏
  - 目的：刪掉用不到的程式碼；使用者看不到差別
  - 範圍：
    - `Features/Support/` 與它的測試、`supportReminders` 設定、`command:support`、關於頁的連結與支持區段、面板選單的更新日誌
    - 只供它們使用的圖片、翻譯與 `docs/features/support.md`；`BrandArtwork` 由歡迎頁使用，保留；`BrandGitHub` 等圖片也列在 Raycast 的符號清單，先確認再刪
  - 不含：關於頁的「© 2026 Abue Ammar · Released under AGPL-3.0」，授權要求保留
  - 依賴：BP-T2
  - 驗收：完整驗證通過；含有 `supportReminders` 的舊備份、`settings.json` 與同步檔仍能讀取

- [ ] **BP-T6** 移除 Raycast 匯出檔（`.rayconfig`）的匯入
  - 狀態：可開工；必要
  - 來源：共同背景。入口已經隱藏
  - 目的：刪掉用不到的程式碼；使用者看不到差別
  - 範圍：
    - `Features/Backup/` 的 `RaycastImport`、`RaycastImportError`、`RaycastDecoder`、`RaycastImportReader`、`RaycastImportSelection`、`Scrypt`，以及只剩它使用的 `Platform/Compression/Zlib.swift`
    - 備份頁的區段、`command:import-from-raycast`、歡迎導覽的 `importData` 頁與測試、翻譯、`docs/features/raycast-import.md`
  - 不含：指令頁的「Import Raycast Scripts」、快速連結的 `RaycastQuicklinkImport`、Raycast 延伸功能頁的「Import from Raycast」，以及 `.tinycast` 備份
  - 依賴：BP-T2
  - 驗收：完整驗證通過；`.tinycast` 備份的匯出與匯入不變；看過歡迎導覽的使用者不會再看到一次

- [ ] **BP-T7** 移除 `settings.json` 鏡像與其他隱藏的入口
  - 狀態：待釐清；選做
  - 來源：共同背景
  - 目的：偏好設定只剩資料夾同步與備份兩條路
  - 現況：
    - `SettingsFileKey`、`SettingsFileFormat`、`SettingsFileBinding`、`SettingsFileJSON`、`SettingsFileSchema` 等也由資料夾同步使用，只能移除檔案鏡像本身（`SettingsFileRepository`、`SettingsFileMonitor` 與 `AppCore` 的接線）
    - 這台 Mac 的鏡像已經關閉；選了同步資料夾的 Mac 會自動關閉它
  - 範圍：檔案鏡像、備份頁的 Not Included 與 Settings File 區段、筆記與文字片段選擇資料夾的入口（`offersFolder`、`offersFolderChoice`）
  - 開工前要確認：
    - 其他 Mac 是否仍開著鏡像（`defaults read com.abueammar.tinycast settingsFileEnabled`）
    - 沒選同步資料夾、但自訂過筆記或文字片段位置的情況是否還要支援
  - 依賴：BP-T2

- [ ] **BP-T8** 移除原生延伸功能
  - 狀態：可開工；必要
  - 來源：盤點時發現它在日常版本不能執行；使用者決定移除，等上游的 SDK 出來再評估加回（2026-12-31）
  - 目的：移除一個不能用的設定頁，並少維護約 14,900 行程式碼與 7,900 行測試
  - 現況：
    - 執行前要驗證 Developer ID 簽章，而且簽章的團隊必須等於 `Info.plist` 的 `TinycastExtensionsTeamID`。這個 repo 沒有這個鍵，所以 Release 版一律拒絕；只有 Debug 版能執行開發者自己連結的 bundle
    - 這台 Mac 沒有安裝任何原生延伸功能；Raycast 延伸功能是另一套，不受影響
    - 先前決定兩者並存（[設計](superpowers/specs/2026-12-26-raycast-extensions.md)），理由之一是移除會讓每次合併上游都衝突，這個理由已不成立
  - 範圍：
    - `Features/Extensions/`、它的測試、設定頁、設定搜尋項目、只有它使用的字串與翻譯
    - 牽連的地方：小工具（`ExtensionWidgetSession`）、快速鍵、深層連結、資料夾同步的 `ExtensionCommandID`；行事曆使用的 `ExtensionFormDateInput` 要搬走並保留
  - 注意：
    - 深層連結 `tinycast://extensions/…` 由 Raycast 延伸功能使用，要保留
    - 小工具版面若存有原生延伸功能的項目，移除後仍要能讀取，其他小工具不能遺失
  - 移除後要加回來：從上游當時的版本複製整個功能再調整，不必保留現在的程式碼（舊版也留在 git 歷史）。要處理改名後的識別字、重新接上小工具與快速鍵等入口，並決定信任哪個簽章團隊；同時保留上游的版權聲明，SDK 若另外發布，先確認它的授權
  - 依賴：BP-T2
  - 驗收：
    - 單元測試：含原生延伸功能項目的小工具版面、快速鍵與同步資料都能讀取，其他內容不遺失
    - Raycast 延伸功能的執行、設定與 `tinycast://extensions/…` 連結，以及行事曆新增事件的日期輸入都和移除前相同

- [ ] **BP-T9** 匯率改用自己選的來源，不再連到上游伺服器
  - 狀態：可開工；必要
  - 來源：盤點時發現匯率來自上游作者的 `tinycast.dev`；使用者決定改成自己實作（2026-12-31）
  - 目的：上游停止服務或擋掉請求時，計算機仍能換算；也不再使用別人的伺服器
  - 做法：app 直接下載 [fawazahmed0/exchange-api](https://github.com/fawazahmed0/exchange-api) 的每日匯率（CC0，不需要 API key），不架設伺服器
    - 主要網址 `https://cdn.jsdelivr.net/npm/@fawazahmed0/currency-api@latest/v1/currencies/usd.min.json`，失敗時改用同一個專案的 `https://latest.currency-api.pages.dev/v1/currencies/usd.min.json`
    - 一份檔案同時有法定貨幣、加密貨幣與貴金屬。實測（2026-12-31）涵蓋現有清單，只缺智利的 `CLF`（計價單位，不是流通貨幣）
    - 比較過的來源：Frankfurter 沒有台幣；open.er-api.com 沒有加密貨幣與貴金屬，而且要標示出處；Coinbase 缺 LUNA、NEO、TRX、XMR 與貴金屬
  - 範圍：
    - `CurrencyRateStore` 的下載網址與 `CurrencyFeed` 的解析。匯率都是「1 美元兌多少」，加密貨幣不必再取倒數
    - 每日更新，加密貨幣不是即時價格；快取維持 24 小時，結果卡片改為顯示資料本身的日期，不是下載時間
    - `gen-currencies.js`：新來源混有大量加密貨幣，不能再用「來源有列就收錄」，改以 CLDR 的貨幣為準；`CLF` 從清單移除
    - 天氣小工具的 `User-Agent` 仍寫著上游的名稱與網址，改成這個 repo 的
    - 同步 `docs/features/calculator.md`
  - 依賴：BP-T2
  - 驗收：
    - 單元測試：解析新格式；主要網址失敗時改用備用網址；兩者都失敗時顯示上次存下的匯率與日期；升級後讀到舊版快取不會出錯
    - 台幣、日圓、比特幣與黃金都能換算；程式碼中不再有 `tinycast.dev/api/v1/currencies`

- [ ] **BP-T13** 移除航班小工具
  - 狀態：可開工；必要
  - 來源：資料來自上游作者的 `tinycast.dev`；使用者決定不自己實作（2026-12-31）
  - 目的：不再把航班編號送到上游的伺服器，也不留一個隨時可能失效的小工具
  - 範圍：
    - `Flight*` 的 model、service、設定與畫面（約 1,000 行，另有 370 行測試）；`PaletteMode.flightDetails`、小工具動作選單、設定頁的 Flight Tracker 區段與設定搜尋項目
    - 設定鍵 `widgetFlight`，包括 `settings.json`、資料夾同步與備份的對應
    - 只有航班使用的字串與翻譯；`docs/features/widgets.md`
  - 注意：小工具版面以名稱儲存，直接刪掉 `flightTracker` 會讓含有它的版面整份讀取失敗。讀取時要略過不認得的項目，並重新分配寬度
  - 依賴：BP-T2
  - 驗收：
    - 單元測試：含航班的舊版面讀取後，其他小工具、順序與世界時鐘的時區都還在；舊的 `settings.json`、備份與同步資料含航班設定時不會出錯
    - 程式碼中不再有 `tinycast.dev/api/v1/flights`

- [ ] **BP-T10** app 名稱、介面文字與品牌色改為 Bellpull
  - 狀態：可開工；必要
  - 來源：共同背景
  - 目的：使用者看到的名稱與顏色都是 Bellpull
  - 範圍：
    - 產品名稱：`Bellpull.app`、`Bellpull Dev.app`、`Bellpull Dev E2E.app`
    - 介面文字：`Localizable.xcstrings` 有 123 個字串含有舊名稱，加上 `InfoPlist.xcstrings` 的 7 個與 `ServicesMenu.xcstrings` 的 2 個；英文與繁中一起改
    - 品牌色從紫色改為圖示的磚紅色：`Theme.Colors.brand`、`brandHighlight` 與 `brandCanvas`，用於歡迎頁、關於頁與行事曆進行中的標記；確認淺色與深色外觀的對比足夠
    - 匯出備份的預設檔名與說明文字；副檔名與檔案類型由 BP-T12 處理
  - 不含：原作者的版權聲明、`NOTICE.md`，以及說明來源時提到的 Tinycast
  - 依賴：BP-T2；建議在 BP-T4～BP-T8 之後，要改的字串比較少
  - 驗收：完整驗證通過；介面、權限詢問與「服務」選單沒有舊名稱；翻譯檢查沒有缺漏

- [ ] **BP-T11** 程式碼、target 與檔名改為 Bellpull
  - 狀態：可開工；必要
  - 來源：共同背景
  - 目的：程式碼與專案檔使用同一個名稱；看得到的行為不變
  - 範圍：
    - 目錄與專案：`Tinycast/`、`Tests/TinycastTests/`、`Tests/TinycastEndToEndTests/`、`Tinycast.xcodeproj`、scheme、target、`tinycast.icon`、`Tinycast.xcconfig`、entitlements、`Package.swift`、`.swiftlint.yml`、`.gitignore`、`.vscode/`；`Tinycast.xcodeproj` 與 `Package.swift` 同時改
    - 型別、函式、建置設定（`TINYCAST_*`）、佇列與記錄的識別碼，以及 Raycast 執行環境的 `__tinycast…` 與 `onTinycast…`；最後這組要連同 `Scripts/raycast-runtime/` 一起改並重新產生
    - 仍有效的文件、`AGENTS.md`、`tdd.md` 的指令與連結
    - 目錄搬移用 `git mv`，和內容修改分開 commit。原因：git 才能追蹤檔案的歷史
  - 不含：會影響已存資料的識別碼，由 BP-T12 處理；`plans/archive/` 的歷史文件不改
  - 依賴：BP-T3～BP-T9、BP-T13、`FS-T9`；BP-T10
  - 驗收：完整驗證與 `Scripts/raycast-runtime/` 的測試通過；`git grep -i tinycast` 剩下的每一處都有保留的理由（授權、來源、相容舊資料、歷史文件）

- [ ] **BP-T12** 換成新的 bundle ID 並遷移資料
  - 狀態：待釐清；必要
  - 來源：共同背景；bundle ID 要和使用者其他 app 的格式一致
  - 目的：Bellpull 和官方的 Tinycast 是兩個獨立的 app，升級後設定與資料都還在
  - 現況（換 ID 後不會自動帶過來的內容）：
    - 偏好設定：`com.abueammar.tinycast` 的 `UserDefaults`
    - `~/Library/Application Support/com.abueammar.tinycast/`：剪貼簿、AI 聊天、快速連結、排名、截圖文字、Raycast 延伸功能與它們的資料；SQLite 要連同 `-wal` 一起搬
    - 鑰匙圈：`<bundle ID>.ai-api-keys`、`ai-request-headers`、`mcp-secrets`、`installed-ai-environment`、`extension-secrets`
    - 同步資料夾中的 `<bundle ID>/`：名稱不同的 Mac 彼此看不到；`Notes` 與 `Snippets` 不受影響
    - 隱私權限、登入時打開：macOS 依 bundle ID 記錄，要重新授予與開啟
    - `~/.config/tinycast/`、快取可以不搬
  - 範圍：
    - 改為 `com.cash.bellpull`，開發版為 `com.cash.bellpull.dev`、`.dev.e2e`；helper 跟著改
    - 第一次啟動時遷移：只複製，不移動也不刪除舊資料；舊 app 執行中不遷移；中途失敗可以重來，已有新資料時不覆蓋
    - 深層連結改為 `bellpull://`，仍接受 `tinycast://`。原因：已存的快速連結、腳本與其他工具可能還在使用
    - 備份副檔名改為 `.bellpull`，仍能匯入 `.tinycast`
    - 先寫設計文件與驗收範例；遷移程式依 [migrations.md](migrations.md) 登記移除條件
  - 開工前要確認：
    - 同步資料夾：自動從舊的子資料夾帶入，或要求每台 Mac 一起升級；要避免新舊版本並存時資料分岔
    - 官方版的 Tinycast 之後是否可能裝回來，決定要不要繼續註冊 `tinycast://`
    - 鑰匙圈的舊項目由舊簽章建立，讀取時 macOS 可能逐項詢問；可以接受，或改成重新輸入
  - 依賴：BP-T10、BP-T11

- [ ] **BP-T1** 重拍 README 的截圖
  - 狀態：可開工；選做
  - 來源：README 原本放的是上游的英文版截圖，使用者決定先拿掉，改名後再拍（2026-12-31）
  - 目的：README 顯示 Bellpull 實際的繁中介面
  - 範圍：
    - 繁中介面的啟動器面板一張，搜尋結果同時有 app、指令與 fork 新增的功能，例如搜尋截圖或每日筆記
    - 用開發版搭配示範資料與系統內建桌布拍攝，不使用日常版本。原因：repo 是公開的，日常版本會拍到剪貼簿、筆記、行事曆與常用的 app
    - 拍攝會開啟視窗並搶走焦點，執行前先取得使用者同意
    - README 已有示意圖時，用截圖取代它
  - 依賴：BP-T10、BP-T12
  - 驗收：截圖中沒有 Tinycast 的名稱、舊圖示或個人資料；README 在 GitHub 的淺色與深色主題都清楚
