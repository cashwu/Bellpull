# 在對話附加字幕檔：設計

狀態：使用者已確認範圍（2026-12-30）。task 見 [2026-12-30-chat-subtitles.md](../plans/archive/2026-12-30-chat-subtitles.md)，術語見 [glossary.md](glossary.md)。

本文的「preset」指介面上的「聊天預設組合」（`ChatPreset`），「呼叫」的內容見[從啟動器呼叫](2026-12-28-chat-preset-launcher.md)。

## 要解決的問題

使用者常用 preset 摘要影片，但對話不接受 `.srt`。改名成 `.txt` 後，較長的字幕又會超過文字附件的 32 KB 上限，而且約一半內容是序號與時間碼。

例子：在 Finder 對 `talk.srt` 按右鍵，選「送到 Tinycast」，就出現已套用「影片摘要」、附上字幕的對話，按 ↵ 送出。

成功條件：`.srt` 與 `.vtt` 可以附加到對話，送給模型的只有字幕文字；從 Finder 也能送出。

## 使用者的決定（2026-12-30）

- Tinycast 只提供讀取字幕的能力，摘要的 prompt 由使用者自己的 preset 決定，不內建 preset。
- 支援 `.srt` 與 `.vtt`。
- 送出前移除序號與時間碼。
- 字幕的上限是 256 KB，以原始檔案大小計算；其他文字檔維持 32 KB。
- 追問時和其他附件一樣重送，見[設計](2026-12-30-chat-earlier-attachments.md)。
- 提供 Finder 右鍵選單，套用設定中指定的一個 preset，只附上檔案，不自動送出。

## 不做

- **背景摘要**：不打開對話就在背景送出並以通知回報。需要時另開 task。
- **UTF-8 以外的編碼**：Big5 或 UTF-16 的字幕和其他文字檔一樣拒絕並說明。原因：猜錯編碼會送出亂碼，使用者的字幕檔都是 UTF-8。
- **移除格式標記**：`<i>`、`<font>` 與說話者 `<v 名字>` 保留，只移除時間相關的標記（R3）。原因：角括號內可能是對白，說話者對摘要有用。
- **合併重複的字幕**：YouTube 自動字幕的 `.vtt` 會讓同一句出現多次，照原樣送出。原因：真的重複的對白會被誤刪。

## 和其他文件的差異

| 文件 | 描述 | 改為 |
|---|---|---|
| 上游 [ai.md](../../features/ai.md) | 文字附件的上限一律是 `maxInlinedTextBytes` | 字幕是 `maxSubtitleBytes`。上游文件不修改 |
| 上游 [settings-file.md](../../features/settings-file.md) | `settings.json` 的鍵 | 多了 `ai.subtitlePreset`。上游文件不修改 |

## 行為規則

- **R1 附加**：接受 `.srt` 與 `.vtt`（不分大小寫）。AI 聊天視窗可以拖入、貼上與選擇檔案，快速 AI 只能貼上，和其他附件相同。顯示與其他行為和文字附件一樣。
- **R2 上限**：原始檔案不超過 256 KB。超過時拒絕並顯示 256 KB 的上限，不截斷。
- **R3 移除的內容**：在讀取檔案時處理，對話只保存處理後的文字。
  - 兩種格式：時間碼那一行、空白行、開頭的 BOM。
  - `.srt`：緊接在時間碼上一行的純數字序號。對白中的數字保留。
  - `.vtt`：`WEBVTT` 檔頭、`NOTE`、`STYLE` 與 `REGION` 區塊、時間碼上一行的識別名稱，以及字幕中逐字的時間標記 `<00:00:01.000>` 與 `<c>` 標記。
    - 只有完全空的行才結束一個區塊；只含空白的行屬於字幕，後面的文字保留。
    - 識別名稱前面沒有空白行時，只移除純數字的名稱。原因：文字名稱這時和對白分不出來。
- **R4 不是預期的內容**：找不到任何時間碼時照原樣附加。原因：可能只是副檔名不同的純文字，不應該猜測後刪除。空檔案，以及有時間碼但沒有任何文字的檔案，都拒絕並說明。
- **R5 指定 preset**：設定的「聊天預設組合」頁有「從 Finder 送出字幕」，選一個 preset 或「無」，預設是「無」。AI 關閉時不能修改。
- **R6 Finder 右鍵**：選取的檔案都是字幕時，右鍵選單出現「送到 Tinycast」（開發版是「送到 Tinycast Dev」）。按下後呼叫 R5 指定的 preset，把選取的檔案附加到那個對話，不送出訊息。
  - 開啟位置、換掉目前的對話與沿用空白對話的規則，都和從啟動器呼叫相同；空白對話中已附加的檔案會保留。
  - 指定「無」、preset 已刪除或讀不到時，在 AI 聊天視窗打開沒有套用 preset 的空白對話並附上檔案。
  - preset 只能用裝置端模型時，照呼叫的規則提示改用其他模型，不附加檔案。
  - AI 關閉時只顯示「Tinycast AI 已關閉」。
  - Tinycast 沒有執行時由 macOS 啟動它，啟動完成後才處理。
- **R7 保存的位置**：指定的 preset 寫進 `settings.json`，因此也透過資料夾同步到其他 Mac；不放進備份。原因：preset 本身會同步而且 ID 相同，各台不用重新指定；備份不含 preset，單獨還原沒有對象。刪除 preset 不清除這個值，它會當成「無」。

## 介面變更

| 模組 | 變更 |
|---|---|
| `SubtitleText` | 新增。`text(from:fileName:)` 移除序號與時間碼（R3、R4），是純函式 |
| `AIAttachmentPolicy` | 接受 `srt` 與 `vtt`；新增 `isSubtitle(fileName:)` 與 `maxTextBytes(forFileName:)` |
| `AIAttachmentBudget` | 新增 `maxSubtitleBytes`，256 KB |
| `ChatAttachmentRefusal` | `textTooLong` 帶上限（bytes）；新增 `emptySubtitle` |
| `AISettingsStore`、`AppSettingsKey`、`SettingsFileKey` | 新增 `subtitlePresetID`、`aiSubtitlePreset`、`ai.subtitlePreset` |
| `ChatPresetCoordinator` | 新增 `startSubtitleChat(files:)`；`init` 多了 `attach` |
| `SubtitleService` | 新增。接收 Finder 的服務要求，app 啟動完成前先保留 |
| `Info.plist` | 新增 `NSServices` 與 `.srt` 的 `UTImportedTypeDeclarations` |
| `ServicesMenu.xcstrings` | 新增，右鍵選單的翻譯 |

受影響的消費者：`ChatAttachmentReader`、`SettingsBackupCoverage`、`SyncSettingScope`、`SettingsFileSchema`、`AppSettings` 的 exhaustive switch、`Package.swift` 的資源清單、`Scripts/check-localizations.js` 的 catalog 清單。`settings.json` 的舊檔沒有新的鍵，舊版會忽略它，不需要遷移。

`.srt` 的類型：macOS 沒有內建，由已安裝的 app 宣告。同一個副檔名有多個宣告時，系統只採用其中一個，所以 `NSSendFileTypes` 除了 Tinycast 的 `com.tinycast.subrip`，也列出 Sift 的 `com.cash.sift.subrip`。其他 app 宣告的類型被採用時，右鍵選單可能不會出現，這時仍可拖入對話。`.vtt` 用系統的 `org.w3.webvtt`。

## 驗收範例

| 編號 | 規則 | 情境 | 預期 |
|---|---|---|---|
| E1 | R1、R3 | 把內容是兩句字幕的 `talk.srt` 附加到對話，輸入「摘要」並送出 | 送給模型的有兩句文字與檔名，沒有序號與 `-->` |
| E2 | R3 | `.srt` 的一句對白是單獨一行 `42`，下一則的序號是 `4` | `42` 保留，`4` 移除 |
| E3 | R3 | CRLF 換行、有 BOM、時間碼後面有位置設定、字幕之間沒有空白行的 `.srt` | 只剩字幕文字 |
| E4 | R3 | 有檔頭、`NOTE`、`STYLE`、識別名稱與逐字時間標記的 `.vtt`，`NOTE` 與識別名稱也出現在兩則字幕之間；另一次字幕中有只含空白的行；另一次序號前面沒有空白行 | 只剩字幕文字，`<v 名字>` 保留；空白行後面的文字保留；序號移除 |
| E5 | R2 | 256 KB 的 `.srt`；多 1 byte 的 `.srt`；33 KB 的 `.txt` | 第一個附加；後兩個拒絕，分別顯示 256 KB 與 32 KB |
| E6 | R4 | 內容是一般文字的 `.srt`；只有序號與時間碼的 `.srt`；空的 `.srt` | 前者照原樣附加，後兩個拒絕並說明沒有文字 |
| E7 | R6 | 指定「影片摘要」，在 Finder 送出 `talk.srt` | 打開套用它的空白對話，附上檔案，沒有送出 |
| E8 | R6 | 指定「無」；另一次指定的 preset 已刪除 | 都在視窗打開沒有套用 preset 的對話並附上檔案 |
| E9 | R6 | 目前的對話已有訊息時送出；另一次是空白對話已附加一個檔案 | 前者是新對話，原本的對話不變；後者兩個檔案都在 |
| E10 | R6 | AI 關閉時送出；另一次 preset 只能用裝置端模型 | 前者顯示 AI 已關閉，後者提示改用其他模型；都沒有附加檔案 |
| E11 | R6 | 啟動完成前收到要求 | 啟動完成後處理一次 |
| E12 | R5、R7 | 在設定選「影片摘要」 | 主程式立即使用；`settings.json` 與資料夾同步包含它，備份不含 |
| E13 | R6 | 在 Finder 選 `.srt`、`.vtt`、兩者一起，以及 `.txt` | 前三個有「送到 Tinycast」，`.txt` 沒有 |
