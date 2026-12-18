# ball-scoring Specification

## Purpose
描述彈珠帶來的分數：碰撞分、連擊、彈珠倍率、落地結算與一投的入帳。
實作位置：`scripts/v4/score_mgr.gd`、`scripts/v4/ball_mgr.gd`（`_on_body`、`_settle`）、
`scripts/v4/game.gd`（`_after_shot`、`_live_shot`）。

## Requirements

### Requirement: 一投的計分狀態
連擊 `combo`、彈珠倍率 `ball_mult`、本投總分 `shot_total` 與本投碰撞數 `hits_total` 由同一投的所有球（含分身）共用，
SHALL 在每顆新球開始（`_begin_ball`）與每投結算後（`_after_shot`）歸零（`ball_mult` 回到 1.0）。
`machine_mult` 是整局狀態，開局重設為 1.0。

#### Scenario: 下一顆球重新累積連擊
- **WHEN** 上一投結束時連擊 35
- **THEN** 下一顆球開始時連擊為 0、`ball_mult` 為 1.0

註：目前沒有任何程式會提高 `machine_mult`，它一直是 1.0；`MACHINE_CAP = 1.9` 也沒有被使用。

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
extra  = 洞口零件 pts（沒有洞口為 0）
pmul   = 洞口零件 pocket_mult（預設 1.0）
total  = (raw + base + extra) × ball_mult × pmul × machine_mult
         × 球種 settle_mul × 0.45 ^ splits
```

洞口以 `board.pocket_at(x)` 判定（只認 `shape == "zone"` 的底層零件），x 先夾在 `[FX0+1, FX1-1]`。
`total` 加進 `shot_total`。`ball_mult` 取結算當下的值，所以先落地的球吃不到之後才疊上的倍率。

#### Scenario: 第一層分身落地
- **WHEN** 一顆 `splits == 1`、`raw = 100`、`hits = 5` 的分身落在沒有洞口的位置，`ball_mult = 1.0`
- **THEN** `total = (100 + 70 × 1.3) × 0.45 = 85.95`

註：程式註解、`CLAUDE.md` 與舊 README 寫的是分身 `0.55^depth`（「只算 55%」），實際程式是 `0.45^depth`。
`score_mgr.gd` 檔頭的公式（`24 × (1 + 0.05 × hits)`、倍率 ≤8、機台 ≤2.5）也已過時。

### Requirement: 洞口特殊效果
結算時洞口零件的 `eff` SHALL 生效：
`pocket_chain` 連擊 +6；`pocket_copy` 在 `splits < 2` 且場上少於 6 顆球時，延後於洞口 x、盤面頂端 `FY0 + 40`
生成一顆分身（`splits + 1`，繼承 `used`），速度 `(rand(-220, 220), 600)`。

#### Scenario: 進複製洞
- **WHEN** 拉把發射的球落進複製洞
- **THEN** 盤面頂端掉下一顆 `splits = 1` 的分身，其落地分數 ×0.45

註：複製出來的分身固定是基本珠（`spawn` 沒有傳入球種），不會繼承來源的球種。

### Requirement: 一投入帳與過關
`_after_shot()` SHALL 把 `round(shot_total)` 乘上得分稅 `score_tax`（一般 1.0，魔王「得分稅」0.85）後再取整，
加進 `level_score` 並記錄到 `ball_scores`，`ball_index + 1`。
`level_score >= target` 或球用完（`ball_index >= balls_max`）時 MUST 結束關卡，否則開始下一顆球。

#### Scenario: 第 2 顆球就達標
- **WHEN** 第 2 顆球結算後 `level_score >= target`
- **THEN** 立刻過關，並顯示「用 2/5 顆球提前過關」

### Requirement: 飛行中即時分數
HUD 在飛行中 SHALL 顯示 `shot_total` 加上場上每顆球的暫估值。

#### Scenario: 球還在飛
- **WHEN** 場上有一顆 `raw = 200`、`hits = 10` 的球，`ball_mult = 1.5`
- **THEN** 暫估值為 `(200 + 24 × 1.5) × 1.5 = 354`

註：暫估公式還是舊版的 `24 × (1 + 0.05 × hits)`，也沒算洞口、球種 `settle_mul` 與分身折扣，
所以會和實際落地分數不一致（實際 base 是 `70 × (1 + 0.06 × hits)`）。
