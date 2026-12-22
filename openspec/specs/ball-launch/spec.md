# ball-launch Specification

## Purpose
描述彈珠從拉把到進入盤面的發射流程：力道輸入、軌道導引、力道不足退回。
實作位置：`scripts/v4/game.gd`（`fire`、`_launch`、拉把輸入）、`scripts/v4/ball_mgr.gd`（`_advance_guide`）、
幾何常數在 `scripts/v4/geom.gd`。

## Requirements

### Requirement: 拉把力道輸入
系統 SHALL 把力道 `pull`（0..1）吸附成 `POWER_STEPS = 10` 格，並提供兩種發射方式：
拖曳拉把（手動力道）與發射按鈕／鍵盤（自動拉到底）。只有 `build` 狀態可以開始發射。

#### Scenario: 拖曳拉把發射
- **WHEN** 玩家在 `build` 狀態按住拉把範圍 `Rect2(RAIL_CH_X-42, KNOB_Y-40, 84, 170)` 並往下拖
- **THEN** 狀態變成 `aim`，`pull = ceil(clamp((mouse.y - KNOB_Y) / PULL_MAX, 0, 1) × 10) / 10`
- **AND** 放開時若 `pull > 0.03`，以 `power = pull` 呼叫 `_launch`

#### Scenario: 拉把沒拉開
- **WHEN** 玩家抓住拉把後在 `pull <= 0.03` 時放開
- **THEN** 不發射，回到 `build` 狀態並提示「拉把沒拉開」

#### Scenario: 按鈕或鍵盤發射
- **WHEN** 玩家在 `build` 狀態按下發射按鈕、Enter 或 Space
- **THEN** 未放上機台的手牌進棄牌區，狀態變成 `aim`，`pull` 在 0.22 秒內自動拉滿
- **AND** 0.22 秒到時以 `power = 1.0` 發射

### Requirement: 軌道導引（非物理模擬）
發射時系統 SHALL 在 `(RAIL_CH_X, LAUNCH_Y) = (675, 896)` 生成當前球種的球並凍結（`freeze = true`），
沿預先算好的折線以 2400 px/s 等速移動；走完折線才解除凍結、交給物理。
軌道階段 MUST NOT 依賴通道內的物理碰撞，力道只影響出口速度。

#### Scenario: 正常力道的導引路徑
- **WHEN** 以 `power >= 0.06` 發射
- **THEN** 折線為：起點 → 直線上升到 `(675, ARC_CY + 6)` → 以 `(ARC_CX, ARC_CY) = (630, 245)` 為圓心、
  半徑 45、分 16 段掃過 105° 的圓弧
- **AND** 抵達終點時解除凍結，速度設為 `normalize(-1, 0.10) × (640 + 620 × power)`

#### Scenario: 導引中的球
- **WHEN** 球仍在導引折線上
- **THEN** 只累加壽命計時，不套用場效果、球種行為、油痕／火痕、路徑記錄與卡球判定
- **AND** 蜘蛛珠在此階段不能射絲

### Requirement: 首球軌跡可重現
由拉把發射的球（`splits == 0`）SHALL 以角速度 0 生成，所以相同盤面、相同力道的發射軌跡一致。
分裂與複製出來的球 MAY 帶 `±3.5` rad/s 的隨機自旋。

#### Scenario: 同盤面重複發射
- **WHEN** 同一盤面以相同力道連續發射兩顆無特殊效果的基本珠
- **THEN** 兩顆球離開軌道的位置與速度完全相同

### Requirement: 力道不足退回拉把
球沒有越過弧頂、滾回拉把時，系統 SHALL 直接移除該球，不結算、不消耗球數，並回到 `build` 狀態重拉。

#### Scenario: 極低力道
- **WHEN** 以 `power < 0.06` 發射
- **THEN** 導引折線只上升 `470 × power / 0.06` px，終點速度為 `(0, 160)`（往下）

#### Scenario: 球滾回拉把
- **WHEN** 球位於 `y > LAUNCH_Y + 6`、`|x - RAIL_CH_X| < 32` 且 `vy > 40`
- **THEN** 移除該球並呼叫 `host.on_ball_returned()`：狀態回 `build`、重新補滿手牌、提示「力道不足」
- **AND** `ball_index` 不增加

註：拖曳拉把的最小非零力道是 0.1，所以目前玩家操作不會走到 `power < 0.06` 的分支；
退回判定仍對任何從盤面掉回軌道通道的球生效。

### Requirement: 蜘蛛珠發射提示
發射的球種為蜘蛛珠時，系統 SHALL 顯示「飛行中點一下盤面，射蜘蛛絲拉一次」的提示 2.6 秒。

#### Scenario: 發射蜘蛛珠
- **WHEN** `cur_ball_type()` 為 `spider` 時發射
- **THEN** 訊息列顯示蜘蛛絲操作提示
