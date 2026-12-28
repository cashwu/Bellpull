# 從啟動器呼叫聊天預設組合：task 文件

設計、規則與驗收範例見[設計文件](../specs/2026-12-28-chat-preset-launcher.md)，術語見 [glossary.md](../specs/glossary.md)。每個 task 完成時要符合[完成條件](../../tdd.md#6-完成條件)。編號與欄位規則見 [docs/task.md](../../task.md#規則)。

來源（全部 task 相同）：使用者要求把 Sift 的主要功能逐步移入 Tinycast，先做從啟動器呼叫 preset（2026-12-28）。另有來源的寫在該 task。

順序：AI-T9 → AI-T1 → AI-T2、AI-T3（互不依賴）→ AI-T4。AI-T9 可以單獨安裝到日常版本；開始 AI-T1 之後，要等 AI-T1 到 AI-T3 都完成才安裝（R20）。

- [ ] **AI-T9** 把聊天預設組合獨立成設定的一頁
  - 狀態：可開工；必要
  - 目的：在設定側邊欄直接打開聊天預設組合，不用在 AI 頁往下捲
  - 來源：使用者會經常用到 preset，要求獨立成一頁（2026-12-28）
  - 範圍：
    - [ ] `SettingsTab.chatPresets` 與新的設定頁，從 AI 頁移除該區段（R21）
    - [ ] AI 關閉時的說明與前往 AI 頁的按鈕（R22）
    - [ ] AI 聊天視窗的兩個入口與設定搜尋改到新頁面（R21）
    - [ ] 新字串與繁中翻譯
  - 不含：別名欄與開啟位置（AI-T2）；AI 頁的其他區段
  - 介面變更：`SettingsTab`、`SettingsAnchor`，以及標示 AI-T9 的消費者
  - 依賴：無
  - 驗收：E21、E22
  - 驗證層級：
    - 單元測試：新增「管理預設組合…」與設定搜尋指向新頁面、AI 頁沒有該項目的案例；既有的設定頁、深層連結與設定搜尋測試會逐一檢查所有頁面
    - end-to-end（新增）：正向 E21，負向 E22。在暫存家目錄放入 `chat-presets.json`，不連外部網路。執行會操作桌面並搶走焦點，由 Claude 執行，每次執行前先取得使用者同意
    - 完整驗證當迴歸

- [ ] **AI-T1** 在啟動器以名稱或別名呼叫 preset，打開 AI 聊天視窗
  - 狀態：可開工，AI-T9 完成後；必要
  - 目的：輸入 preset 的名稱或別名，按 ↵ 就打開套用它的空白對話
  - 範圍：
    - [ ] `AppEntry.Kind.chatPreset`、`AppIndex.setChatPresets` 與兩處區段順序（R1、R3）
    - [ ] `ChatPresetStore.onChange` 與啟動器項目的更新（R1、R2）
    - [ ] `ChatPresetCoordinator` 與在 `AppCore` 的接線，`AIChatSurfacesState.startWindowChat(from:)`（R6、R7、R13、R14）
    - [ ] `AISettingsStore.effectiveModel(for:)`；還沒有預設模型時先呼叫 `resolveDefaultModel()` 再判斷（R13、R14）
    - [ ] 呼叫後游標一定在視窗的輸入區（R8）
    - [ ] 刪除改由主程式執行並清理別名、喜好項目與學習排序（R5）
    - [ ] 新字串與繁中翻譯
    - [ ] [別名的設計](../specs/2026-12-26-alias-action.md) R1 列出的項目加上聊天預設組合
  - 不含：開啟位置、快速 AI、設定頁的別名欄、同步別名、快捷鍵。動作選單的「新增別名…」不用修改就能使用（R4）
  - 介面變更：設計「介面變更」中 `ChatPreset` 的 entry ID、`ChatPresetStore.onChange`、`ChatPresetCoordinator`（開啟位置先固定為視窗）、`AppEntry`、`AppIndex`、`AISettingsStore`、`AIChatCoordinator`、`AIChatSurfacesState.startWindowChat(from:)`、`SettingsAction`，以及標示 AI-T1 的消費者
  - 依賴：AI-T9。兩者都會改到 `ChatPresetsSection`，先搬移再改刪除的做法，可以避免重複修改
  - 驗收：E1–E9
  - 驗證層級：
    - 單元測試（新增）：E2–E9 的狀態與判斷，以 `ChatPresetCoordinator` 與 `AIChatSurfacesState` 為對象；E8、E9 使用真的 `AISettingsStore`，不替換模型的判斷
    - end-to-end（新增）：正向 E1、E7 的焦點，負向 E2 的「AI 關閉時沒有這個項目」。在暫存家目錄放入 `chat-presets.json`，模型用指向本機位址的 API 連線（不需要 API key，畫面顯示的是這個模型，不是 Claude Sonnet）；不送出訊息，不連外部網路。執行會操作桌面並搶走焦點，由 Claude 執行，每次執行前先取得使用者同意
    - 完整驗證當迴歸
- [ ] **AI-T2** 每個 preset 選擇開啟位置，並在設定頁編輯別名
  - 狀態：可開工，AI-T1 完成後；必要
  - 目的：短問答的 preset 直接在啟動器面板回答；建立 preset 後能順手填別名
  - 範圍：
    - [ ] `ChatPreset.opensIn` 與編輯畫面的「開啟位置」（R15–R17）
    - [ ] `ChatPresetCoordinator` 依開啟位置選擇，`AIChatSurfacesState.startQuickAIChat(from:)`（R7、R9）
    - [ ] 快速 AI 顯示 preset 名稱、移除沒有用到的 preset、⌘J 帶到視窗（R10–R12）
    - [ ] 「聊天預設組合」頁每一列加上別名欄（R4）
    - [ ] 設定搜尋的項目、新字串與繁中翻譯
  - 不含：在快速 AI 挑選 preset、拖入檔案
  - 介面變更：`ChatPreset.Surface`、`opensIn`、`QuickAICoordinator`、`AIScreen`、`AIChatSurfacesState` 的其餘項目，以及標示 AI-T2 的消費者
  - 依賴：AI-T1
  - 驗收：E10–E14、E18–E20
  - 驗證層級：
    - 單元測試（新增）：E11–E14、E18、E20 與 E10 的狀態；E19 以兩個共用偏好設定的 store 確認
    - end-to-end（新增）：正向 E10（到送出之前），負向 E11 的「重新打開後沒有 preset」。執行條件同 AI-T1
    - 完整驗證當迴歸
- [ ] **AI-T3** preset 的別名透過資料夾同步
  - 狀態：可開工，AI-T1 完成後；必要
  - 目的：在一台 Mac 設定的別名，其他 Mac 也能用
  - 範圍：
    - [ ] `FolderSyncMac` 的 preset store 依 AI 開關讀取，再寫 E16 的失敗測試，確認現有規則會讓舊別名蓋掉新的
    - [ ] `FolderSyncOwners` 認得 preset，以及「暫時不在」的處理（R18、R19）
    - [ ] 同步刪除 preset 時清除別名（R18）
    - [ ] 更新[資料夾同步的設計](../specs/2026-12-24-folder-sync.md)（來源表格的別名列、「AI 指令沒有個別的快捷鍵或別名」與 R8），以及[偏好設定同步的設計](../specs/2026-12-26-folder-sync-settings.md) R28（「重新出現」只適用於 app 與系統設定面板）與介面表格的 `FolderSyncSession`、`FolderSyncOwners`
  - 不含：開啟位置的同步，它隨 AI-T2 自動包含
  - 介面變更：`FolderSyncOwners`，以及標示 AI-T3 的消費者
  - 依賴：AI-T1
  - 驗收：E15–E17
  - 驗證層級：
    - 單元測試（新增）：E15–E17，以 `FolderSyncMac` 模擬兩台 Mac，讀寫暫存資料夾中的真實檔案，涵蓋正向 E15 與負向 E17。它就是這個 repo 最接近真實同步的自動化層，end-to-end 測試只能啟動一個 app
    - 完整驗證當迴歸
- [ ] **AI-T4** 在繁中介面實機確認
  - 狀態：可開工，AI-T1 到 AI-T3 與 AI-T9 完成後；必要
  - 目的：確認自動測試到不了的焦點、拖曳與外觀
  - 範圍：
    - [ ] Claude 取得使用者同意後，在 `Tinycast Dev`（介面繁中）操作 E1、E6、E10、E12、E19、E21、E22
    - [ ] 視窗在背景、在另一個桌面空間，或焦點在側邊欄時呼叫 preset，直接打字會進入輸入區（R8）
    - [ ] 呼叫後把一個檔案拖進視窗，並送出一則訊息，確認回答依照 preset 的 prompt。使用使用者已登入的 Claude，會用到少量額度
    - [ ] 結果記在本文件
  - 介面變更：無
  - 依賴：AI-T1、AI-T2、AI-T3、AI-T9
  - 驗收：上列操作的實際結果符合預期
  - 驗證層級：實機。end-to-end 測試固定以英文啟動，也不送出訊息
