# Claude 路線的網頁搜尋：設計

狀態：使用者已確認範圍（2026-12-30），已實作並實機確認。task 見 [2026-12-30-claude-web-search.md](../plans/archive/2026-12-30-claude-web-search.md)，術語見 [glossary.md](glossary.md)。

## 要解決的問題

用 Claude 訂閱的模型聊天時不能查最新資料：Tinycast 執行 `claude -p` 時關閉所有內建工具。Codex 與部分 API 路線已經可以搜尋。

成功條件：開啟網頁搜尋後，Claude 指令的模型能自己搜尋再回答，對話中看得到搜尋了什麼；它仍然不能讀檔、執行指令或使用其他內建工具。

## 不做

- **`WebFetch`（讀取指定網址的全文）**：使用者決定只開放搜尋。它會從這台 Mac 連到模型選的網址，可能連到內網，或把對話內容帶進網址。貼上網址的摘要見 [AI-T6](../../task.md)。
- **Claude 專用的開關**：沿用現有的「網頁搜尋」（`aiWebSearch`），所有路線共用。原本就開著的人，換到 Claude 模型時也會搜尋。
- **每次搜尋前詢問**：開關就是同意，和其他路線相同。

## 和上游文件的差異

上游文件不修改，以下以本文件為準：

| 上游文件 | 上游的描述 | fork |
|---|---|---|
| [ai.md](../../features/ai.md#web-search-and-attachments) | Claude 指令不提供網頁搜尋 | 提供，使用 CLI 內建的 `WebSearch` |
| [ai.md](../../features/ai.md) | 沒有 MCP 伺服器時，Claude 只執行一輪而且沒有工具；有伺服器時 `--tools ""` 關閉所有內建工具 | 開啟網頁搜尋時兩種情況都只多出 `WebSearch`；關閉時和上游相同 |

## 行為規則

- **R1 何時搜尋**：「網頁搜尋」開著且模型是 Claude 指令時，由模型決定要不要搜尋。關閉時，傳給 `claude` 的參數與指示和原本相同。
- **R2 只開放搜尋**：`--tools WebSearch` 是唯一的內建工具，讀檔、執行指令與 `WebFetch` 都不存在。沒有 MCP 伺服器時另外用 `dontAsk`，沒列出的一律拒絕，並以 `--disallowedTools "mcp__*"` 移除所有 MCP 工具：公司的管理設定會載入自己的伺服器，使用者自己的允許規則也不能讓它們生效。
- **R3 和 MCP 一起使用**：搜尋不詢問；MCP 工具照原本的規則詢問。使用者自己在 Claude 設定中對 `WebSearch` 的 ask 或 deny 規則仍優先，搜尋會被拒絕。
- **R4 輪數**：搜尋與 MCP 工具一起算進「工具呼叫輪數」，沒有 MCP 伺服器時也用這個設定；選「不限」就不設上限。達到上限時，顯示和工具相同的「已在 N 輪工具呼叫後停止。」。
- **R5 顯示**：每次搜尋在回答中依發生的位置顯示一列，包含搜尋的文字，和 Codex 相同。同時進行的搜尋，等最後一個有結果才一起顯示為完成。搜尋失敗不另外標示。
- **R6 來源**：給模型的搜尋指示和 Codex 共用同一份，要求以媒體或網站名稱作為連結文字。
- **R7 用量**：「In context」、輸入與輸出 token 是最後一輪的，因為每一輪都會重送前面的內容，加總會高估；費用是整則回答的。多輪時沒有最後一輪的思考 token，所以不顯示。視窗大小取自對話的模型：以 `claude` 開始時回報的名稱對應用量，不受哪個模型執行搜尋影響；對應不到時和上游一樣，取讀了最多 token 的模型。使用 MCP 工具的多輪回答也一樣。

## 介面變更

| 模組 | 變更 |
|---|---|
| `ClaudeWebSearch`（新增，Model） | 工具名稱、啟動參數、安全指示與辨認搜尋的呼叫 |
| `InstalledAIStreamDecoder.decode` | 新增 `searchesWeb`（預設 `false`）與 `chatModel`（預設 `nil`） |
| `InstalledAIStreamDecoder` 的 Claude 用量 | 多輪時改用最後一輪（R7） |
| `InstalledAIStreamFrame` | 新增 `searchIDs`：這一行開始的搜尋；`chatModel`：對話的模型名稱 |
| `InstalledCLIProvider`、`InstalledAIManager.provider` | 新增 `toolRounds`（預設 25，和設定的預設相同）；`AIProviderFactory` 傳入設定值 |
| `CodexTurnRunner.webSearchInstructions` | 不再是 `private`，讓 Claude 共用 |
| `AIModelCapabilities.claudeCommand` | `webSearch` 改為 `true` |
| `AISettingsView` | 「網頁搜尋」的說明列出所有支援的路線 |

## 對 CLI 的實測

2026-12-30 以 `claude` 2.1.358 與 Haiku 執行 6 次，CLI 更新後行為可能改變：

- 只給 `WebSearch` 時，模型可用的工具清單只有它；要求讀檔、執行指令與打開網址都做不到。
- 和 MCP 伺服器並用時，只有 MCP 工具送出詢問。
- `--disallowedTools "mcp__*"` 會移除 MCP 工具，即使設定中有允許它的規則。
- `--max-turns` 用完時的結果是 `error_max_turns`，和 MCP 相同。

## 驗收範例

- **E1**：搜尋開著、沒有 MCP 伺服器。`claude` 收到 `--tools WebSearch`、`--allowedTools WebSearch`、`dontAsk` 與 `--disallowedTools "mcp__*"`。
- **E2**：搜尋關閉。`--tools` 是空的，也沒有 `--allowedTools`；沒有 MCP 伺服器時仍是 `--disallowedTools "*"` 與一輪。
- **E3**：搜尋開著，並啟用 MCP 伺服器 Files。`WebSearch` 已允許，Files 的工具仍在詢問規則中。
- **E4**：「工具呼叫輪數」是 50、沒有 MCP 伺服器，`--max-turns` 是 50；「不限」時沒有這個參數。
- **E5**：上限 25 輪用完，回答失敗，並顯示「已在 25 輪工具呼叫後停止。」。
- **E6**：問 Swift 的最新版本。回答前出現一列搜尋，內容是模型送出的搜尋文字，答案出現前顯示為完成。
- **E7**：模型同時搜尋「one」與「two」。兩列都顯示搜尋中，第二個有結果後才一起完成。
- **E8**：模型同時呼叫 Files 的 `read` 與搜尋。兩者各有自己的列，`read` 的結果不會讓搜尋提前完成。
- **E9**：選 Claude 指令的模型時，輸入區的 + 選單有「網頁搜尋」。
- **E10**：E6 的回答有兩輪，加總是 9,124 個 token，最後一輪是 5,361 個。「In context」顯示 5,361，費用仍是整則回答的。
- **E11**：對話模型的視窗是 1,000,000，同一則回答用到的另一個模型是 200,000。不論哪一個執行搜尋、讀了比較多 token，視窗都顯示 1,000,000。
