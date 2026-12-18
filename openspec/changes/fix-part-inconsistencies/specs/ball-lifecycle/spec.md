# Spec Delta

## RENAMED Requirements

- FROM: `### Requirement: 起始釘與路障耐久`
- TO: `### Requirement: 起始釘耐久`

## MODIFIED Requirements

### Requirement: 彈珠剛體
`BallManager.spawn()` SHALL 依球種建立一顆 `RigidBody2D`；場上球數已達 `MAX_BALLS = 6` 時 MUST 回傳 `null` 且不生成。
每顆球的狀態存在 node meta：`btype br hits raw splits used field_used life idle nudge last_hit trail path settled`，
以及球種專用的 `oil_last web_used fuse_t fuse_on portal_lock`。

#### Scenario: 剛體參數
- **WHEN** 生成任一球種的球
- **THEN** 剛體參數如下表

| 屬性 | 值 |
|---|---|
| 半徑 | 球種 `r`（預設 25） |
| 質量 | 球種 `mass`（預設 0.8） |
| `linear_damp` / `angular_damp` | 0.02 / 0.06 |
| `gravity_scale` | `BALL_GRAVITY = 0.82` |
| CCD | `CCD_MODE_CAST_SHAPE` |
| `collision_layer` / `collision_mask` | 1 / 2（只撞中層零件、起始釘、機台框） |
| `max_contacts_reported` | 6 |
| 物理材質 | 球種有 `mat_bounce` 時：`bounce = clamp(mat_bounce, 0, 1.05)`、`friction = 0.12`；否則用預設材質 |

#### Scenario: 球數已滿
- **WHEN** 場上已有 6 顆球時要求分裂或複製
- **THEN** `spawn()` 回傳 `null`，不產生新球，也不觸發分裂特效

### Requirement: 起始釘耐久
起始圓釘（`seed` 且有 `hp`）是會計分的中層零件，每次有效碰撞 SHALL 扣球種 `peg_chip` 點耐久（一般 1、刀珠 2），
歸零碎掉時這顆球 `raw += 45`、連擊 +2。

#### Scenario: 刀珠擊碎起始釘
- **WHEN** 刀珠撞到剩 2 點耐久的起始釘
- **THEN** 該釘碎掉，球的 `raw` 加上碰撞分再加 45

### Requirement: 上下層場效果
每物理幀系統 SHALL 對每顆球套用 `board.fields()` 的場：
磁力場在半徑 `r` 內（且距離 > 8）施加 `p × (1 - dist / r)` 的向心力，每幀持續；
其餘場以零件佔用矩形（外擴 2 px）判定，對同一顆球只觸發一次（meta `field_used`）。
觸發時連擊 MUST 加上場零件資料的 `combo`（加速道 2、減速帶 0、倍率帶 1），不得寫死在程式裡。

| `eff` | 效果 |
|---|---|
| `accel` | `v = v × 1.10 + (0, 260)`，連擊 + `combo` |
| `decel` | `v ×= 0.62`，連擊 + `combo` |
| `boost` | `ball_mult ×= mult_step`（預設 1.10，上限 2.2），連擊 + `combo` |

#### Scenario: 球穿過加速場
- **WHEN** 球第一次進入加速場的矩形
- **THEN** 速度乘 1.10 並往下加 260，連擊 +2
- **AND** 同一顆球再次進入同一個加速場時沒有效果

#### Scenario: 調整加速道連擊
- **WHEN** 把加速道資料的 `combo` 改成 3
- **THEN** 球穿過時連擊 +3，說明視窗也顯示「連擊 +3」
