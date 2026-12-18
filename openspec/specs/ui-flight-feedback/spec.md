# ui-flight-feedback Specification

## Purpose
描述彈珠飛行與結算期間的視覺回饋：追球鏡頭、飛行分數牌、連擊牌、達標爆牌、命中特效、浮字、
漫畫音效字、畫面震動、擊中頓幀與上一球路線預覽。
實作位置：`scripts/v4/game.gd`（`_update_cam`、`_draw_flight_score`、`_draw_combo`、`on_ball_hit` 等回呼、
`_add_fx`、`_add_float`、`_add_sfx`、`_add_shake`、`_hit_stop`、`_draw_prev_paths`、內嵌類別 `FxLayer`）。
得分與連擊的數值規則見 `ball-scoring`。

## Requirements

### Requirement: 追球鏡頭
`flying` 狀態系統 SHALL 把鏡頭平滑放大到 `CAM_FLIGHT_ZOOM = 1.35` 並跟隨 `balls.balls[0]`；
其他狀態縮回 1.0、對準畫面中心。平滑係數 `k = 1 - exp(-CAM_SMOOTH × delta)`，`CAM_SMOOTH = 5`。
鏡頭中心 MUST 夾在放大後仍完整落在 720×1280 內的範圍。

#### Scenario: 球飛到角落
- **WHEN** 第一顆球位於畫面左上角
- **THEN** 鏡頭中心被夾在 `(VIEW_W/2.7, VIEW_H/2.7)` 以內，放大視窗不超出畫面

#### Scenario: UI 回歸時機
- **WHEN** 結算後鏡頭倍率縮回 `< 1.05`
- **THEN** HUD、手牌、狀態列、托盤才重新出現（見 `ui-screen-flow`）

### Requirement: 飛行分數牌
鏡頭倍率 `>= 1.05` 或達標爆牌進行中時，系統 SHALL 在放大視窗左上角（世界座標 `_flight_topleft() + (0, 40/zoom)`）
畫本關累計分數牌，尺寸以 `1/zoom` 補償，讓螢幕上大小固定。分數牌依累計分數分 5 階：

| 階 | 條件 | 螢幕字級 | 牌色 | 附加 |
|---|---|---|---|---|
| 0 | `< 0.4×target` | 32 | 奶油 | — |
| 1 | `≥ 0.4×target` | 36 | `#fff0c2` | — |
| 2 | `≥ target` | 41 | `#ffe066` | 桃紅字、旋轉黃星爆底 |
| 3 | `≥ 2×target` | 46 | `#ffb3c7` | 星爆轉更快、左側速度線、內圈金框 |
| 4 | `≥ 3.6×target` | 54 | `#ffd166` | 紅字、更大星爆 |

牌子右側標「本關累計　/ 目標」（達標爆牌期間不顯示）。黑字不加外框，紅字才加黑外框。

#### Scenario: 分數跨過目標
- **WHEN** 飛行中 `level_score` 從 `0.9×target` 漲到 `1.1×target`
- **THEN** 分數牌從第 1 階換成第 2 階：字變大、轉桃紅、背後出現旋轉星爆

### Requirement: 達標爆牌
進入 `levelclear` 時系統 SHALL 啟動 `gate_t` 計時（1.15 秒）：分數牌先彈大到 1.46 倍（0.16 秒）、
回落到 1.18 倍（0.34 秒），再加速甩出左上角；同時從上方砸下黃字「達標！」、放兩圈循環白色爆環、
並從牌子位置噴出 10 顆四色星星。

#### Scenario: 達標瞬間
- **WHEN** `_finish_level()` 判定達標
- **THEN** `gate_t = 0`，畫面大震動（`SHAKE_BIG`），中央放冷光青大環
- **AND** 訊息列顯示「第 L 關 達標！」或「用 i/n 顆球提前過關」，魔王關前綴「魔王關突破！」

### Requirement: 連擊牌
`score.combo >= 2` 且狀態為 `aim`／`flying`／`settle` 時系統 SHALL 顯示連擊牌「連擊 N」＋「×倍率」。
顏色：< 20 黃、≥ 20 橘、≥ 30 桃紅。鏡頭放大時固定在放大視窗右上角（與分數牌對稱，≥ 20 連加旋轉星爆）；
未放大時畫在 `(486, 200)` 的旋轉星爆上，字級隨連擊數成長（上限 40 連）。

#### Scenario: 擺盤時
- **WHEN** `state == "build"`
- **THEN** 不顯示連擊牌

### Requirement: 連擊燃燒里程碑
連擊跨過 10／20／30／50 時系統 SHALL 各觸發一次里程碑：浮字「10 連擊・點火」「20 連擊・火舌」
「30 連擊・烈焰」「50 連擊・火龍」、兩圈環形特效、`SHAKE_BIG × 1.25` 震動；球身持續噴對應顏色的火焰粒子
（藍 → `#ffd166` → `#ff8a1f` → `#ff3b30` → `#fff3b0`）。同一顆球同一階只觸發一次。

#### Scenario: 打到第 20 下
- **WHEN** `combo` 從 19 變成 20 且本球尚未觸發第 2 階
- **THEN** `combo_lv = 2`，顯示「20 連擊・火舌」

### Requirement: 命中回饋
每次零件命中（`on_ball_hit`）系統 SHALL 產生：零件往球速方向擊退 7.5 px（最多 11 px，之後以 `exp(-13t)` 彈回，
純視覺不影響碰撞）、3 顆星花、零件上方浮字「+分數」（≥ 40 分字級 20，否則 15）、
沿反方向的火花與速度線、55% 機率的漫畫音效字（POW!／BAM!／ZAP!…）。

#### Scenario: 高分命中
- **WHEN** 單次得分 `gain >= 30`
- **THEN** 觸發擊中頓幀：`Engine.time_scale = 0.30`，持續 0.05 秒（`gain >= 60` 為 0.08 秒）
- **AND** `gain >= 40` 時另加暖黃環與 `SHAKE_BIG × 0.7` 震動，否則 `SHAKE_HIT × 0.45`

#### Scenario: 頓幀只在飛行中
- **WHEN** 狀態離開 `flying`
- **THEN** 立即恢復 `Engine.time_scale = 1.0`

### Requirement: 其他事件浮字
系統 SHALL 為下列事件顯示浮字：倍率「×N」、分裂「分裂！」、場觸發 `tag`、路障「路障 N」／「路障擊破 +55」、
釘子「釘 N」／「釘碎 +45」、油痕「油滑」、火痕「+2 連擊 火痕」、引信「炸！」＋BOOM!、好運「好運 …」、
蜘蛛絲「蜘蛛絲！」、力道不足「力道不足」、落地「+N」或「洞口 ×M  +N」。

#### Scenario: 進洞落地
- **WHEN** 球落入 `zone` 洞口
- **THEN** 在 `LAND_Y - 40` 以洞口零件色顯示「洞口 ×M  +N」，並加環形特效與大震動

### Requirement: 畫面震動
系統 SHALL 以 `shake_amp` 驅動鏡頭 offset：新震動取 `max(目前, 新值)`，上限 `SHAKE_CAP = 6.5`，
每秒以 `exp(-13 t)` 衰減，低於 0.03 歸零。

#### Scenario: 連續大震動
- **WHEN** 同一幀觸發多次 `SHAKE_BIG`
- **THEN** 振幅不疊加，只取最大值且不超過 6.5

### Requirement: 特效容量
特效陣列 `fx` SHALL 以 `FX_MAX = 420` 為上限；浮字最多 70 筆、音效字最多 24 筆；
油痕、火痕各最多 160 筆，蜘蛛絲殘影最多 2 筆。

#### Scenario: 特效爆量
- **WHEN** 新特效讓數量超過上限
- **THEN** 丟掉最舊的

#### Scenario: 浮字防疊
- **WHEN** 新浮字 42 px 內有存活不到 0.55 秒的浮字
- **THEN** 每有一個就往上偏移 14 px（最多疊 3 層）；浮字壽命 0.9 秒

#### Scenario: 音效字防疊
- **WHEN** 新音效字 72 px 內有存活不到 0.30 秒的音效字
- **THEN** 略過這次音效字

### Requirement: 上一球路線預覽
`show_path == true` 且有記錄時，系統 SHALL 在盤面上畫上一顆球的路徑：奶油色虛線（每 3 段空 1 段）、
每 6 點一個桃紅箭頭、起點黃點、終點桃紅圈，並在盤面左上角標「球路預覽：上一顆球的路徑（P 開關）」。

#### Scenario: 按 P 關閉
- **WHEN** 按 `P`
- **THEN** `show_path` 反轉，訊息列顯示「球路預覽：開／關」1.6 秒
