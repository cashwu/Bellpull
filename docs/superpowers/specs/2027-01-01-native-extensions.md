# 原生延伸功能

[開發進度](../plans/2027-01-01-native-extensions.md) · [術語](glossary.md)

## Hello World

只供開發者試用信任的本機執行檔。從專案根目錄在 fish 執行以下指令，先關閉已開啟的 Bellpull Dev。

```fish
swift build --product BellpullHello
xcodebuild build -project Bellpull.xcodeproj -scheme Bellpull -configuration Debug -destination 'platform=macOS,arch=arm64' -derivedDataPath build/DerivedData -quiet
env BELLPULL_HELLO_EXECUTABLE="$PWD/.build/debug/BellpullHello" "build/DerivedData/Build/Products/Debug/Bellpull Dev.app/Contents/MacOS/Bellpull Dev"
```

- R1 只有 Debug 的啟動器在環境變數指定絕對路徑、搜尋文字為 `hello world` 時顯示範例。按 Return 才執行，不經 shell 或 `ProcessRole`，不繼承 Bellpull 的環境變數。這是開發者指定的本機程式，沒有沙盒隔離。沒有掃描、安裝、持久化或授權入口。
- R2 從本機 Tinycast `v0.23.0`（`9c27be6a`）的 `Tinycast/Features/Extensions/` 取用 `Model/Protocol/` 的 TinycastProtocol v1.0.0 與 `Service/ExtensionSession.swift` 的啟動、版本與停止邏輯，按範例裁減。© 2026 Abue Ammar，沿用 [AGPL-3.0](../../../LICENSE)。不修改產生檔，不依賴私有 SDK。
- R3 BellpullKit 透過標準輸入與輸出傳送 API 1.0 的 start、render、event 和 stop。使用 PipeFraming 的四位元組小端序長度與 JSON，每幀最多 8 MiB。只顯示 detail 純文字和單一動作。動作標題由範例依語言提供。動作帶回畫面版本，等待回覆時不重送；舊版本不能蓋過新畫面。
- R4 改變查詢、切換模式或隱藏面板就停止，500 毫秒後仍在執行則強制結束。正常退出 app 時立即終止執行中及等待停止的子程序。啟動失敗或異常退出顯示錯誤，允許重試。維持 [舊資料處理](../../migrations.md#native-extension-leftovers)、Raycast 指令與深層連結。正式版簽章、打包及其他整合入口另做。

## 驗收範例

- E1 指定範例並輸入 `hello world`，第一次 Return 顯示「哈囉，世界！」，再按一次顯示「哈囉，Bellpull！」。英文分別為 Hello, World! 和 Hello, Bellpull!。
- E2 離開後子程序結束。舊程序的遲到回覆不能改動新畫面。
- E3 指定執行後立即失敗的程式，顯示錯誤後仍可回到一般搜尋。
- E4 未指定、相對路徑或 Release 版不開啟範例。既有 Raycast 行為、舊資料處理不變。
