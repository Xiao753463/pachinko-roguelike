## MODIFIED Requirements

### Requirement: 可放置判定
`board.cells_free(layer, cx, cy, w, h, ignore)` SHALL 在下列任一情況回傳 false：
超出盤面 `[0, COLS) × [0, ROWS)`；任一格在右上角軌道弧線區（`cx ≥ COLS − 4` 且 `cy < 10`）；
任一格已被同層其他零件佔用（`ignore` 指定的 idx 除外）。
放置判定 MUST 一律透過 `board.can_place(id, cx, cy, w, h, ignore)`：它等於「`DB.region_fits(id, cy, h)`（佔格列範圍完全在該動物的區域內）」
且「`cells_free(DB.layer_of(id), …)`」。拖曳、移動、自動擺盤與沿球路擺放都呼叫 `can_place`，`move_to` 內部也用它。
擺盤時另外 MUST 檢查 `place_left > 0` 與魔王禁放區 `_ban_blocked`（佔格矩形碰到任一禁區就不行）。

#### Scenario: 軌道弧線區
- **WHEN** 想把零件放在 `cx = 25`、`cy = 3`
- **THEN** 不可放置

#### Scenario: 放錯區域
- **WHEN** 想把海豚（海區）放在第 2 列（天空）的空格
- **THEN** `can_place` 回傳 false，即使該層格子全空

### Requirement: 起始釘
每關開始時系統 SHALL 以種子 `7100 + level × 13` 的 RNG 撒 `randi_range(3, 7) + peg_extra` 顆起始石頭
（魔王「釘子密林」`peg_extra = 8`）：`cx ∈ [0, COLS)`、`cy ∈ [5·GS, 14·GS]`，跳過軌道弧線區，
彼此曼哈頓距離至少 `3·GS`，最多嘗試 600 次。
起始釘以 `place_seed("stone", cx, cy)` 放置（場地石頭，`region = "any"`，見 `part-catalog`「場地石頭」）：
`seed = true`、耐久 `PEG_HP = 4`、生成碰撞體，但 **不佔格線**，所以任何動物都能蓋上去（實體動物會把它取代）。
起始釘不屬於牌庫，換關時也不回收進牌庫；`game.gd` 以 `seed` 旗標（而非 id）判斷一個零件是不是卡片。
耐久與碎裂計分見 `ball-lifecycle`「起始釘耐久」。

#### Scenario: 同一關重玩
- **WHEN** 重新開始同一關
- **THEN** 起始釘的數量與位置完全相同
