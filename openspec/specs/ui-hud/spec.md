# ui-hud Specification

## Purpose
描述對局中常駐的資訊介面：頂部 HUD、金幣膠囊、魔王限制列、禁放區標示、球種托盤與說明、
發射區（拉把／力道錶）、底部狀態列與訊息膠囊。
實作位置：`scripts/v4/game.gd`（`_draw_hud`、`_draw_boss_chips`、`_draw_ban_zones`、`_draw_ball_row`、
`_draw_ball_tip`、`_draw_rail`、`_draw_status`、`_draw_message`）。座標皆為 720×1280 設計座標。

## Requirements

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

### Requirement: 金幣膠囊
HUD 下方 `Rect2(26, 96, 122, 30)` SHALL 常駐顯示黃色膠囊「金幣 N」（`coin_total`，跨關累積）。

#### Scenario: 撿到金幣
- **WHEN** 彈珠壓過盤面金幣、`coin_total` 增加
- **THEN** 下一幀膠囊數字更新

### Requirement: 魔王限制列
魔王關的非飛行畫面 SHALL 在 `Rect2(152, 90, 544, 74)` 畫深紅限制列：左側「魔王關」章、
目標分數、右側「本關限制」晶片。每個晶片用一句話寫出效果（不是只寫名稱），自動換行最多三列。

| 限制 id | 晶片文字 |
|---|---|
| `ban` | 紅色斜線區塊禁放 |
| `fewballs` | 本關只有 N 顆球 |
| `tax` | 全關得分 ×0.85（少 15%） |
| `pegs` | 起始釘子多 8 顆 |

#### Scenario: 進入魔王關
- **WHEN** 第 3／6／9 關的 `build` 狀態
- **THEN** 限制列顯示，外框以 3.2 rad/s 呼吸閃爍

#### Scenario: 發射後
- **WHEN** `state == "flying"` 或鏡頭倍率 `>= 1.05`
- **THEN** 限制列不畫

### Requirement: 禁放區標示
有 `ban_rects` 時系統 SHALL 在每個禁放區畫血紅底（會呼吸）、整片 45° 斜紋、黑＋紅雙框，
中央放黑底標籤「禁 放 區／禁止放置零件」。拖曳零件與禁放區重疊時，該位置判為不可放置。

#### Scenario: 拖曳到禁放區
- **WHEN** 拖曳中的零件佔格矩形與任一 `ban_rects` 相交
- **THEN** `drag_valid = false`，預覽顯示紅色（見 `ui-build-controls`）

### Requirement: 球種托盤
非 `select` 的對局畫面 SHALL 在拉把左側 `y = 836..888` 畫深色托盤，由右往左排列剩餘的球
（`ball_index..balls_max-1`），第 i 顆中心為 `(608 - (i - ball_index) × 52, 862)`。
目前這顆半徑 19 並加桃紅＋白雙環；其餘半徑 16.5。打完的球直接移除，托盤跟著縮短。
托盤上方標「剩餘球種（滑過看說明）」。

#### Scenario: 打完一顆
- **WHEN** `ball_index` 從 1 變 2
- **THEN** 托盤少一格，原第 3 顆移到最靠拉把的位置並成為目前球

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

### Requirement: 發射區視覺
系統 SHALL 畫右側發射通道（深槽＋白導軌＋出口冷光青警示嘴）、白色折角彈簧、桃紅拉把旋鈕與「拉把」字樣。
拉把力道的輸入規則見 `ball-launch`。

#### Scenario: 待命
- **WHEN** `state` 不是 `aim` 也不是 `flying`
- **THEN** 在 `(RAIL_CH_X, LAUNCH_Y)` 畫一顆待發射的銀色球

#### Scenario: 蓄力中
- **WHEN** `state == "aim"`
- **THEN** 旋鈕下移 `pull × PULL_MAX`，顏色由桃紅漸變到黃；彈簧跟著壓縮
- **AND** 在 `Rect2(630, 700, 22, 156)` 畫 10 格直式力道錶，亮 `pull_level()` 格，上方冷光青字「N格」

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

### Requirement: 訊息膠囊
`message_t > 0` 時系統 SHALL 置中畫冷光青膠囊顯示 `message`，`message_t` 每幀遞減。
平常畫在 `y = 112`；魔王限制列可見時改畫在限制列下方 `y = 172`，MUST NOT 因為魔王關而隱藏訊息，也 MUST NOT 與限制列重疊。
整頁畫面（`levelclear`、`shop`、`over`、`clear` 等）會蓋住訊息膠囊，這些畫面的回饋由頁面本身負責。

#### Scenario: 一般關開球
- **WHEN** 進入新一顆球的 `build`
- **THEN** 在 `y = 112` 顯示「第 L 關　第 i/n 顆球｜球種名　本球可放 k 個零件」3.4 秒

#### Scenario: 魔王關擺盤中的提示
- **WHEN** 魔王關 `build` 狀態設定了訊息（例如「拉把沒拉開」或「力道不足」）
- **THEN** 訊息膠囊顯示在 `y = 172`，限制列（`y = 90..164`）保持完整可見

#### Scenario: 魔王關開球
- **WHEN** 進入魔王關的一顆新球
- **THEN** 「★魔王關 ★ 目標 T｜限制名稱…」訊息在限制列下方顯示 5 秒

#### Scenario: 魔王關發射後
- **WHEN** 魔王關進入 `flying`、限制列收起
- **THEN** 訊息膠囊回到 `y = 112` 的位置

### Requirement: Debug 面板
`debug == true` 時系統 SHALL 在左上畫半透明黑框，列出 fps、state、球數、零件數、hits、splits、combo、
牌庫／棄牌數，並以青色框標出每個零件的 `raw_rect_of` 佔格範圍。

#### Scenario: 按 F1
- **WHEN** 任意狀態按 `F1`
- **THEN** 切換 debug 面板顯示
