# Spec Delta

## MODIFIED Requirements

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
