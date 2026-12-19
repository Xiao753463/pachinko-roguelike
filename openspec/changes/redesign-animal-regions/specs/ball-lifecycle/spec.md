## MODIFIED Requirements

### Requirement: 每零件每球只觸發一次的零件效果
零件的 `eff` 效果對同一顆球 SHALL 只觸發一次（以 meta `used` 記錄零件 idx）；
分裂與複製出的分身 MUST 繼承來源球 `used` 的複本。零件效果如下：

| `eff` | 效果 |
|---|---|
| `mult` | `ball_mult ×= mult_step`（預設 1.4），上限 `BALL_MULT_CAP = 2.2` |
| `split` | 機率 `p` 且 `splits < 2` 時延後分裂 |
| `kick` | 沿「零件中心 → 球」方向加速度 `kick`（預設 400） |
| `swing` | 切線 `260` + 法線 `120` |
| `wheel` | 切線 `220 × 旋轉方向` + 法線 `90` |
| `rotor` | 沿「目前速度的垂直方向」加 `210 × 旋轉方向` |
| `leap` | 速度直接設為 `(side × 160 + v.x × 0.3, −leap)`，`side` 為球在零件中心右側 ? +1 : −1，`leap` 預設 780；之後呼叫 `host.on_leap(ball, 零件中心)` 播水花 |
| `portal` | 延後傳送（見傳送門需求） |

碰撞的基本計分（`ball-scoring`）與球種的每次碰撞行為（`ball-types`）不受這條限制，每次有效碰撞都會發生。
`leap` 把球從海區拋回陸區，受既有的每球 70 次、每投 96 次碰撞與 10 秒壽命上限約束。

#### Scenario: 第二次撞同一個倍率釘
- **WHEN** 一顆球第二次撞到同一個 `mult` 零件
- **THEN** 照常計分，但 `ball_mult` 不再提高

#### Scenario: 分身繼承已觸發紀錄
- **WHEN** 球撞過倍率釘 A 之後分裂
- **THEN** 分身撞到 A 時不會再觸發倍率

#### Scenario: 海豚把球拋上去
- **WHEN** 一顆以 `(0, 300)` 下落的球從海豚右側撞上海豚
- **THEN** 球速變成 `(160, −780)`；同一顆球再撞同一隻海豚時不再被拋起
