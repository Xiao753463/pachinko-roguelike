# Spec Delta

## MODIFIED Requirements

### Requirement: 分類
`cat` SHALL 是給懸浮說明與圖鑑看的分類字串，MUST 以 `part_db.gd` 的 `CAT_*` 常數填寫：
`CAT_FIXED` 固定碰撞件、`CAT_BUMPER` 主動彈射件、`CAT_MACHINE` 機械裝置、`CAT_SCORE` 得分裝置、
`CAT_SPECIAL` 特殊裝置、`CAT_AUX` 輔助裝置、`CAT_POCKET` 洞口裝置、`CAT_FIELD` 經過效果。分類只用於顯示，不影響行為。

#### Scenario: 懸浮說明的分類小標
- **WHEN** 游標停在旋轉靶上
- **THEN** 說明視窗右上角顯示「機械裝置」

### Requirement: 零件數值表
`PARTS` SHALL 包含下列 26 個零件（w×h 為設計格；— 表示沒有該欄位）。
欄位的值都必須有程式讀取；下層 `field` 的 `combo` 是穿過時加的連擊。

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
| wheel | 轉盤 | 機械裝置 | rotor | 2×2 | bar_r 15 | 0.70 | 8 | 2 | wheel | blades 2、spin 1 | epic | 200 |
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
| hole_copy | 複製洞 | 下 | zone | 2×1 | 0 | pocket_copy | pts 60、pocket_mult 1.0 | epic | 260 |
| hole_chain | 連鎖洞 | 下 | zone | 2×1 | 0 | pocket_chain | pts 140、pocket_mult 1.5 | rare | 180 |
| hole_gold | 黃金洞口 | 下 | zone | 3×1 | 0 | pocket | pts 160、pocket_mult 2.0 | legend | 320 |

磁鐵的引力半徑 118 px 是固定像素（設計值），不隨 `GS` 縮放，比它 6×6 格佔格框的一半大，所以引力範圍超出佔格框。

#### Scenario: 分身上限的說明
- **WHEN** 查看分裂器或複製洞的說明
- **THEN** 說明寫的上限是「分身最多 2 層、場上最多 6 顆」，與 `ball-lifecycle` 的實際限制相同
