# 檔案搜尋的預設忽略規則：設計

狀態：已實作（2026-12-30）。

## 要解決的問題

Rust 等開發工具的資料夾有大量不需要搜尋的檔案，要自己加忽略規則；沒有同步設定的 Mac 每台都要加一次。

## 和上游文件的差異

上游的 [file-search.md](../../features/file-search.md#scopes-and-ignore-patterns) 不修改。fork 的 `FileSearchIgnoreList.defaults` 在最後多出以下規則，其他行為相同：

| 規則 | 略過的內容 |
|---|---|
| `~/.cargo`、`~/.rustup` | Rust 的套件與工具鏈。專案的 `target` 上游已列入 |
| `~/.orbstack` | OrbStack 的資料 |
| `.gradle` | 家目錄與各專案的 Gradle 快取 |
| `.t3` | T3 Code 的資料，其中的 worktree 是原始碼的副本 |

## 行為規則

- **R1**：規則不寫入偏好設定，更新 app 後就生效，並重建一次索引。使用者可以逐條移除，「還原預設值」會加回來。
- **R3**：這些規則只在開啟「包含隱藏檔案」時影響結果。原因：名稱都以 `.` 開頭，關閉時本來就會當成隱藏檔案略過。
- **R2**：使用者之前自己加過相同的規則時，清單只列一次，不需要遷移或清理。

## 不做

- **`~/Library/Application Support/Kiri`**：上游已預設略過整個 `~/Library/Application Support`。
- **由 Tinycast 管理 Spotlight 的除外清單**：Tinycast 有自己的索引，不使用 Spotlight；而且只能透過 Apple 未公開的介面修改。

## 驗收範例

測試在 `FileSearchToolchainIgnoreTests`，只檢查忽略規則本身，不含隱藏檔案的判斷（R3）。

| 編號 | 情境 | 預期 |
|---|---|---|
| E1 | 家目錄的 `.cargo`、`.rustup`、`.orbstack` | 略過 |
| E2 | 家目錄或專案中的 `.gradle`、`.t3` | 略過 |
| E3 | 專案中的 `.cargo` 資料夾與 `build.gradle` 檔案 | 不略過 |
| E4 | 使用者已加過這 5 條與 `~/Library/Preferences` | 5 條各列一次，`~/Library/Preferences` 保留在最後 |
