# part-catalog Specification

## Purpose
描述零件資料表：欄位結構、三層語意、分類、26 個零件的數值，以及三套起始牌庫（流派）。
資料在 `scripts/v4/part_db.gd`（`PARTS`、`SCHOOLS`、`def()`）。
零件形狀與碰撞體見 `part-geometry`，盤面佔格見 `part-board`，牌庫循環見 `part-deck`，
零件被撞或穿過時的效果見 `ball-lifecycle`（「每零件每球只觸發一次的零件效果」「上下層場效果」「分裂」「傳送門」），
洞口結算見 `ball-scoring`。

## Requirements

### Requirement: 資料驅動的零件表
每種零件 SHALL 是 `PARTS` 裡的一筆資料，新增零件 MUST 只需要加一筆資料（必要時再加進某個 `SCHOOLS[i].deck`），
不得在 `board.gd`、`ball_mgr.gd` 或繪圖程式裡為個別零件 id 寫特例；行為一律由 `shape`、`eff` 與數值欄位決定。

必填欄位：`name tag cat layer w h shape r bounce pts combo eff p rarity cost color desc`。
依形狀或效果可選：`bar_r`（rect／rotor 桿厚）、`poly`（poly 輪廓）、`arc`（arc 參數）、`kick`（kick 推力）、
`spin`、`swing_amp`、`swing_speed`、`blades`（rotor）、`mult_step`（mult／boost）、`pocket_mult`（zone）。

#### Scenario: 新增一種得分釘
- **WHEN** 在 `PARTS` 加一筆 `shape = "circle"`、`layer = 1`、`eff = "score"` 的資料
- **THEN** 它會出現在商店、圖鑑與懸浮說明，碰撞體、外框、計分都自動生效，不需改其他檔案

### Requirement: 查詢一律透過 `DB.def()`
所有模組 SHALL 以 `DB.def(id)` 取得零件資料，MUST NOT 直接讀 `PARTS[id]`。
`def()` 回傳的副本已把 `w`、`h` 乘上網格密度 `G.GS`（目前 2，至少 1），結果快取在 `_scaled`；
未知 id 退回 `peg`。資料表裡的 `w`、`h` 是「設計格」，懸浮說明顯示的尺寸也是設計格（`w/h ÷ GS`）。

#### Scenario: 長條板的實際格數
- **WHEN** 以 `GS = 2` 呼叫 `DB.def("plate")`
- **THEN** 回傳 `w = 6`、`h = 2`，而懸浮說明顯示「3×1格」

#### Scenario: 查詢未知零件
- **WHEN** 以不存在的 id 呼叫 `DB.def()`
- **THEN** 回傳圓釘的資料

### Requirement: 三層語意
`layer` SHALL 是三個值之一，各層的語意固定：

| 值 | 常數 | 名稱 | 語意 |
|---|---|---|---|
| 0 | `L_BOTTOM` | 下層・經過 | 不碰撞；`field` 為穿過觸發的效果帶，`zone` 為結算洞口 |
| 1 | `L_MID` | 中層・碰撞 | **唯一**有物理碰撞體、會計碰撞分的層 |
| 2 | `L_TOP` | 上層・輔助 | 不碰撞；磁力場，或強化與它重疊的中層零件（聚光燈） |

層的顏色 `LAYER_COLOR` 依序為 `#4fd6c0`、`#dbe7f5`、`#c3a0ff`，用在手牌色條、放置特效與預覽。

#### Scenario: 下層零件不擋球
- **WHEN** 球經過一條加速道
- **THEN** 球不會被反彈，只會觸發加速效果

### Requirement: 分類
`cat` SHALL 是給懸浮說明與圖鑑看的分類字串：固定碰撞件、主動彈射件、機械裝置、得分裝置、特殊裝置、
輔助裝置、洞口裝置、經過效果。分類只用於顯示，不影響行為。

#### Scenario: 懸浮說明的分類小標
- **WHEN** 游標停在旋轉靶上
- **THEN** 說明視窗右上角顯示「機械裝置」

註：`part_db.gd` 定義了 `CAT_*` 常數，但 `PARTS` 直接寫字串、沒有引用它們；
聚光燈的「輔助裝置」不在 `CAT_*` 常數中；磁鐵在上層卻歸為「特殊裝置」。

### Requirement: 稀有度與價格欄位
`rarity` SHALL 是 `common`／`rare`／`epic`／`legend` 之一，只用來決定圖鑑與商店卡片的色條顏色；
商店上架不依稀有度加權（見 `ui-shop`「貨架組成」）。`cost` 是商店原價，實際售價 `max(8, round(cost × 0.8))`。

#### Scenario: 傳說零件上架
- **WHEN** 商店洗牌抽到黃金洞口
- **THEN** 它與圓釘有相同的上架機率，標價 `round(320 × 0.8) = 256`

### Requirement: 零件數值表
`PARTS` SHALL 包含下列 26 個零件（w×h 為設計格；— 表示沒有該欄位）。

#### Scenario: 中層零件
- **WHEN** 讀取 `layer = 1` 的零件
- **THEN** 數值如下

| id | 名稱 | cat | shape | w×h | r／bar_r | bounce | pts | combo | eff | 其他 | rarity | cost |
|---|---|---|---|---|---|---|---|---|---|---|---|---|
| peg | 圓釘 | 固定碰撞件 | circle | 1×1 | r 19 | 0.72 | 5 | 1 | score | — | common | 40 |
| peg_big | 大圓釘 | 固定碰撞件 | circle | 1×1 | r 27 | 0.85 | 11 | 1 | score | — | common | 60 |
| plate | 長條板 | 固定碰撞件 | rect | 3×1 | bar_r 13 | 0.70 | 9 | 1 | score | — | common | 60 |
| wedge | 三角板 | 固定碰撞件 | poly | 2×2 | — | 0.92 | 6 | 1 | score | 直角三角 | common | 70 |
| pyramid | 三角尖 | 固定碰撞件 | poly | 2×2 | — | 1.00 | 9 | 2 | score | 等腰三角 | rare | 140 |
| arc_plate | 弧形板 | 固定碰撞件 | arc | 2×2 | — | 0.96 | 8 | 2 | score | r0 0.52／r1 1.0／150° | rare | 150 |
| mushroom | 蘑菇彈擊器 | 主動彈射件 | badge | 1×1 | r 19 | 0.55 | 6 | 2 | kick | kick 430 | rare | 170 |
| spring_kick | 彈簧彈射器 | 主動彈射件 | rect | 2×1 | bar_r 14 | 1.35 | 10 | 1 | kick | kick 620 | rare | 190 |
| rotor | 旋轉靶 | 機械裝置 | rotor | 3×1 | bar_r 19 | 0.52 | 7 | 2 | rotor | spin 1 | rare | 160 |
| lever | 擺動槓桿 | 機械裝置 | rotor | 3×1 | bar_r 13 | 0.60 | 9 | 2 | swing | 擺幅 42°、速度 2.4 | epic | 210 |
| wheel | 轉盤 | 機械裝置 | rotor | 2×2 | bar_r 15 | 0.70 | 8 | 2 | wheel | blades 2、spin -1 | epic | 200 |
| score_target | 得分靶 | 得分裝置 | badge | 2×2 | r 38 | 0.62 | 18 | 1 | score | — | rare | 180 |
| mult_peg | 倍率靶 | 得分裝置 | badge | 2×2 | r 40 | 0.55 | 3 | 1 | mult | mult_step 1.18 | rare | 180 |
| gold_peg | 金幣靶 | 得分裝置 | rect | 2×1 | bar_r 19 | 0.62 | 16 | 1 | score | — | epic | 220 |
| combo_peg | 連擊太陽 | 得分裝置 | badge | 2×2 | r 40 | 0.70 | 5 | 3 | score | — | rare | 150 |
| splitter | 分裂器 | 特殊裝置 | badge | 2×2 | r 40 | 0.72 | 10 | 1 | split | p 0.6 | epic | 260 |
| portal | 傳送門 | 特殊裝置 | badge | 2×2 | r 36 | 0.30 | 12 | 2 | portal | — | legend | 320 |

#### Scenario: 上層與下層零件
- **WHEN** 讀取 `layer = 0` 或 `layer = 2` 的零件
- **THEN** 數值如下（這些零件 `bounce = 0`、不碰撞，`pts` 只對洞口有意義）

| id | 名稱 | 層 | shape | w×h | combo | eff | 參數 | rarity | cost |
|---|---|---|---|---|---|---|---|---|---|
| magnet | 磁鐵 | 上 | field | 3×3 | 0 | magnet | r 118 px、p 1500（引力） | rare | 200 |
| focus | 聚光燈 | 上 | field | 3×3 | 0 | focus | p 1.8（重疊中層分數倍率） | rare | 220 |
| accel | 加速道 | 下 | field | 3×1 | 2 | accel | — | common | 90 |
| decel | 減速帶 | 下 | field | 3×1 | 0 | decel | — | common | 90 |
| boost | 倍率帶 | 下 | field | 2×1 | 1 | boost | mult_step 1.10 | rare | 170 |
| hole_1 | 獎勵洞 | 下 | zone | 2×1 | 0 | pocket | pts 90、pocket_mult 1.0 | common | 60 |
| hole_copy | 複製洞 | 下 | zone | 2×1 | 0 | pocket_copy | pts 60、pocket_mult 1.0、p 0.5 | epic | 260 |
| hole_chain | 連鎖洞 | 下 | zone | 2×1 | 0 | pocket_chain | pts 140、pocket_mult 1.5 | rare | 180 |
| hole_gold | 黃金洞口 | 下 | zone | 3×1 | 0 | pocket | pts 160、pocket_mult 2.0 | legend | 320 |

註：資料與實際行為的出入——
- 下層 `field` 的 `combo` 欄位不被讀取；加速道、倍率帶的連擊 +2／+1 寫死在 `ball_mgr._apply_fields`。
- 複製洞的 `p = 0.5` 沒有被讀取，進洞一定複製（受 `splits < 2` 與場上 ≤6 顆限制）；描述「每投最多 +1 顆」也與實際上限不符。
- 分裂器描述「每投最多 +2 顆」，實際限制是分裂深度 ≤2 層與場上 ≤6 顆，不是每投次數。
- 磁鐵的引力半徑 118 px 是固定像素，不隨 `GS` 縮放，遠大於它 6×6 格（約 122 px 寬）佔格框的一半。

### Requirement: 起始流派牌庫
`SCHOOLS` SHALL 定義三套起始牌庫，開局依選擇的流派以 `DB.deck_for(id)` 取得牌庫副本（未知 id 退回第一套）：

| id | 名稱 | tag | 牌庫 |
|---|---|---|---|
| nail | 鋼釘流 | 密度 | 圓釘 ×3、大圓釘 ×3、三角板 ×2（8 張） |
| split | 分裂流 | 增殖 | 分裂器 ×1、圓釘 ×3、蘑菇彈擊器 ×1（5 張） |
| mult | 倍率流 | 倍數 | 得分靶 ×2、倍率靶 ×2、圓釘 ×3（7 張） |

#### Scenario: 選分裂流開局
- **WHEN** 玩家在封面選分裂流
- **THEN** 牌庫是 5 張：1 張分裂器、3 張圓釘、1 張蘑菇彈擊器

註：零件表沒有「唯一」欄位，商店買零件一律加兩張（見 `part-deck`），同一種零件可以有多張。
`CLAUDE.md` 的「Unique parts must never duplicate」指的是同一張卡在循環中不得被複製，規則見 `part-deck`。
