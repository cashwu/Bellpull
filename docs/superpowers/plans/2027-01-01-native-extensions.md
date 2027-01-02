# 原生延伸功能

[設計與驗收範例 E1～E21](../specs/2027-01-01-native-extensions.md) · [其餘待辦](../../task.md#原生延伸功能)

- [x] **NE-T1** 用 BellpullKit 在 Bellpull Dev 執行 Hello World
  - 狀態：完成；必要
  - 來源：使用者希望從公開協定獨立開發 SDK（2027-01-01）與 [BP-T8](archive/2026-12-31-rename-to-bellpull.md)
  - 目的：開發者能用 Swift 寫一個本機延伸功能，在啟動器看到結果並操作
  - 範圍：
    - 從本機 `v0.23.0` 取用 TinycastProtocol v1.0.0（API 1.0）與範例需要的執行端程式碼，記錄來源、保留授權與版權聲明，不合併上游
    - 依公開協定建立 `BellpullKit` Swift Package 和 Hello World 範例。延伸功能以獨立程序執行，不使用 `ProcessRole`，透過標準輸入與輸出傳送 JSON，由主程式繪製畫面
    - 只在 Debug 版載入開發者明確指定的本機範例，保留[舊資料處理規則](../../migrations.md#native-extension-leftovers)
  - 依賴：無
  - 驗收：範例可建置，啟動器顯示問候文字，執行動作後文字更新。離開後子程序結束，子程序異常退出時啟動器仍可用。Release 版不載入開發範例，Raycast 指令與既有深層連結仍可用

### 桌面驗收（2027-01-01）

使用者逐次同意執行，Codex 在本機 macOS arm64 以 [HelloWorldTests](../../tdd.md#原生延伸功能範例) 操作隔離的 Bellpull Dev E2E。精簡、展開兩種版面在接入前均找不到入口。接入後兩種版面都能按 Return 啟動並更新問候，執行立即退出的程式時顯示錯誤，按 Escape 後搜尋欄能接受新的輸入。

加入繁中測試後，第一次使用方法名稱篩選未選到測試，不計入驗收。改用整組測試，暫時改錯繁中第二句時，兩種版面都在該句失敗。還原並重建後，英文、繁中與異常退出共 6 個案例全數通過。

補驗搜尋結果時，暫時讓測試版不顯示 `1+2` 的計算結果，兩種版面都在檢查 `3` 時失敗。還原後 6 個案例全數通過，確認範例異常退出後仍能取得搜尋結果。

正常結束 app 的驗收使用會回報 PID 且忽略停止訊息的測試程序。暫時移除 AppCore 的清理呼叫後，精簡與展開版面都偵測到 app 結束後子程序仍存活。還原後有一次與其他桌面測試重疊，搜尋欄多收到一個字元，該次不計入驗收。單獨執行時兩種版面都確認子程序已退出，合計 8 個案例全數通過。

## 日常版本

- [x] **NE-T2** 建置、打包並在日常版本執行原生延伸功能
  - 狀態：完成；必要
  - 來源：使用者確認的本機套件信任與更新規則
  - 目的：開發者可重複打包，使用者可在日常版本執行受信任的本機延伸功能
  - 範圍：建置與簽章腳本、設定頁安裝和更新、核准和撤銷、啟動器執行與兩個程序同步。維持單一文字畫面和動作，不做線上安裝、自動更新或商店
  - 依賴：NE-T1
  - 驗收：E5～E7、Release 建置與驗章、隔離桌面測試核對未核准及已核准套件

### NE-T2 驗收（2027-01-02）

完整單元測試 4,202 項通過，無略過。Release 建置、驗章及同識別碼的正常、臨時簽章與竄改套件檢查通過。對同一有效套件指定不同 Team ID 的驗章條件時遭拒，未使用另一團隊的憑證。

隔離桌面測試在精簡與展開版面均通過。NativePackageTests 預置未核准套件，透過設定頁核准、執行、更新問候及撤銷，並在核准前和撤銷後確認沒有啟動子程序。HelloWorldTests 回歸 8 個案例通過。安裝和更新另以隔離目錄測試，未操作檔案選擇器或安裝日常版本。

## 內建 UUID Generator

- [x] **NE-T4** 將 UUID Generator 的 9 個指令移到 BellpullKit
  - 狀態：完成；必要
  - 來源：[內建延伸功能原生化](../../task.md#內建延伸功能原生化與移除-javascriptcore-extension-runtime)與 [UUID Generator 指令清單](../../../RaycastExtensions/uuid-generator/source/package.json)
  - 目的：使用者能直接產生、轉換識別碼並查閱既有紀錄
  - 範圍：UUID v4、v5、v7、ULID、TypeID 產生、解析與組裝、UUID 格式轉換及歷史紀錄。保留批次數量、大小寫、命名空間、編碼及複製或貼上偏好
  - 依賴：NE-T2
  - 驗收：通過上述連結的共同驗收。以固定輸入核對 v5 和格式轉換，驗證 TypeID 組裝與解析可還原原值、批次數量正確，舊 `uuidHistory` 可查閱與刪除

## 內建 Speedtest

- [x] **NE-T5** 將 Speedtest 的 2 個指令移到 BellpullKit
  - 狀態：完成；必要
  - 來源：[搬移決定與共同驗收](../../task.md#內建延伸功能原生化與移除-javascriptcore-extension-runtime)與 [Speedtest 指令清單](../../../RaycastExtensions/speedtest/source/package.json)、[現有 CLI 下載流程](../../../RaycastExtensions/speedtest/source/src/lib/cli.ts)
  - 目的：使用者能查看即時測速進度、取消測速並查閱歷史結果
  - 範圍：依 R14～R17，隔離假 CLI 驗證測速，正式版實際測速待確認 Ookla 授權後另行開放
  - 依賴：NE-T2
  - 驗收：通過共同驗收。未同意條款或檔案驗證失敗時不執行，取消後程序結束，成功結果只記錄一次，舊紀錄與保留筆數、天數設定仍可用

## 內建 Safari

- [ ] **NE-T6** 將 Safari 的 16 個指令移到 BellpullKit
  - 狀態：進行中；必要
  - 來源：[搬移決定與共同驗收](../../task.md#內建延伸功能原生化與移除-javascriptcore-extension-runtime)與 [Safari 指令清單](../../../RaycastExtensions/safari/source/package.json)
  - 目的：使用者能搜尋 Safari 資料、操作分頁與視窗、管理閱讀列表及複製連結
  - 範圍：本機與 iCloud 分頁、書籤、瀏覽紀錄、整合搜尋、閱讀列表、視窗與分頁操作及複製。涵蓋拼音與模糊搜尋、書籤標籤顏色及選用的 AI 標題整理，分別處理自動化與完全取用磁碟權限
  - 依賴：NE-T2
  - 驗收：通過共同驗收。用隔離資料驗證搜尋與篩選，拒絕權限時說明受限功能，不影響其他指令。分頁切換或關閉後不誤操作其他分頁，未啟用 AI 整理時不傳送標題。自動化驗收使用隔離資料、假 Safari 和假 AI，日常 Safari 由使用者實機確認

- [ ] **NE-T7** 將 Image Modification 的 13 個指令移到 BellpullKit
  - 狀態：進行中；必要
  - 來源：[搬移決定與共同驗收](../../task.md#內建延伸功能原生化與移除-javascriptcore-extension-runtime)與 [Image Modification 指令清單](../../../RaycastExtensions/sips/source/package.json)、[既有轉檔驗收紀錄](archive/2026-12-27-bundled-raycast-extensions.md)
  - 目的：使用者能從 Finder 或剪貼簿批次處理圖片，保留預覽、格式選項與輸出方式
  - 範圍：依 R22～R25 支援靜態圖片，使用合成資料與隔離輸出驗收。日常 Finder、剪貼簿與預覽程式由使用者確認
  - 依賴：NE-T2
  - 驗收：通過共同驗收。逐項驗證水平與垂直翻轉、旋轉、轉檔、調整尺寸、縮放、補邊、濾鏡、最佳化、建立圖片、清除 EXIF、去背與移除透明度。驗證 HEIC 轉 WebP 的處理結果，批次失敗或取消不得損毀原檔
