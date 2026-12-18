# ui-result-screens Specification

## Purpose
描述關卡結果畫面（達標、失敗、全破）與魔王關進場警報。
實作位置：`scripts/v4/game.gd`（`_result_popup`、`_draw_levelclear`、`_draw_over`、`_draw_allclear`、
`_scores_text`、`_draw_boss_splash`）。

## Requirements

### Requirement: 結果彈窗共用樣式
三種結果畫面 SHALL 以 `_page_bg` 蓋住盤面，再用 `_result_popup` 畫霧白大框：
硬陰影、6 px 墨紫黑外框、頂部 64 px 色帶標題（白字＋描邊）、內嵌淺紫資訊面板。

#### Scenario: 色帶顏色
- **WHEN** 畫達標／失敗／全破彈窗
- **THEN** 色帶分別為桃紅／桃紅／黃

### Requirement: 達標畫面
`state == "levelclear"` 時系統 SHALL 顯示「第 L 關 達 標」彈窗，內容：
「累計 ／ 目標」、「N 顆球：」加各顆球得分（`ball_scores` 以「 / 」串接，N 為實際打過的顆數）、「最高連擊 N」、「點畫面進商店」。
點擊畫面任意位置立刻進商店；沒有點擊時，停留 2.2 秒後自動進商店。

#### Scenario: 提前過關
- **WHEN** 第 3 顆球就達標
- **THEN** 得分列寫「3 顆球：」並只列出 3 個分數

#### Scenario: 點擊進商店
- **WHEN** 達標畫面出現 0.5 秒時點擊
- **THEN** 立刻進入商店

#### Scenario: 不點擊
- **WHEN** 達標畫面出現後都沒有點擊
- **THEN** 2.2 秒後自動進入商店

### Requirement: 失敗畫面
`state == "over"` 時系統 SHALL 顯示「關 卡 失 敗」彈窗，內容：
「第 L 關　累計 ／ 目標」、「N 顆球：」加各顆球得分（N 為實際打過的顆數）、「歷關分數 [...]」、「按 R 重新開始」。

#### Scenario: 失敗後重開
- **WHEN** 在 `over` 按 `R`
- **THEN** 以同一流派從第 1 關重新開局

#### Scenario: 魔王關 3 顆球失敗
- **WHEN** 魔王關 `balls_max = 3`，打完 3 顆仍未達標
- **THEN** 得分列寫「3 顆球：」並列出 3 個分數

### Requirement: 全破畫面
`state == "clear"` 時系統 SHALL 顯示「全 台 制 霸」彈窗，內容：
「N 關全破　最高連擊 M」、「機台強化 ×倍率　牌庫 K 張」、「歷關分數 [...]」、「按 R 再開一台」。

#### Scenario: 全破後重開
- **WHEN** 在 `clear` 按 `R`
- **THEN** 以同一流派重新開局

### Requirement: 魔王關進場警報
進入魔王關時系統 SHALL 設定 `boss_t = 1.6` 秒，期間（非 `select`、非 `flying`）畫：
盤面暗紅罩色、橫跨全寬 104 px 的深紅橫幅（上下 6 px 紅線）、大字「！ 魔 王 關 ！」（開頭 0.6 秒有一次彈跳）、
副標「第 L 關　目標 T　限制 K 項」。最後 0.45 秒淡出。

#### Scenario: 進入第 3 關
- **WHEN** 從商店進入第 3 關
- **THEN** 警報顯示 1.6 秒後消失，之後由常駐魔王限制列（見 `ui-hud`）接手
