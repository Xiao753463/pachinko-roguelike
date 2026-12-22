# ui-screen-flow Specification

## Purpose
描述畫面狀態機：每個 `state` 畫什麼、接受哪些輸入、怎麼切換到下一個狀態。
實作位置：`scripts/v4/game.gd`（`state`、`_process`、`_unhandled_input`、`_on_press`、`_draw`、`paint_overlay`）。
彈珠本身的發射／結算規則見 `ball-launch`、`ball-lifecycle`；本規格只管畫面與輸入的路由。

## Requirements

### Requirement: 畫面狀態集合
系統 SHALL 以單一字串 `state` 表示目前畫面，合法值為：
`select`（選流派封面）、`codex`（圖鑑）、`build`（擺盤）、`aim`（拉把蓄力）、`flying`（彈珠飛行）、
`settle`（單顆結算）、`levelclear`（達標）、`shop`（金幣商店）、`over`（關卡失敗）、`clear`（全破）。
遊戲啟動時 `state = "select"`。

#### Scenario: 啟動遊戲
- **WHEN** `Game.tscn` 載入完成
- **THEN** `state` 為 `select`，畫面只顯示封面，不畫盤面零件、HUD 與手牌

### Requirement: 主流程切換
系統 SHALL 依下列順序推進狀態：
`select → build →（aim → flying → settle）× n → levelclear → shop → build …`，
最後一關離開商店進 `clear`；任一關球數用完仍未達標進 `over`。

#### Scenario: 選流派開局
- **WHEN** 在 `select` 點擊流派卡片或按 `1`／`2`／`3`
- **THEN** 呼叫 `start_run(school_id)`，進入第 1 關的 `build`

#### Scenario: 單顆球結算
- **WHEN** `flying` 狀態下場上存活球數歸零
- **THEN** 進入 `settle`，停留 1.2 秒後呼叫 `_after_shot()`

#### Scenario: 達標提前過關
- **WHEN** `_after_shot()` 後 `level_score >= target`（不論剩幾顆球）
- **THEN** 進入 `levelclear`，觸發達標爆牌（見 `ui-flight-feedback`）
- **AND** 停留 2.2 秒後自動呼叫 `_open_shop()` 進入 `shop`

#### Scenario: 球數用完未達標
- **WHEN** `ball_index >= balls_max` 且 `level_score < target`
- **THEN** 進入 `over`

#### Scenario: 離開商店
- **WHEN** 在 `shop` 點「前往第 N 關」、按 Enter／Space／Esc
- **THEN** 若 `level < LEVELS`：`level += 1` 並開始新關（`build`）
- **AND** 若 `level >= LEVELS`：進入 `clear`

### Requirement: 圖鑑可從封面與商店開啟
系統 SHALL 允許在 `select` 與 `shop` 開啟圖鑑，並記住來源 `codex_back`，關閉時回到原畫面。

#### Scenario: 按 C 開關圖鑑
- **WHEN** 在 `select` 或 `shop` 按 `C`
- **THEN** `codex_back = state`、`codex_tab = 0`、`state = "codex"`
- **AND** 在 `codex` 再按 `C` 時回到 `codex_back`

#### Scenario: 點返回按鈕
- **WHEN** 在 `codex` 點 `CDX_BACK`
- **THEN** `state = codex_back`

### Requirement: 鍵盤綁定依狀態路由
系統 SHALL 只在對應狀態處理按鍵，其餘狀態忽略。全域與擺盤操作的按鍵如下（畫面切換用的按鍵見「畫面切換按鍵」）：

| 按鍵 | 狀態 | 行為 |
|---|---|---|
| `F1` | 任何 | 切換 debug 面板 |
| `P` | 任何 | 切換球路預覽 `show_path`，訊息列提示開／關 |
| `Q`／`E` | 拖曳或移動零件中 | 逆／順時針旋轉 15°，長按每 0.045 秒連發（首次延遲 0.26 秒） |
| `R` | 拖曳或移動零件中 | 旋轉 90° |
| 滾輪 | 拖曳或移動零件中 | 旋轉 ±15° |

#### Scenario: 拖曳中旋轉
- **WHEN** 拖曳零件時按 `Q`
- **THEN** 零件逆時針旋轉 15°

#### Scenario: 沒拖曳時按 Q
- **WHEN** `build` 狀態沒有拖曳或移動零件時按 `Q`
- **THEN** 沒有任何反應

### Requirement: 畫面切換按鍵
系統 SHALL 依狀態處理以下畫面切換按鍵，其餘狀態忽略：

| 按鍵 | 狀態 | 行為 |
|---|---|---|
| `R` | `select`／`over`／`clear`（未拖曳時） | 以目前 `school` 重新開局 |
| `1`／`2`／`3` | `select` | 選對應流派開局 |
| Enter／Space | `build` | 呼叫 `fire()`（自動拉滿發射） |
| Enter／Space／Esc | `shop` | 離開商店 |
| Esc | `codex` | 回到 `codex_back` |
| `C` | `select`／`shop`／`codex` | 開關圖鑑 |

#### Scenario: 非擺盤狀態按 Enter
- **WHEN** 在 `flying` 按 Enter
- **THEN** 沒有任何反應

#### Scenario: 圖鑑頁按 Esc
- **WHEN** 從商店開啟圖鑑後按 Esc
- **THEN** 回到 `shop`，不會連帶離開商店

#### Scenario: 從封面開圖鑑後按 Esc
- **WHEN** 從 `select` 開啟圖鑑後按 Esc
- **THEN** 回到 `select`

### Requirement: 滑鼠點擊依狀態路由
左鍵按下時系統 SHALL 先以按下的位置更新 hover 狀態（讓沒有游標移動事件的觸控點擊也有正確的 hover 目標），再依 `state` 依序判定：
`codex`（分頁／返回）→ `select`（圖鑑按鈕／流派卡）→ `levelclear`（任意位置進商店）→ `over`／`clear`（重新開始／換流派按鈕）→
`shop`（刷新／離開／貨架）→ `flying`（蜘蛛絲）→ `build`（球種托盤 → 發射鈕 → 拉把 → 手牌 → 盤面零件）。其他狀態不處理點擊。
右鍵在任何狀態都 MUST NOT 有作用。

#### Scenario: 飛行中點盤面
- **WHEN** `flying` 狀態點擊盤面範圍 `[FX0-12, FX1+12] × [FY0-12, LAND_Y]`
- **THEN** 呼叫 `balls.web_pull(pos)`；成功時在點擊處放一圈紫色環形特效

#### Scenario: 達標畫面點擊
- **WHEN** `levelclear` 狀態在畫面任意位置按下左鍵
- **THEN** 立刻進入 `shop`，不必等 2.2 秒

#### Scenario: 結算按鈕
- **WHEN** `over` 或 `clear` 狀態點「重新開始／再開一台」
- **THEN** 以目前流派呼叫 `start_run`
- **AND** 點「換流派」時 `state = "select"`；點彈窗以外的地方沒有反應

#### Scenario: 擺盤時點球種托盤
- **WHEN** `build` 狀態點在某顆球種圖示 24 px 內
- **THEN** 顯示該球說明並結束這次點擊判定，不檢查發射鈕、拉把、手牌與盤面零件

#### Scenario: 右鍵
- **WHEN** 任何狀態按下右鍵
- **THEN** 沒有任何反應，手牌、盤面與牌庫都不變

### Requirement: 各狀態的繪製層
系統 SHALL 分兩層繪製：主節點 `_draw()` 畫機台、盤面與常駐 UI；`Overlay` 節點的 `paint_overlay()` 畫拖曳預覽、
連擊、浮字、訊息、整頁畫面與說明視窗。整頁畫面（`select`、`codex`、`shop`、`levelclear`、`over`、`clear`）
MUST 以 `_page_bg` 或封面背景整個蓋住盤面。

#### Scenario: 擺盤階段
- **WHEN** `state == "build"` 且鏡頭倍率 `< 1.05`
- **THEN** 畫 HUD、手牌、底部狀態列與球種托盤

#### Scenario: 飛行中收起 UI
- **WHEN** `state == "flying"` 或鏡頭倍率 `>= 1.05`
- **THEN** HUD、手牌、底部狀態列、球種托盤與魔王限制列都不畫，只留盤面與飛行分數牌

### Requirement: 擺盤補牌保險
系統 SHALL 在 `build` 狀態發現手牌為空、但牌庫＋棄牌仍有卡時自動補牌，避免玩家空手卡住。

#### Scenario: 空手回到擺盤
- **WHEN** `state == "build"`、`hand.is_empty()` 且 `deck.total_cards() > 0`
- **THEN** 下一幀呼叫 `_refill_hand()`
