# Spec Delta

## MODIFIED Requirements

### Requirement: 可放置判定
`board.cells_free(layer, cx, cy, w, h, ignore)` SHALL 在下列任一情況回傳 false：
超出盤面 `[0, COLS) × [0, ROWS)`；任一格在右上角軌道弧線區（`cx ≥ COLS − 4` 且 `cy < 10`）；
任一格已被同層其他零件佔用（`ignore` 指定的 idx 除外）。
擺盤時另外 MUST 檢查 `place_left > 0` 與魔王禁放區 `_ban_blocked`（佔格矩形碰到任一禁區就不行）。

#### Scenario: 軌道弧線區
- **WHEN** 想把零件放在 `cx = 25`、`cy = 3`
- **THEN** 不可放置

### Requirement: 放置
`board.place(id, cx, cy, rot, card)` SHALL 依序：以 `foot(id, rot)` 算佔格、建立零件字典
（`spin = 資料 spin（預設 1）×（(cx + cy) 為偶數 ? +1 : −1）`）、
中層時移除被蓋到的起始釘、寫入佔格、中層時生成物理本體、重算聚光燈強化，最後回傳 idx。
`place()` 本身不檢查合法性，呼叫端 MUST 先用 `cells_free` 判定。
放下後 `game.gd` 把被零件蓋住的金幣挪到空位。

#### Scenario: 蓋在起始釘上
- **WHEN** 中層零件的佔格矩形與某個起始釘的矩形重疊
- **THEN** 該起始釘被移除，新零件放下

#### Scenario: 下層零件不清起始釘
- **WHEN** 在起始釘所在位置放一條加速道
- **THEN** 起始釘保留，兩者共存

#### Scenario: 旋轉方向
- **WHEN** 旋轉靶（資料 `spin = 1`）放在 `(cx + cy)` 為奇數的位置
- **THEN** `p.spin = -1`，逆向旋轉

## REMOVED Requirements

### Requirement: 路障（未啟用）
**Reason**: `seed_obstacles` 從來沒有被呼叫，路障不會出現在遊戲中（v4 起由可破壞的起始釘取代）。
**Migration**: 無。需要可破壞的障礙時使用起始釘（`place_seed`）。
