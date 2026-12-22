# part-catalog Specification

## Purpose
描述零件（動物）資料表：欄位結構、海陸空放置區域、三層本體語意、分類、外觀資料、29 隻動物與場地石頭的數值，以及三套起始牌庫（流派）。
資料在 `scripts/v4/part_db.gd`（`PARTS`、`SCHOOLS`、`def()`）。
零件形狀與碰撞體見 `part-geometry`，盤面佔格見 `part-board`，牌庫循環見 `part-deck`，
零件被撞或穿過時的效果見 `ball-lifecycle`（「每零件每球只觸發一次的零件效果」「上下層場效果」「分裂」「傳送門」），
洞口結算見 `ball-scoring`。

## Requirements

### Requirement: 資料驅動的零件表
每種零件（動物）SHALL 是 `PARTS` 裡的一筆資料，新增動物 MUST 只需要加一筆資料（必要時再加進某個 `SCHOOLS[i].deck`），
不得在 `board.gd`、`ball_mgr.gd` 或繪圖程式裡為個別零件 id 寫特例；行為一律由 `shape`、`eff` 與數值欄位決定，
外觀由 `look` 決定，放置區域由 `region` 決定。

必填欄位：`name tag cat region layer w h shape r bounce pts combo eff p rarity cost color look desc`。
依形狀或效果可選：`bar_r`（rect／rotor 桿厚）、`poly`（poly 輪廓）、`arc`（arc 參數）、`kick`（kick 推力）、
`spin`、`swing_amp`、`swing_speed`、`blades`（rotor）、`mult_step`（mult／boost）、`pocket_mult`（zone）、`leap`（leap 拋起速度）、
`wild`（場地物件，不是卡片）。

#### Scenario: 新增一種得分釘
- **WHEN** 在 `PARTS` 加一筆 `shape = "circle"`、`layer = 1`、`eff = "score"`、`region = "land"` 的資料
- **THEN** 它會出現在商店、圖鑑與懸浮說明，碰撞體、外框、計分與陸區放置限制都自動生效，不需改其他檔案

### Requirement: 查詢一律透過 `DB.def()`
所有模組 SHALL 以 `DB.def(id)` 取得零件資料，MUST NOT 直接讀 `PARTS[id]`。
`def()` 回傳的副本已把 `w`、`h` 乘上網格密度 `G.GS`（目前 2，至少 1），結果快取在 `_scaled`；
未知 id 退回 `stone`。資料表裡的 `w`、`h` 是「設計格」，懸浮說明顯示的尺寸也是設計格（`w/h ÷ GS`）。

#### Scenario: 長條板的實際格數
- **WHEN** 以 `GS = 2` 呼叫 `DB.def("turtle")`（烏龜，3×1 長條）
- **THEN** 回傳 `w = 6`、`h = 2`，而懸浮說明顯示「3×1格」

#### Scenario: 查詢未知零件
- **WHEN** 以不存在的 id 呼叫 `DB.def()`
- **THEN** 回傳石頭的資料

### Requirement: 三層語意
`layer` SHALL 是三個值之一，代表動物的「本體」，與放置區域（`region`）無關；各層的語意固定：

| 值 | 常數 | 本體名稱 | 語意 |
|---|---|---|---|
| 0 | `L_BOTTOM` | 穿過 | 不碰撞；`field` 為穿過觸發的效果帶（雁群、蝸牛、沙丁魚群），`zone` 為結算洞口 |
| 1 | `L_MID` | 實體 | **唯一**有物理碰撞體、會計碰撞分的層 |
| 2 | `L_TOP` | 光環 | 不碰撞；吸力場（老鷹），或強化與它重疊的實體動物（貓頭鷹） |

本體名稱 `LAYER_NAME = ["穿過", "實體", "光環"]` 用在懸浮說明；佔格依 layer 互斥、不同 layer 可疊放（見 `part-board`）。
手牌色條、放置特效與預覽改用區域顏色（`region_color`），不再有層顏色。

#### Scenario: 下層零件不擋球
- **WHEN** 球經過一群雁群
- **THEN** 球不會被反彈，只會觸發加速效果

### Requirement: 分類
`cat` SHALL 是給懸浮說明與圖鑑看的分類字串，MUST 以 `part_db.gd` 的 `CAT_*` 常數填寫：
`CAT_FIXED` 固定碰撞件、`CAT_BUMPER` 主動彈射件、`CAT_MACHINE` 機械裝置、`CAT_SCORE` 得分裝置、
`CAT_SPECIAL` 特殊裝置、`CAT_AUX` 輔助裝置、`CAT_POCKET` 洞口裝置、`CAT_FIELD` 經過效果。分類只用於顯示，不影響行為。

#### Scenario: 懸浮說明的分類小標
- **WHEN** 游標停在蜂鳥上
- **THEN** 說明視窗右上角顯示「機械裝置」

### Requirement: 稀有度與價格欄位
`rarity` SHALL 是 `common`／`rare`／`epic`／`legend` 之一，只用來決定圖鑑與商店卡片的色條顏色；
商店上架不依稀有度加權（見 `ui-shop`「貨架組成」）。`cost` 是商店原價，實際售價 `max(8, round(cost × 0.8))`。

#### Scenario: 傳說零件上架
- **WHEN** 商店洗牌抽到鯨魚
- **THEN** 它與刺蝟有相同的上架機率，標價 `round(320 × 0.8) = 256`

### Requirement: 零件數值表
`PARTS` SHALL 包含下列 29 隻動物與場地石頭（w×h 為設計格；— 表示沒有該欄位）。
欄位的值都必須有程式讀取；穿過層 `field` 的 `combo` 是穿過時加的連擊。
除了新增的刺蝟、海膽、海豚與犰狳的 `pts`（11 → 13），數值沿用 v4.38 對應零件。

#### Scenario: 中層零件
- **WHEN** 讀取 `layer = 1`（實體）的動物
- **THEN** 數值如下

| id | 名稱 | 區域 | shape | w×h | r／bar_r | bounce | pts | combo | eff | 其他 | rarity | cost |
|---|---|---|---|---|---|---|---|---|---|---|---|---|
| sparrow | 麻雀 | 空 | circle | 1×1 | r 19 | 0.72 | 5 | 1 | score | — | common | 40 |
| parrot | 鸚鵡 | 空 | badge | 2×2 | r 40 | 0.7 | 5 | 3 | score | — | rare | 150 |
| woodpecker | 啄木鳥 | 空 | badge | 1×1 | r 19 | 0.55 | 6 | 2 | kick | kick 430 | rare | 170 |
| hummingbird | 蜂鳥 | 空 | rotor | 3×1 | bar_r 19 | 0.52 | 7 | 2 | rotor | spin 1 | rare | 160 |
| peacock | 孔雀 | 空 | badge | 2×2 | r 40 | 0.55 | 3 | 1 | mult | mult_step 1.18 | rare | 180 |
| bat | 蝙蝠 | 空 | poly | 2×2 | — | 1.0 | 9 | 2 | score | — | rare | 140 |
| hedgehog | 刺蝟 | 陸 | circle | 1×1 | r 19 | 0.72 | 5 | 1 | score | — | common | 40 |
| armadillo | 犰狳 | 陸 | circle | 1×1 | r 27 | 0.85 | 13 | 1 | score | — | common | 60 |
| turtle | 烏龜 | 陸 | rect | 3×1 | bar_r 13 | 0.7 | 9 | 1 | score | — | common | 60 |
| rhino | 犀牛 | 陸 | poly | 2×2 | — | 0.92 | 6 | 1 | score | — | common | 70 |
| snake | 蛇 | 陸 | arc | 2×2 | — | 0.96 | 8 | 2 | score | — | rare | 150 |
| kangaroo | 袋鼠 | 陸 | rect | 2×1 | bar_r 14 | 1.35 | 10 | 1 | kick | kick 620 | rare | 190 |
| monkey | 猴子 | 陸 | rotor | 3×1 | bar_r 13 | 0.6 | 9 | 2 | swing | spin 1、swing_amp 42、swing_speed 2.4 | epic | 210 |
| hamster | 倉鼠 | 陸 | rotor | 2×2 | bar_r 15 | 0.7 | 8 | 2 | wheel | spin 1、blades 2 | epic | 200 |
| lion | 獅子 | 陸 | badge | 2×2 | r 38 | 0.62 | 18 | 1 | score | — | rare | 180 |
| rabbit | 兔子 | 陸 | badge | 2×2 | r 40 | 0.72 | 10 | 1 | split | — | epic | 260 |
| mole | 鼴鼠 | 陸 | badge | 2×2 | r 36 | 0.3 | 12 | 2 | portal | — | legend | 320 |
| urchin | 海膽 | 海 | circle | 1×1 | r 19 | 0.72 | 5 | 1 | score | — | common | 40 |
| crab | 螃蟹 | 海 | rect | 2×1 | bar_r 19 | 0.62 | 16 | 1 | score | — | epic | 220 |
| dolphin | 海豚 | 海 | badge | 2×2 | r 34 | 0.6 | 8 | 2 | leap | leap 780 | epic | 220 |

#### Scenario: 上層與下層零件
- **WHEN** 讀取 `layer = 0`（穿過）或 `layer = 2`（光環）的動物
- **THEN** 數值如下（這些動物 `bounce = 0`、不碰撞，`pts` 只對洞口有意義；貓頭鷹 `p 1.8` 為重疊實體的分數倍率、老鷹 `p 1500` 為引力）

| id | 名稱 | 區域 | 本體 | shape | w×h | combo | eff | 參數 | rarity | cost |
|---|---|---|---|---|---|---|---|---|---|---|
| eagle | 老鷹 | 空 | 光環 | field | 3×3 | 0 | magnet | r 118 px | rare | 200 |
| owl | 貓頭鷹 | 空 | 光環 | field | 3×3 | 0 | focus | — | rare | 220 |
| geese | 雁群 | 空 | 穿過 | field | 3×1 | 2 | accel | — | common | 90 |
| snail | 蝸牛 | 陸 | 穿過 | field | 3×1 | 0 | decel | — | common | 90 |
| sardine | 沙丁魚群 | 海 | 穿過 | field | 2×1 | 1 | boost | mult_step 1.1 | rare | 170 |
| clam | 蛤蜊 | 海 | 穿過 | zone | 2×1 | 0 | pocket | pts 90、pocket_mult 1 | common | 60 |
| starfish | 海星 | 海 | 穿過 | zone | 2×1 | 0 | pocket_copy | pts 60、pocket_mult 1 | epic | 260 |
| eel | 電鰻 | 海 | 穿過 | zone | 2×1 | 0 | pocket_chain | pts 140、pocket_mult 1.5 | rare | 180 |
| whale | 鯨魚 | 海 | 穿過 | zone | 3×1 | 0 | pocket | pts 160、pocket_mult 2 | legend | 320 |

老鷹的引力半徑 118 px 是固定像素（設計值），不隨 `GS` 縮放，比它 6×6 格佔格框的一半大，所以引力範圍超出佔格框。

#### Scenario: 分身上限的說明
- **WHEN** 查看兔子或海星的說明
- **THEN** 說明寫的上限是「分身最多 2 層、場上最多 6 顆」，與 `ball-lifecycle` 的實際限制相同

### Requirement: 起始流派牌庫
`SCHOOLS` SHALL 定義三套起始牌庫，開局依選擇的流派以 `DB.deck_for(id)` 取得牌庫副本（未知 id 退回第一套）。
每套牌庫空、陸、海三區都至少有一張，且只用 `card_ids()` 裡的動物：

| id | 名稱 | tag | 牌庫 |
|---|---|---|---|
| nail | 群獸流 | 密度 | 麻雀、刺蝟、海膽各 1、犰狳 ×3、犀牛 ×2（8 張） |
| split | 繁殖流 | 增殖 | 兔子、麻雀、刺蝟、海膽、啄木鳥各 1（5 張） |
| mult | 王者流 | 倍數 | 獅子 ×2、孔雀 ×2、麻雀、刺蝟、海膽各 1（7 張） |

#### Scenario: 選分裂流開局
- **WHEN** 玩家在封面選繁殖流
- **THEN** 牌庫是 5 張：兔子、麻雀、刺蝟、海膽、啄木鳥各 1 張

註：零件表沒有「唯一」欄位，商店買零件一律加兩張（見 `part-deck`），同一種動物可以有多張。
`CLAUDE.md` 的「Unique parts must never duplicate」指的是同一張卡在循環中不得被複製，規則見 `part-deck`。

### Requirement: 海陸空三個放置區域
盤面 SHALL 依列切成三個區域，每隻動物以資料欄位 `region` 指定只能放在哪一區（`sky`／`land`／`sea`；`any` 只給場地石頭用）。
分界列定義在 `geom.gd`：`REGION_SKY_END = 5`、`REGION_SEA_START = 14`（設計列，乘 `GS` 後為第 10、28 列）。
`part_db.gd` 的 `REGIONS` 提供名稱、簡稱與顏色，`REGION_ORDER = ["sky", "land", "sea"]`。
三區首尾相接、蓋滿整個盤面。所有洞口動物都屬於海區（洞口貼最底列，最底列屬於海區）。

#### Scenario: 三區蓋滿盤面
- **WHEN** 依序讀取空、陸、海的列範圍
- **THEN** 得到 `[0, 10)`、`[10, 28)`、`[28, 38)`，首尾相接，各區資料如下

| region | 名稱 | 簡稱 | 列範圍（GS = 2） | 顏色 |
|---|---|---|---|---|
| sky | 天空 | 空 | `[0, 10)` | `#9fd4ff` |
| land | 陸地 | 陸 | `[10, 28)` | `#9fd67a` |
| sea | 海洋 | 海 | `[28, 38)` | `#4f9fe0` |
| any | 場地 | 地 | `[0, 38)` | `#a9b8cd` |

### Requirement: 區域查詢函式
`part_db.gd` SHALL 提供區域查詢：`region_of(id)`、`region_info(region)`、`region_color(id)`、`region_rows_of(region)`、
`region_rows(id)`（回傳 `[r0, r1)`）、`region_at_row(cy)`，以及 `region_fits(id, cy, h)`：
佔格列範圍 `[cy, cy + h)` 完全落在該動物的區域內才為 true。

#### Scenario: 麻雀只能放在天空
- **WHEN** 以 `region_fits("sparrow", 30, 2)` 查詢（第 30 列在海區）
- **THEN** 回傳 false；`region_fits("sparrow", 2, 2)` 回傳 true

#### Scenario: 佔格跨出區域
- **WHEN** 一隻 2 列高的陸區動物放在 `cy = 9`（第 9 列屬於天空）
- **THEN** `region_fits` 回傳 false

### Requirement: 動物外觀資料
每隻動物 SHALL 有 `look` 字典描述外觀特徵，繪圖程式只依 `look` 疊畫特徵（見 `part-geometry`「繪製順序與對應」），
MUST NOT 依零件 id 畫圖。支援的欄位：
`eyes`（`dot`／`big`／`sleepy`）、`beak`（`short`／`long`／`hook`）、`ears`（`round`／`long`／`pointy`／`tuft`）、
`spikes`（數量）、`shell`（`hex`／`band`／`spiral`）、`mane`、`horn`、`fan`、`fins`、`claws`、`whiskers`、`wings`、`scales`（布林）、
`crest`（顏色）、`tail`（`curl`）、`flock`（數量，場地型群體）。

#### Scenario: 新增一隻動物
- **WHEN** 在 `PARTS` 加一筆有 `region` 與 `look` 的資料
- **THEN** 它在盤面、手牌圖示與圖鑑都畫出對應特徵，放置限制自動生效，不需修改其他程式

### Requirement: 場地石頭
`PARTS` SHALL 有一筆 `stone`（石頭，`region = "any"`、`wild = true`、circle 1×1、r 19、bounce 0.72、pts 5、combo 1、cost 0），
只用來當每關開局撒在盤面上的起始釘。`DB.card_ids()` 回傳所有非 `wild` 的 id，
商店上架池、圖鑑與起始牌庫 MUST 只使用 `card_ids()`，所以石頭不會出現在卡片、商店或圖鑑中。

#### Scenario: 商店不賣石頭
- **WHEN** 商店洗牌
- **THEN** 上架候選來自 `DB.card_ids()`，不含 `stone`
