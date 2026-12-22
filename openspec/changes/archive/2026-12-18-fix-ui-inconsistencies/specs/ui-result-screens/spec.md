# Spec Delta

## MODIFIED Requirements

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
