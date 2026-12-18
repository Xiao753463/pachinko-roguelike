# Spec Delta

## MODIFIED Requirements

### Requirement: 底部狀態列
擺盤可見時系統 SHALL 在 `y = 1086` 一列畫三塊：
左 `INFO_BOX`「牌庫 N　棄牌 M」與「機台 K 個・可擺 a/b」（可擺為 0 時轉桃紅）；
中 `BTN_MAIN` 主按鈕；右 `SCORE_BOX` 分數。最下方 `y = 1162` 一行規則提示「最多 N 顆球／關　總分達標就立刻過關　同關機台保留」，
其中 N 為本關球數 `balls_max`。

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
