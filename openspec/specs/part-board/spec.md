# part-board Specification

## Purpose
描述盤面上的零件狀態：零件陣列與索引、三層佔格、可放置判定、放置／移動／移除、起始釘、
聚光燈強化、場與洞口查詢、擊退偏移。
實作位置：`scripts/v4/board.gd`，以及 `scripts/v4/game.gd` 的 `_seed_pegs`、`_ban_blocked`、`_relocate_coins_under`、
`_update_knockback`、`on_ball_hit`。拖曳操作的 UI 見 `ui-build-controls`，禁放區的產生見魔王關相關規格。

## Requirements

### Requirement: 零件陣列與穩定索引
盤面上的每個零件 SHALL 是 `board.parts` 裡的一個字典：
`id idx layer cx cy cw ch rot card seed boost spin`（起始釘另有 `hp hp_max hit_t`，被撞過另有 `off hit_t`）。
`idx` 等於它在陣列中的位置，給定後 MUST NOT 改變；移除零件只把 `layer` 設為 −1（`alive()` 為 false），
不從陣列刪除，所以手牌、球的 `used`／`last_hit` 紀錄都能安全地指向同一個索引。
`board.reset()`（換關時）才清空整個陣列、佔格與所有物理本體。

#### Scenario: 移除後索引不變
- **WHEN** 移除 idx 3 的零件，再放一個新零件
- **THEN** 新零件的 idx 是 `parts.size()`（不重用 3），舊的 idx 3 仍在陣列中但 `layer = -1`

### Requirement: 三層獨立佔格
每層 SHALL 有自己的佔格表 `occ[layer]`（`Vector2i → idx`）。同一層的格子互斥，不同層可以重疊，
所以一個中層零件上可以同時蓋一個上層聚光燈、底下再鋪一條下層加速道。
零件佔用的範圍是以左上角 `(cx, cy)`、佔格框 `(cw, ch)`（見 `part-geometry`「佔格框」）構成的矩形。

#### Scenario: 不同層疊放
- **WHEN** 在同一塊區域依序放下加速道（下層）、得分靶（中層）、聚光燈（上層）
- **THEN** 三個都放得下

#### Scenario: 同層重疊
- **WHEN** 想把圓釘放在另一個中層零件的佔格內
- **THEN** 不可放置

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

### Requirement: 洞口貼底
`zone` 形狀的零件 SHALL 一律放在最底列：拖曳時 `cy` 強制為 `ROWS − ch`，自動擺盤也只考慮這一列。

#### Scenario: 拖曳洞口到盤面中間
- **WHEN** 把黃金洞口拖到盤面中央
- **THEN** 預覽與放置位置都貼在最底列，只有 x 跟著游標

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

### Requirement: 移動
擺盤時拿起既有零件 SHALL 先 `place_unoccupy(idx)`：釋放佔格與物理本體，並把 `cx` 設為 −99。
放開時 `move_to(idx, cx, cy, rot)` 以 `ignore = idx` 檢查新位置，合法就重新佔格、生成本體（中層時也清除新位置的起始釘）；
不合法時呼叫端用原位置再 `move_to` 一次放回。移動不消耗 `place_left`。

#### Scenario: 在原地旋轉
- **WHEN** 拿起長條板、轉 90° 後放回原位
- **THEN** 佔格框從 5×2 變成 2×5，零件以新角度留在原位（若新佔格合法）

註：移動中途若遊戲以其他方式結束拖曳，零件會停在 `cx = -99` 且沒有本體與佔格；目前只有 `_on_release` 會收尾。

### Requirement: 移除
`board.remove_idx(idx)` SHALL 釋放佔格、釋放物理本體（並從 `rotors` 移除）、把 `layer` 設為 −1，再重算聚光燈強化。
已移除的零件再次呼叫沒有效果。

#### Scenario: 移除聚光燈
- **WHEN** 移除一盞蓋在得分靶上的聚光燈
- **THEN** 它的佔格被釋放，得分靶的 `boost` 回到 1.0

註：玩家沒有拆除已放置零件的操作（右鍵在 v4.37 移除），`remove_idx` 只在起始釘碎掉或被中層零件蓋掉時使用。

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

### Requirement: 聚光燈強化
每次放置、移動或移除零件後，系統 SHALL 重算所有零件的 `boost`：先全部設為 1.0，
再對每個存活的上層 `eff == "focus"` 零件，把與它佔格矩形相交的每個存活中層零件 `boost ×= p`（1.8）。
多盞聚光燈重疊時效果相乘。`boost` 乘在碰撞分上（見 `ball-scoring`「碰撞分」）。
相交判定用 `Rect2.intersects`，只有邊相貼不算。

#### Scenario: 兩盞聚光燈蓋同一個得分靶
- **WHEN** 兩盞聚光燈的佔格框都和同一個得分靶重疊
- **THEN** 得分靶 `boost = 1.8 × 1.8 = 3.24`

#### Scenario: 起始釘
- **WHEN** 聚光燈蓋在起始釘上
- **THEN** 起始釘也是中層零件，同樣得到加成

註：聚光燈也列在 `board.fields()` 裡，球進入時會記一次 `field_used` 並呼叫 `on_field_trigger`，但沒有物理或計分效果。

### Requirement: 場與洞口查詢
`board.fields()` SHALL 回傳所有存活、非中層、`shape == "field"` 的零件（上層磁鐵、聚光燈，下層加速、減速、倍率帶）。
`board.pocket_at(x)` SHALL 只在存活的下層 `shape == "zone"` 零件中，回傳第一個佔格矩形 x 範圍包含 `x` 的零件，沒有則回傳空字典；
`field` 形狀的效果帶 MUST NOT 被當成洞口。

#### Scenario: 倍率帶不是洞口
- **WHEN** 球落地的 x 位置正上方只有一條倍率帶
- **THEN** `pocket_at` 回傳空字典，結算沒有洞口加成

### Requirement: 擊退偏移
零件被有效碰撞時，系統 SHALL 在 `p.off` 加上「球速方向 × 7.5 px」，長度上限 11 px，
之後每幀以 `exp(−13 × delta)` 衰減，小於 0.4 px 歸零。這是純視覺效果：
物理、佔格、聚光燈、洞口判定 MUST 使用不含偏移的 `raw_rect_of`／`raw_center_of`；
繪製與滑鼠點選使用含偏移的 `rect_of`／`center_of`。

#### Scenario: 連續被撞
- **WHEN** 一個圓釘在短時間內被撞很多次
- **THEN** 視覺上最多偏移 11 px，碰撞體位置完全不動

註：場效果的矩形判定（`ball_mgr._apply_fields`）與磁力中心用的是含偏移的 `rect_of`／`center_of`；
目前只有中層零件會被擊退，所以實際上沒有差別。
