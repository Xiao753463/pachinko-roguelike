# Spec Delta

## MODIFIED Requirements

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

### Requirement: 落地結算
球結算時 SHALL 計算：

```
base   = 70 × (1 + 0.06 × hits)
extra  = 洞口零件 pts（沒有洞口為 0）
pmul   = 洞口零件 pocket_mult（預設 1.0）
total  = (raw + base + extra) × ball_mult × pmul
         × 球種 settle_mul × 0.45 ^ splits
```

洞口以 `board.pocket_at(x)` 判定（只認 `shape == "zone"` 的底層零件），x 先夾在 `[FX0+1, FX1-1]`。
`total` 加進 `shot_total`。`ball_mult` 取結算當下的值，所以先落地的球吃不到之後才疊上的倍率。
分身折扣 MUST 是 `0.45 ^ splits`，程式註解與專案文件 MUST 寫同一個值。

#### Scenario: 第一層分身落地
- **WHEN** 一顆 `splits == 1`、`raw = 100`、`hits = 5` 的分身落在沒有洞口的位置，`ball_mult = 1.0`
- **THEN** `total = (100 + 70 × 1.3) × 0.45 = 85.95`

#### Scenario: 第二層分身落地
- **WHEN** 一顆 `splits == 2`、`raw = 0`、`hits = 0` 的分身落在沒有洞口的位置，`ball_mult = 1.0`
- **THEN** `total = 70 × 0.45² = 14.175`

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

### Requirement: 飛行中即時分數
HUD 在飛行中 SHALL 顯示 `shot_total` 加上場上每顆球的暫估值；暫估值 MUST 與該球「現在在沒有洞口的位置落地」
會得到的分數相同，也就是使用落地結算的公式，但 `extra = 0`、`pmul = 1`。

#### Scenario: 球還在飛
- **WHEN** 場上有一顆 `raw = 200`、`hits = 10` 的基本珠（`splits = 0`），`ball_mult = 1.5`
- **THEN** 暫估值為 `(200 + 70 × 1.6) × 1.5 = 468`

#### Scenario: 落在無洞口位置時與暫估一致
- **WHEN** 一顆球在沒有洞口的位置落地，且落地前最後一幀到結算之間 `raw`、`hits`、`ball_mult` 都沒有變化
- **THEN** 那一幀 HUD 顯示的暫估值與實際加進 `shot_total` 的分數相同
