# Spec Delta

## MODIFIED Requirements

### Requirement: 移除
`board.remove_idx(idx)` SHALL 釋放佔格、釋放物理本體（並從 `rotors` 移除）、把 `layer` 設為 −1，再重算聚光燈強化。
已移除的零件再次呼叫沒有效果。

#### Scenario: 移除聚光燈
- **WHEN** 移除一盞蓋在得分靶上的聚光燈
- **THEN** 它的佔格被釋放，得分靶的 `boost` 回到 1.0

註：玩家沒有拆除已放置零件的操作（右鍵在 v4.37 移除），`remove_idx` 只在起始釘碎掉或被中層零件蓋掉時使用。

### Requirement: 起始釘
每關開始時系統 SHALL 以種子 `7100 + level × 13` 的 RNG 撒 `randi_range(3, 7) + peg_extra` 顆起始圓釘
（魔王「釘子密林」`peg_extra = 8`）：`cx ∈ [0, COLS)`、`cy ∈ [5·GS, 14·GS]`，跳過軌道弧線區，
彼此曼哈頓距離至少 `3·GS`，最多嘗試 600 次。
起始釘以 `place_seed("peg", cx, cy)` 放置：`seed = true`、耐久 `PEG_HP = 4`、生成碰撞體，但 **不佔格線**，
所以任何零件都能蓋上去（中層零件會把它取代）。起始釘不屬於牌庫，換關時也不回收進牌庫。
耐久與碎裂計分見 `ball-lifecycle`「起始釘耐久」。

#### Scenario: 同一關重玩
- **WHEN** 重新開始同一關
- **THEN** 起始釘的數量與位置完全相同
