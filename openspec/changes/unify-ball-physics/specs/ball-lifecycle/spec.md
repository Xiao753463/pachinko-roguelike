# Spec Delta

## MODIFIED Requirements

### Requirement: 彈珠剛體
`BallManager.spawn()` SHALL 依球種建立一顆 `RigidBody2D`；場上球數已達 `MAX_BALLS = 6` 時 MUST 回傳 `null` 且不生成。
所有球種的質量與物理材質 MUST 相同，只有半徑依球種；球種資料不得覆寫質量或彈性。
每顆球的狀態存在 node meta：`btype beff br hits raw splits used field_used life idle nudge last_hit trail path settled`，
以及球種專用的 `mark_last web_used fuse_t fuse_on portal_lock`。

#### Scenario: 剛體參數
- **WHEN** 生成任一球種的球
- **THEN** 剛體參數如下表

| 屬性 | 值 |
|---|---|
| 半徑 | 球種 `r`（預設 25） |
| 質量 | `BALL_MASS = 0.8`（全球種相同） |
| `linear_damp` / `angular_damp` | 0.02 / 0.06 |
| `gravity_scale` | `BALL_GRAVITY = 0.82` |
| CCD | `CCD_MODE_CAST_SHAPE` |
| `collision_layer` / `collision_mask` | 1 / 2（只撞中層零件、起始釘、機台框） |
| `max_contacts_reported` | 6 |
| 物理材質 | 預設材質（全球種相同，不覆寫 `physics_material_override`） |

#### Scenario: 不同球種同條件發射
- **WHEN** 以相同盤面、相同力道各發射一顆基本珠與任一特殊球（不觸發任何球種效果）
- **THEN** 兩顆球的質量與材質相同，碰到同一個零件的反彈速度相同

#### Scenario: 資料表寫了質量
- **WHEN** 某筆球種資料帶有 `mass` 或 `mat_bounce` 欄位
- **THEN** `spawn()` 忽略它，仍使用全球種相同的質量與材質

#### Scenario: 球數已滿
- **WHEN** 場上已有 6 顆球時要求分裂或複製
- **THEN** `spawn()` 回傳 `null`，不產生新球，也不觸發分裂特效
