# ball-lifecycle Specification

## Purpose
描述彈珠離開軌道後的生命週期：剛體設定、與零件／起始釘的碰撞、上下層場效果、
分裂與傳送、卡球救援、結束判定、金幣收集、路徑紀錄與拖尾。計分公式見 `ball-scoring`，
各球種的個別行為見 `ball-types`。
實作位置：`scripts/v4/ball_mgr.gd`，回呼（`on_*`）與金幣在 `scripts/v4/game.gd`。

## Requirements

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

### Requirement: 物理回呼內不得增刪節點
碰撞回呼（`body_entered`）中需要新增節點的行為（分裂、傳送、洞口複製）SHALL 以 `call_deferred` 延到下一幀執行；
延後執行時若來源球已失效或已結算，MUST 放棄該行為。

#### Scenario: 延後分裂時球已落地
- **WHEN** 分裂在回呼中被排程，但下一幀執行前來源球已 `settled`
- **THEN** 不產生分身

### Requirement: 中層零件碰撞判定
球只對 `L_MID` 層、仍存活的零件計算碰撞。同一顆球對同一零件 SHALL 有 110 ms 的冷卻；
計分前 MUST 檢查兩個上限：單球 `HITS_CAP = 70` 次、單投（含所有分裂球）`SHOT_HIT_CAP = 96` 次，
任一達到就整次碰撞不計分、也不觸發任何球種或零件效果（物理反彈照常）。

#### Scenario: 冷卻內重複接觸
- **WHEN** 同一顆球在 110 ms 內再次碰到同一零件
- **THEN** 這次接觸被忽略

#### Scenario: 單投碰撞上限
- **WHEN** 本投累計碰撞已達 96 次
- **THEN** 之後所有球的碰撞都不再加分、加連擊或觸發效果

### Requirement: 每零件每球只觸發一次的零件效果
零件的 `eff` 效果對同一顆球 SHALL 只觸發一次（以 meta `used` 記錄零件 idx）；
分裂與複製出的分身 MUST 繼承來源球 `used` 的複本。零件效果如下（`leap` 見「海豚躍起」）：

| `eff` | 效果 |
|---|---|
| `mult` | `ball_mult ×= mult_step`（預設 1.4），上限 `BALL_MULT_CAP = 2.2` |
| `split` | 機率 `p` 且 `splits < 2` 時延後分裂 |
| `kick` | 沿「零件中心 → 球」方向加速度 `kick`（預設 400） |
| `swing` | 切線 `260` + 法線 `120` |
| `wheel` | 切線 `220 × 旋轉方向` + 法線 `90` |
| `rotor` | 沿「目前速度的垂直方向」加 `210 × 旋轉方向` |
| `portal` | 延後傳送（見傳送門需求） |

基本計分（`ball-scoring`）與球種的碰撞行為（`ball-types`）不受此限，每次有效碰撞都發生。

#### Scenario: 第二次撞同一個倍率釘
- **WHEN** 一顆球第二次撞到同一個 `mult` 零件
- **THEN** 照常計分，但 `ball_mult` 不再提高

#### Scenario: 分身繼承已觸發紀錄
- **WHEN** 球撞過倍率釘 A 之後分裂
- **THEN** 分身撞到 A 時不會再觸發倍率

### Requirement: 海豚躍起
`eff = "leap"` 的零件（海豚）SHALL 在被撞時把球速直接設為 `(side × 160 + v.x × 0.3, −leap)`：
`side` 為球在零件中心右側 ? +1 : −1，`leap` 預設 780；之後呼叫 `host.on_leap(ball, 零件中心)` 播水花。
這個效果屬於「每零件每球只觸發一次的零件效果」，同一顆球只觸發一次。

#### Scenario: 海豚把球拋上去
- **WHEN** 一顆以 `(0, 300)` 下落的球從海豚右側撞上海豚
- **THEN** 球速變成 `(160, −780)`
- **AND** 同一顆球再撞同一隻海豚時不再被拋起；拋回陸區的球仍受每球 70 次、每投 96 次碰撞與 10 秒壽命上限約束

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

### Requirement: 分裂
分裂 SHALL 在來源球位置附近（x ±12、y -2）生成分身：速度為來源 `× 0.72` 加上 `x ±160, y -40..90` 的隨機量，
顏色 `#8ee6c8`，`splits = 來源 + 1`，繼承球種與 `used` 複本。分裂深度 MUST NOT 超過 2 層。

#### Scenario: 第二層分身不能再分裂
- **WHEN** 一顆 `splits == 2` 的分身撞到分裂零件
- **THEN** 不產生新分身

### Requirement: 傳送門
傳送 SHALL 在下一幀執行，且同一顆球 260 ms 內不能重複傳送。目的地是第一個「其他且存活」的傳送門；
沒有配對時在盤面上方 `x ∈ [FX0+80, FX1-80]`、`y ∈ [FY0+120, FY0+320]` 隨機挑一點。
球被放到目的地上方 46 px，速度大小 `max(|v|, 700)`、方向在 60°～120°（朝下）隨機。

#### Scenario: 只有一個傳送門
- **WHEN** 盤面上只有一個傳送門而球撞到它
- **THEN** 球被傳送到盤面上方的隨機位置，並往下射出

### Requirement: 卡球救援
球速低於 `IDLE_SPEED = 14` px/s 累計超過 `IDLE_LIMIT = 0.6` 秒時，系統 SHALL 推球一下：
`v += (rand(-210, 210), -230)`。第 5 次（超過 `MAX_NUDGE = 4`）卡住時 MUST 直接以「停止」結算。

#### Scenario: 球卡在兩個零件之間
- **WHEN** 球幾乎靜止超過 0.6 秒
- **THEN** 被往上推一下並顯示洋紅圓圈
- **AND** 同一顆球第 5 次卡住時直接結算

### Requirement: 結束判定
每物理幀系統 SHALL 依序檢查並結算球：
1. `y >= LAND_Y - r` 且 `x < FX1 + 4` → 落地（洞口）
2. 力道不足退回（見 `ball-launch`）
3. 壽命 `> LIFE = 10` 秒（含軌道時間），或 `x < FX0 - 40`、`x > FX1 + 60`、`y > VIEW_H + 40` → 出界
4. 卡球救援超過上限 → 停止

三種結算原因的計分方式相同，洞口以結算當下的 x（夾在盤面內）判定。

#### Scenario: 球飛滿 10 秒
- **WHEN** 球的壽命超過 10 秒仍未落地
- **THEN** 在目前位置結算，以該 x 找下方洞口

### Requirement: 一投的結束
發射後狀態為 `flying`；場上沒有存活的球時 SHALL 進入 `settle`，再等 1.2 秒（期間仍可收金幣）後呼叫 `_after_shot()`
結算這一投並換下一顆球或結束關卡。

#### Scenario: 最後一顆分身落地
- **WHEN** 這一投的所有球（含分身）都已結算
- **THEN** 1.2 秒後本投分數併入關卡分數，`ball_index + 1`

### Requirement: 金幣收集
`flying` 與 `settle` 狀態下，任何未結算的球與金幣距離 `<= r + 13` 時 SHALL 收下金幣：
`coin_total` 與 `coin_taken` 加上面額（金幣珠撿到 ×2），連擊 +1。

#### Scenario: 金幣珠撿金幣
- **WHEN** 金幣珠碰到面額 3 的金幣
- **THEN** 得到 6 金幣，並顯示「金幣珠！+6 金幣」

### Requirement: 球路紀錄
離開軌道後的球 SHALL 每移動 10 px 記錄一點，最多保留 220 點。球結算時，若路徑至少 4 點，
系統 MUST 用它取代 `shot_paths`（只保留最後一顆結算的球），供球路預覽（P 鍵）與測試 AI `auto_build` 使用。

#### Scenario: 分裂投的球路預覽
- **WHEN** 一投有 3 顆分身先後落地
- **THEN** 球路預覽只顯示最後落地那顆的路徑

### Requirement: 連擊拖尾
每幀系統 SHALL 依連擊階級 `tier`（連擊 ≥10／20／30／50 → 1／2／3／4）畫拖尾：
拖尾長度 `10 + 9 × tier` 點，顏色從藍 `#7fd4ff` 到黃、橘、紅、白黃；`tier >= 1` 時球身外圈脈動並沿拖尾冒火焰粒子。

#### Scenario: 連擊破 20
- **WHEN** 本投連擊達到 20
- **THEN** 拖尾變橘色、長度 28 點，拖尾後段也開始冒火
