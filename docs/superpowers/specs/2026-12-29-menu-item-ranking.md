# 常用的選單列項目排前面：設計

狀態：使用者已確認範圍，已實作（2026-12-29）；E18 已由使用者手動確認（2026-12-30），end-to-end 測試沒有通過過。task 見 [2026-12-29-menu-item-ranking.md](../plans/archive/2026-12-29-menu-item-ranking.md)，術語見 [glossary.md](glossary.md)。

## 要解決的問題

「搜尋選單列項目」每次都從頭排序，常用的選單指令也要打到夠多字才會排到前面。

成功條件：執行過的項目，下次打開不用打字，或只打一兩個字就在前面。

## 不做

- **跨 app 共用紀錄**：同名的選單項目在不同 app 是不同的指令。
- **同步到其他 Mac**：和啟動器的排序紀錄一樣，只留在這台 Mac，只能透過備份帶走。不寫入 `settings.json`，也不經過資料夾同步。
- **調整常用項目的數量或關閉學習的設定**：先用固定的規則。
- **排除 app 時刪除它的紀錄**：排除後不再讀取、顯示或新增紀錄；已有的紀錄不再使用後會自己淡出（只用過一次約兩個月，用得越多越久），也可以全部重設。

## 和上游文件的差異

上游的 [menu-search.md](../../features/menu-search.md) 不修改，以下以本文件為準：

- 它寫明沒有 frecency，也不學習；fork 依使用紀錄排序。
- 它寫明區段就是選單的順序，不重新分組；fork 在最上面多一個「常用」區段。
- 它的畫面沒有動作選單；fork 在有紀錄的項目上提供。

## 行為規則

- **R1 記錄**：從清單執行選單項目，而且成功按下後，才記錄一次使用與當時的搜尋文字。沒有輸入文字時只記錄使用。計分與淡出方式和啟動器相同（[launcher.md](../../features/launcher.md#learned-ranking)），但存在另一個檔案，兩邊互不影響。
- **R2 依 app 分開**：以 bundle ID 區分。沒有 bundle ID 的 app 不記錄。
- **R3 辨識同一項**：在同一個上層選單中，有快速鍵的項目以快速鍵辨識，沒有的以標題辨識。所以「還原輸入」變成「還原貼上」仍是同一項。同一個上層選單有兩個項目使用相同的快速鍵時，這些項目改以標題辨識；目前停用或隱藏的項目也算在內，所以認法不會隨著啟用狀態改變。
- **R4 常用區段**：沒有輸入文字時，最上面的「常用」區段列出最多 5 個有使用紀錄的項目，分數高的在前。這些項目不再列在原本的選單區段。沒有紀錄時不顯示這個區段。區段中的項目顯示完整的上層路徑。
- **R5 搜尋**：有輸入文字時，依序比較：
  1. 輸入超過 3 個字，而且和標題完全相同。字數以輸入的文字計算，中文一個字算一個。
  2. 以前用這段文字選過的，再來是以前用這段文字開頭的文字選過的；同樣符合時，分數高的在前。
  3. 文字符合的種類：完全相同、開頭、字首、中間、間隔符合，以及符合的是標題還是路徑。
  4. 使用紀錄的分數。
  5. 原本的規則。

  紀錄只影響順序：不符合目前文字的項目不會因為有紀錄而出現。沒有任何紀錄時，順序和上游相同。搜尋文字以啟動器的格式保存，中文會轉成拼音，所以同音字視為同一段文字。
- **R6 單項重設**：有紀錄的項目可以按 ⌘K 打開動作選單，有「執行選單項目」與「重設排序」。重設後該項目回到原本的位置，選取跟著它。沒有紀錄的項目和上游一樣沒有動作選單。
- **R7 全部重設**：設定的「導覽」頁有「學習到的排序」與「重設…」，確認後清除所有 app 的選單紀錄，不影響啟動器的排序。沒有紀錄時按鈕停用。設定搜尋找得到它。
- **R8 備份**：併入「啟動器學習紀錄」類別，還原時整份取代。較舊的備份沒有這份紀錄，還原時保留現有的。
- **R9 選取**：執行項目後，在畫面還保留時再次打開，仍選取剛才執行的項目。原因：紀錄會改變順序，只保留位置時，再按 ↵ 會執行別的項目。

## 介面變更

| 模組 | 變更 |
|---|---|
| `MenuItemUsage`（新增，`Features/MenuSearch/Model/`） | 一份選單快照的使用狀況：辨識每個項目的 key、分數與搜尋文字，以及常用的項目 |
| `MenuSearchQuery.rank` | 新增 `usage` 參數 |
| `MenuSearchSession` | 建立時可傳入紀錄；`startWalk` 新增 `appID` 與 `onReady`；新增 `frequentCount`、`visit(of:)`、`hasRanking(_:)`、`resetRanking(of:)`、`index(ofKey:)` |
| `MenuSearchItem`、`MenuSnapshotPolicy` | 新增 `sharesShortcut`：同一個上層選單有其他項目使用相同的快速鍵 |
| `MenuItemActionsMenu`、`MenuSearchReturn`（新增，`UI/`） | 有紀錄的項目的動作選單；再次打開時找回剛才執行的項目 |
| `MenuSearchCoordinator` | 執行成功後記錄；重新打開時恢復選取 |
| `MenuSearchScreen`、`MenuSearchList` | 動作選單、「常用」區段，以及選取移動後捲動到它 |
| `AppCore` | 新增 `menuItemRanking`：第二個 `LauncherRankingStore`，檔案是 `menu-item-ranking.json` |
| `SharedDomain` | 新增 `menuItemRanking`，因為設定視窗的程序會重設與還原它 |
| `BackupBundle.LearningPart` | 新增 `menuItems`，檔案是 `learning/menuItems.json` |
| `LearningStores`（新增，`Features/Backup/Service/`） | 「啟動器學習紀錄」讀寫的四個 store，讓測試能走實際的備份與還原 |
| `NavigationSettingsView`、`SettingsSearchCatalog` | 全部重設的一列 |

`LauncherRankingStore` 本身不修改。

## 驗收範例

| 編號 | 規則 | 情境 | 預期 |
|---|---|---|---|
| E1 | R4 | TextEdit 執行過「拷貝」兩次、「新增」一次，再打開且不輸入 | 「常用」依序是「拷貝」「新增」；原本的「編輯」「檔案」區段不再列出這兩項 |
| E2 | R4 | 有 6 個項目有紀錄 | 「常用」只有分數最高的 5 個，第 6 個留在原本的選單 |
| E3 | R4、R5 | 沒有任何紀錄 | 沒有「常用」；瀏覽與搜尋的順序和上游相同 |
| E4 | R5 | 輸入 `ex` 選過「Export as PDF」，另有「Exit」；輸入 `e` | 「Export as PDF」在前。沒有紀錄時「Exit」在前 |
| E5 | R5 | 用 `p` 選過「Print」；「Paste」分數更高，但是用 `pa` 選的；輸入 `p` | 「Print」在前，因為它是用同一段文字選的 |
| E6 | R5 | 輸入 `copy`，有「Copy」與用 `copy` 選過的「Copy Style」 | 「Copy」在前。輸入 `cop` 時「Copy Style」在前。標題是 3 個字以下的「Cut」「拷貝」時，用它選過的「Cut Style」「拷貝樣式」在前 |
| E7 | R5 | 沒有記住的搜尋文字，「Paste」有紀錄；輸入 `pa` | 「Paste」在同樣是開頭符合的「Page」前面，但在標題完全相同的「Pa」後面 |
| E8 | R5 | 「Copy」有紀錄，輸入 `zzz` | 沒有結果 |
| E9 | R3 | 執行過「Undo Typing」（⌘Z），之後選單變成「Undo Paste」（⌘Z） | 「Undo Paste」在「常用」 |
| E10 | R3 | 沒有快速鍵的「Show Ruler」有紀錄，之後變成「Hide Ruler」 | 「Hide Ruler」沒有紀錄 |
| E11 | R3 | 「Close Tab」「Close Window」都是 ⌘W，執行過「Close Tab」；之後其中一個停用 | 只有「Close Tab」有紀錄，不論另一個是否停用；只剩「Close Window」時沒有「常用」 |
| E12 | R2 | 在 TextEdit 執行過「檔案 → 新增」，再對 Finder 打開 | Finder 沒有「常用」；沒有 bundle ID 的 app 也不記錄 |
| E13 | R1 | 輸入「 New 」後執行「New」；沒有輸入就執行「Copy」 | 「New」記住 `new`；「Copy」有紀錄但沒有搜尋文字 |
| E14 | R6 | 在「常用」的項目按 ⌘K 選「重設排序」 | 該項目回到原本的選單，選取跟著它；其他項目的紀錄不變。沒有紀錄的項目沒有動作選單 |
| E15 | R7 | 全部重設，另一個程序重新讀取 | 所有 app 的選單紀錄清空，啟動器的排序不變 |
| E16 | R8 | 備份後還原；還原沒有這份紀錄的舊備份 | 前者整份取代；後者保留現有紀錄 |
| E17 | R9 | 執行清單後面的項目，再次打開保留的畫面 | 選取的仍是該項目。重新開始的畫面選取第一列 |
| E18 | R1～R4、R6 | 實際的 TextEdit：執行「Wrap to Page」，對 Finder 打開，再對 TextEdit 打開並重設 | Finder 沒有「常用」；TextEdit 的「常用」有它，標題已變成「Wrap to Window」；重設後「常用」消失 |
| E19 | R5 | 「Page」與「Map」都用 `p` 選過，「Map」次數較多；輸入 `p` | 「Map」在前，雖然「Page」的文字較符合 |
