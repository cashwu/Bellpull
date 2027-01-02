<h1 align="center">
  <img src="docs/images/icon.png" alt="Bellpull app 圖示" width="128" height="128"><br>
  Bellpull（喚鈴）
</h1>

<p align="center">
  個人使用的原生 macOS 啟動器，以 <a href="https://github.com/abue-ammar/tinycast">abue-ammar/tinycast</a> 為基礎修改，加上自己要用的功能與繁體中文介面。
</p>

<p align="center">
  <img src="docs/images/hero.png" alt="Bellpull 繁體中文啟動器面板，搜尋「截圖」列出 app 與指令" width="830">
</p>

使用 SwiftUI 與 AppKit 開發，支援 Apple 晶片、macOS 26 以上的 Mac。

> [!NOTE]
> Bellpull 是 Tinycast 的修改版，2026 年 12 月 24 日從上游 fork，現在獨立開發，不再合併上游的更新，也不是官方版本。它只依個人需求修改，不提供下載檔，要自行建置。
> 想安裝官方版、回報官方版的問題或支持原作者，請到 [Tinycast 的 repository](https://github.com/abue-ammar/tinycast) 或[官網](https://tinycast.dev)。

## 新增的功能

以下是和上游（Tinycast）的主要差異，各功能的規則見[設計文件](docs/superpowers/specs/)。

### 同步、延伸功能與介面

- **資料夾同步**：透過 Synology Drive 之類的同步資料夾，在多台 Mac 之間同步偏好設定、快速連結、AI 指令、別名、快速鍵、筆記與文字片段等內容。
- **[原生延伸功能](docs/superpowers/specs/2027-01-01-native-extensions.md)**：在設定中安裝、核准或撤銷同團隊簽署的 BellpullKit 本機套件。輸入 `native <識別碼>` 執行。
- **Raycast 延伸功能**：可以安裝並執行 Raycast 延伸功能，預設關閉。
- **[圖片處理](docs/superpowers/specs/2027-01-01-native-extensions.md#內建圖片處理)**：獨立核准後可批次轉檔、調整尺寸、套用濾鏡與去背。改格式另存，取代前確認並保留備份。
- **[Safari](docs/superpowers/specs/2027-01-01-native-extensions.md#內建-safari)**：獨立核准後可搜尋分頁、書籤、瀏覽記錄和閱讀列表，操作視窗、分頁與拷貝連結。AI 標題整理須另外啟用。
- **[Speedtest](docs/superpowers/specs/2027-01-01-native-extensions.md#內建-speedtest)**：在「原生延伸功能」核准後可管理舊測速記錄。授權確認前暫不開放實際測速。
- **[UUID 產生器](docs/superpowers/specs/2027-01-01-native-extensions.md#內建-uuid-generator)**：在「原生延伸功能」核准後即可產生 UUID v4、v5、v7、ULID 和 TypeID，轉換格式及管理歷史紀錄。不必開啟 Raycast 延伸功能。
- **表單草稿**：新增或編輯快速連結、文字片段、行程與自訂指令時，沒儲存的內容會留在啟動器的「草稿」區段，可以接著填或刪除。
- **從剪貼簿歷史貼進表單**：在上述表單中打開剪貼簿歷史，選一筆就貼進原本的欄位並回到表單。
- **重新啟動最前方的 App**：從啟動器或全域快捷鍵要求 App 正常結束，保留儲存提示，5 秒內確認結束才重開。
- **切換音訊裝置**：從啟動器或全域快捷鍵選擇輸出與輸入裝置。這台 Mac 記得清單中出現過的藍牙裝置，離線時標示「未連線」。
- **搜尋截圖**：選定資料夾後，用圖片中的文字尋找截圖，並預覽、貼上或拷貝。
- **介面語言**：只有英文與繁體中文（台灣用語）。使用繁中介面時，動作選單與設定也能用英文搜尋。

### AI

- 聊天預設組合可以用名稱、別名、全域快速鍵或深層連結呼叫。
- 編輯已送出的提問並重問，也能搜尋聊天記錄的對話內文。
- 刪除的聊天會移到「最近刪除」，最長可在 30 天內回復。
- 附加 `.srt` 與 `.vtt` 字幕檔，也能從 Finder 送出。
- 按 ⌘⇧A 把 Safari 目前的網頁附加到快速 AI 或 AI 聊天。
- 追問時重送先前附加的圖片、PDF 與文字檔，模型仍能參考它們。
- 在任何 app 選取文字後按快捷鍵，附加到快速 AI 並提問。
- 按快捷鍵框選畫面或選擇視窗，把螢幕截圖附加到快速 AI 並提問；⌘⇧A 也能截圖。
- 在剪貼簿歷史記錄、搜尋截圖或筆記找到內容後，直接針對它詢問 AI；也能在對話中按 ⌘⇧A 挑選這些內容。
- 把快速 AI 的回答貼回原本的 app，也可以把 ↵ 改成拷貝或在 AI 聊天中繼續。
- 切換對話、關閉或最小化 AI 聊天視窗後，回答完成、失敗或工具需要授權時會短暫提示。
- 接著追問快速動作的結果。
- Claude 指令的模型可以搜尋網頁；API 連線、OpenCode、Grok 與 Cursor 的模型會知道今天的日期。

### 其他功能

| 功能 | 新增內容 |
|---|---|
| 啟動器 | 在動作選單設定別名與全域快速鍵 |
| 剪貼簿 | 刪除最近的項目、重新命名、拷貝圖片中的 QR code 內容、貼到密碼欄位 |
| 檔案搜尋 | 選擇其他 app 打開檔案、在終端機打開資料夾、更多預設忽略規則 |
| 切換視窗 | 在清單中關閉視窗、切換全螢幕，也列出執行中但沒有視窗的 app |
| 選單列項目 | 常用的項目排在前面 |
| 行事曆 | 新增行程時可選日期、全天與行事曆，並填寫地點、網址與備註 |
| 筆記 | 用一個指令打開今天的每日筆記 |
| 文字片段 | 從 macOS 的文字替代匯入、在設定中搜尋片段 |
| 計算機 | 中文日期、Unix 時間差、dBm 換算 |

## 移除或隱藏的上游功能

- **自動更新**：移除，因為更新來源是官方版。要更新時，取得最新的原始碼後重新建置。
- **iCloud 同步**：移除，因為本機憑證無法取得需要的權限。跨機同步改用資料夾同步。
- **聯絡、支持與更新日誌**：移除，因為這些入口指向上游作者。
- **上游的原生延伸功能**：移除，因為只有上游簽章的版本能執行。Raycast 延伸功能不受影響。
- **Raycast 匯出檔（`.rayconfig`）的匯入**：移除，因為用不到。
- **部分入口**：隱藏備份頁的不包含項目，以及筆記與文字片段選擇資料夾等入口。

## 建置與安裝

1. 依[簽章設定](docs/tdd.md#簽章設定)準備本機的 `Config/Local.xcconfig`。
2. 依[建置與安裝日常版本](docs/tdd.md#7-建置與安裝日常版本)建置、備份並安裝。

> [!WARNING]
> 第一次啟動時會複製 Tinycast 的設定與資料，安裝前先備份。API key 要重新輸入，隱私權限要重新授予。
> 兩個 app 不要同時執行，否則會搶用快速鍵。

## 開發文件

- [AGENTS.md](AGENTS.md)：開發規則與設計約束
- [docs/tdd.md](docs/tdd.md)：測試、驗證與安裝
- [docs/task.md](docs/task.md)：還沒開始的 task
- [docs/README.md](docs/README.md)：架構、設計系統與各功能的參考文件（英文，從上游接手）

## 授權

Bellpull 修改自 [abue-ammar](https://github.com/abue-ammar) 開發的 Tinycast（© 2026 Abue Ammar），沿用 [AGPL-3.0](LICENSE) 授權。第三方素材與程式碼的授權見 [NOTICE.md](NOTICE.md)。內建的 Raycast 延伸功能各有自己的授權，見 [RaycastExtensions/](RaycastExtensions/) 中各延伸功能的 `LICENSE` 與[作者標示](RaycastExtensions/README.md)。
