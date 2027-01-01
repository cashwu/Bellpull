# 選擇音訊裝置

## 系統動作

「選擇音訊輸出裝置」與「選擇音訊輸入裝置」分別開啟 macOS 預設輸出與輸入的選擇清單。沿用系統動作的啟動器、設定與全域快捷鍵。每個方向一個固定指令，不為個別裝置建立指令。

## 驗收範例

- E1：在啟動器找到兩個指令，可分別綁定快捷鍵。開啟清單時標出該方向目前的裝置。
- E2：選擇耳機作為輸出時只設定預設輸出，選擇麥克風時只設定預設輸入。取消不寫入。
- E3：清單只列該方向能設為預設的在線裝置。開啟時記下見過的藍牙（含 BLE）裝置，按方向以 UID 保存名稱。重開 Bellpull 後，離線藍牙裝置在清單末端標示「未連線」，無法選取。有線和 USB 裝置拔除後不列出。
- E4：由使用者在 macOS 連線，再開清單即可選用，同一 UID 更新名稱且不重複。選取時若裝置已消失，提示並重新載入，不能改選其他裝置。
- E5：沒有任何裝置時提示。只有離線裝置時仍可查看和取消。寫入失敗或無法確認變更時回報失敗。

## 界線與介面

兩個系統動作的 ID 為 `select-audio-output`、`select-audio-input`。由 SystemActionCoordinator 經 AppCore 與 DialogController 顯示可用方向鍵操作的清單，SystemActionRunner 在主執行緒外讀寫 CoreAudio。只改指定方向，不另設定系統提示音輸出。

藍牙紀錄存在本機 app 的 UserDefaults（`audioDevices.bluetooth.output`、`audioDevices.bluetooth.input`），不進備份或資料夾同步。不掃描已配對清單、不主動連線、不監聽背景變化。
