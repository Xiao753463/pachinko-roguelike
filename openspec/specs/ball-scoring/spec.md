# ball-scoring Specification

## Purpose
描述彈珠帶來的分數：碰撞分、連擊、彈珠倍率、落地結算與一投的入帳。
實作位置：`scripts/v4/score_mgr.gd`、`scripts/v4/ball_mgr.gd`（`_on_body`、`_settle`）、
`scripts/v4/game.gd`（`_after_shot`、`_live_shot`）。

## Requirements

### Requirement: 一投的計分狀態
連擊 `combo`、彈珠倍率 `ball_mult`、本投總分 `shot_total` 與本投碰撞數 `hits_total` 由同一投的所有球（含分身）共用，
SHALL 在每顆新球開始（`_begin_ball`）與每投結算後（`_after_shot`）歸零（`ball_mult` 回到 1.0）。
系統 MUST NOT 有整局累積的機台倍率；跨投的成長只來自盤面零件與球種。

#### Scenario: 下一顆球重新累積連擊
- **WHEN** 上一投結束時連擊 35
- **THEN** 下一顆球開始時連擊為 0、`ball_mult` 為 1.0

#### Scenario: 全破畫面
- **WHEN** 玩家打完最後一關
- **THEN** 全破畫面不顯示機台倍率，只顯示關數、最高連擊、牌庫張數與歷關分數

### Requirement: 碰撞分
每次有效的中層零件碰撞 SHALL 計算：

```
combo_mul = min(COMBO_CAP = 2.6, 1 + 0.05 × combo)
gain      = round(pts × part.boost × combo_mul × HIT_SCALE = 2.4) × 球種 gain_mul
```

`combo_mul` 用的是加上這次連擊**之前**的值；算完後 `combo += 零件 combo`。
`gain` 累加到這顆球的 `raw`、`hits + 1`。事件紀錄最多 400 筆。

#### Scenario: 倍率珠撞 10 分零件
- **WHEN** 連擊 10、聚光燈加成 1.0 時，倍率珠撞到 `pts = 10` 的零件
- **THEN** `gain = round(10 × 1.0 × 1.5 × 2.4) × 0.7 = 36 × 0.7 = 25.2`

### Requirement: 彈珠倍率上限
所有提高 `ball_mult` 的來源（倍率釘、聚光燈場、倍率珠、幸運珠）SHALL 以乘法累積，並夾在 `BALL_MULT_CAP = 2.2` 以下。

#### Scenario: 倍率疊滿
- **WHEN** `ball_mult` 已是 2.1，又撞到 ×1.4 的倍率釘
- **THEN** `ball_mult` 變成 2.2

### Requirement: 落地結算
球結算時 SHALL 計算：

```
base   = 70 × (1 + 0.06 × hits)
extra  = 洞口零件 pts × 球種 pocket_pts_mul（沒有洞口為 0）
pmul   = 洞口零件 pocket_mult + 球種 pocket_mult_add（沒有洞口為 1.0）
total  = (raw + base + extra) × ball_mult × pmul
         × 球種 settle_mul × 0.45 ^ splits
```

`pocket_pts_mul` 預設 1、`pocket_mult_add` 預設 0；只有落進洞口時才套用（福袋珠為 3 與 0.5）。
洞口以 `board.pocket_at(x)` 判定（只認 `shape == "zone"` 的底層零件），x 先夾在 `[FX0+1, FX1-1]`。
`total` 加進 `shot_total`。`ball_mult` 取結算當下的值，所以先落地的球吃不到之後才疊上的倍率。
分身折扣 MUST 是 `0.45 ^ splits`，程式註解與專案文件 MUST 寫同一個值。

#### Scenario: 第一層分身落地
- **WHEN** 一顆 `splits == 1`、`raw = 100`、`hits = 5` 的分身落在沒有洞口的位置，`ball_mult = 1.0`
- **THEN** `total = (100 + 70 × 1.3) × 0.45 = 85.95`

#### Scenario: 第二層分身落地
- **WHEN** 一顆 `splits == 2`、`raw = 0`、`hits = 0` 的分身落在沒有洞口的位置，`ball_mult = 1.0`
- **THEN** `total = 70 × 0.45² = 14.175`

#### Scenario: 福袋珠落進洞口
- **WHEN** 福袋珠以 `raw = 0`、`hits = 0` 落進 `pts = 90`、`pocket_mult = 1.0` 的洞口，`ball_mult = 1.0`
- **THEN** `total = (0 + 70 + 90 × 3) × (1.0 + 0.5) = 510`

#### Scenario: 福袋珠沒進洞
- **WHEN** 福袋珠以 `raw = 0`、`hits = 0` 落在沒有洞口的位置，`ball_mult = 1.0`
- **THEN** `total = 70`，與基本珠相同

### Requirement: 洞口特殊效果
結算時洞口零件的 `eff` SHALL 生效：
`pocket_chain` 連擊 +6；`pocket_copy` 在 `splits < 2` 且場上少於 6 顆球時，延後於洞口 x、盤面頂端 `FY0 + 40`
生成一顆分身（`splits + 1`，繼承 `used` 與來源球的球種），速度 `(rand(-220, 220), 600)`。

#### Scenario: 進複製洞
- **WHEN** 拉把發射的球落進複製洞
- **THEN** 盤面頂端掉下一顆 `splits = 1` 的分身，其落地分數 ×0.45

#### Scenario: 金幣珠進複製洞
- **WHEN** 金幣珠落進複製洞
- **THEN** 掉下來的分身也是金幣珠：碰撞分 ×0.6、落地 ×2.0、撿金幣雙倍，外觀有金幣珠標記

### Requirement: 一投入帳與過關
`_after_shot()` SHALL 把 `round(shot_total)` 乘上得分稅 `score_tax`（一般 1.0，魔王「得分稅」0.85）後再取整，
加進 `level_score` 並記錄到 `ball_scores`，`ball_index + 1`。
`level_score >= target` 或球用完（`ball_index >= balls_max`）時 MUST 結束關卡，否則開始下一顆球。

#### Scenario: 第 2 顆球就達標
- **WHEN** 第 2 顆球結算後 `level_score >= target`
- **THEN** 立刻過關，並顯示「用 2/5 顆球提前過關」

### Requirement: 飛行中即時分數
HUD 在飛行中 SHALL 顯示 `shot_total` 加上場上每顆球的暫估值；暫估值 MUST 與該球「現在在沒有洞口的位置落地」
會得到的分數相同，也就是使用落地結算的公式，但 `extra = 0`、`pmul = 1`。

#### Scenario: 球還在飛
- **WHEN** 場上有一顆 `raw = 200`、`hits = 10` 的基本珠（`splits = 0`），`ball_mult = 1.5`
- **THEN** 暫估值為 `(200 + 70 × 1.6) × 1.5 = 468`

#### Scenario: 落在無洞口位置時與暫估一致
- **WHEN** 一顆球在沒有洞口的位置落地，且落地前最後一幀到結算之間 `raw`、`hits`、`ball_mult` 都沒有變化
- **THEN** 那一幀 HUD 顯示的暫估值與實際加進 `shot_total` 的分數相同
