# Spec Delta

## MODIFIED Requirements

### Requirement: 頂部 HUD
非 `select` 的對局畫面 SHALL 在 `Rect2(24, 14, 672, 76)` 畫霧白圓角 HUD，內容為：
左側「關卡」＋關卡數字；中段「本關累計」進度條（`level_score / target`，寬 288 px，最短 6 px），
標籤右側顯示「還差 N 分」（`N = ceil(target - level_score)`），達標後改顯示「已達標」；
右側大字目前分數與小字「/ 目標」；最右「彈珠」＋`min(ball_index+1, balls_max)/balls_max`。

#### Scenario: 一般關卡
- **WHEN** 非魔王關的 `build` 狀態
- **THEN** HUD 外框與關卡數字為墨紫黑 `#17142b`，目標字為 `C_SLATE`

#### Scenario: 魔王關配色
- **WHEN** `boss == true`
- **THEN** HUD 外框、關卡數字與「/ 目標」改為 `C_BOSS_RED #e8273a`

#### Scenario: 得分稅提示
- **WHEN** `score_tax < 0.999`
- **THEN** 進度條下方以桃紅字顯示「得分 ×0.85」

#### Scenario: 還差分數
- **WHEN** `target = 583`、`level_score = 410`
- **THEN** 「本關累計」右側顯示「還差 173 分」

#### Scenario: 已達標
- **WHEN** `level_score >= target`
- **THEN** 同一位置顯示「已達標」

### Requirement: 球種說明視窗
游標停在托盤某顆球 24 px 內、或點擊該顆球時，系統 SHALL 在 `y = 742` 畫 540×84 說明框：標題條為球種色，
內容「名稱（第 N 顆・目前這顆）」與球種描述；被懸停的非目前球加冷光青外環。
點擊托盤上的球種圖示 MUST NOT 同時觸發底下盤面零件的拖曳。

#### Scenario: 懸停第 3 顆
- **WHEN** 游標距第 3 顆球中心 ≤ 24 px，且 `y` 在 836..890
- **THEN** `hover_ball = 2`，顯示該球種名稱與說明，框體水平置中於該球並夾在畫面內 16 px

#### Scenario: 觸控點擊
- **WHEN** 觸控玩家在 `build` 狀態點第 3 顆球（沒有任何游標移動事件）
- **THEN** 顯示第 3 顆球的說明，直到點擊其他地方

#### Scenario: 點托盤不穿透
- **WHEN** 托盤底下剛好有一個盤面零件，玩家點擊托盤上的球種圖示
- **THEN** 只顯示球種說明，不會拿起該零件

### Requirement: 底部狀態列
擺盤可見時系統 SHALL 在 `y = 1086` 一列畫三塊：
左 `INFO_BOX`「牌庫 N　棄牌 M」與「機台 K 個・可擺 a/b」（可擺為 0 時轉桃紅）；
中 `BTN_MAIN` 主按鈕；右 `SCORE_BOX` 分數。最下方 `y = 1162` 一行規則提示「最多 N 顆球／關　總分達標就立刻過關　同關機台保留」，
其中 N 為本關球數 `balls_max`。主按鈕可按時 SHALL 有 hover 回饋（見 `ui-visual-style` 的互動回饋）。

#### Scenario: 主按鈕文字與可按狀態
- **WHEN** 狀態分別為 `build`／`aim`／`flying`／`settle`／其他
- **THEN** 按鈕文字依序為「確定發射」／「發射中…」／「彈珠飛行中」／「結算中」／「本關結束」
- **AND** 只有 `build` 時按鈕為冷光青 `#5fe3e8`，其餘為灰紫 `#8f86ad`

#### Scenario: 分數盒
- **WHEN** `state == "build"`
- **THEN** 標題「上一顆得分」，數字為 `ball_scores` 最後一筆（沒有則 0）
- **AND** 其他狀態標題「本顆得分（暫計）」，數字為 `_live_shot()`（已結算＋場上球的暫估）

#### Scenario: 魔王關減球
- **WHEN** 魔王關有「球數限制」，`balls_max = 3`
- **THEN** 規則提示寫「最多 3 顆球／關」

#### Scenario: 主按鈕 hover
- **WHEN** `build` 狀態游標停在主按鈕上
- **THEN** 主按鈕浮起並加粗外框；非 `build` 狀態時沒有 hover 效果
