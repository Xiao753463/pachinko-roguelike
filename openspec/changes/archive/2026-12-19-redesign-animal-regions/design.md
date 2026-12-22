# Design

## Context

- 盤面 28×38 格（`GS = 2`）。`_draw_field` 已在第 24%、72% 高度畫虛線，把盤面分成「上層・輔助／中層・碰撞／下層・經過」三帶，
  但 `cells_free` 只檢查同一 layer 的佔格，任何零件都能放在任何一帶。
- 零件的 layer 是「本體種類」：`L_MID` 會碰撞、`L_BOTTOM` 是穿過的場或洞口、`L_TOP` 是磁力／聚光燈光環。
- `game.gd` 的 `_draw_peg`／`_draw_bar`／`_draw_badge` 依零件 id 寫死圖示與標籤（違反 CLAUDE.md「不得為個別零件寫特例」）。
- 測試與 `game.gd` 多處直接用舊 id（`peg`、`splitter`…）。

## Goals / Non-Goals

**Goals:**
- 空／陸／海三區有實際的放置限制，每區都有便宜的碰撞件、特色裝置與場效果，海區另有洞口。
- 動物效果和動物特色對得上；數值盡量沿用原零件，讓平衡維持原本的量級。
- 外觀與標籤完全由資料決定，新增動物只需加一筆資料。

**Non-Goals:**
- 不改球種（`ball_db`）、計分公式、防爆上限、魔王關規則。
- 不移除內部 layer：光環可以疊在實體上、穿過的場可以鋪在實體底下，這個機制保留。
- 不做動物動畫（只有既有的旋轉／擺動與受擊閃光）。

## Decisions

### 1. 區域＝依列切分，資料欄位 `region`
`geom.gd` 定義設計列的分界 `REGION_SKY_END = 5`、`REGION_SEA_START = 14`（乘 `GS` 後為第 10、28 列），
沿用原本三帶的位置（原虛線在 9.1、27.4 列）。`part_db.gd` 的 `REGIONS` 提供名稱與顏色，
`DB.region_rows(id)` 回傳 `[r0, r1)`；`region == "any"`（場地石頭）回傳整個盤面。

| region | 名稱 | 列 | 顏色 |
|---|---|---|---|
| sky | 空 | 0–9 | `#9fd4ff` |
| land | 陸 | 10–27 | `#9fd67a` |
| sea | 海 | 28–37 | `#4f9fe0` |

放置判定統一成 `board.can_place(id, cx, cy, w, h, ignore)` ＝ `cells_free(layer, …)` 且 `DB.region_fits(id, cy, h)`
（佔格的列範圍完全在區域內）。`game.gd` 的拖曳、移動、自動擺盤、沿球路擺放都改呼叫它。
洞口仍貼最底列，最底列屬於海區，所以洞口一定合法。

替代方案：把區域綁在 layer 上（上層＝空…）。被否決：那樣空區只能放不碰撞的光環，球在盤面上方 1/4 不會撞到任何東西；
而且畫面上的三帶本來就是空間分區，不是本體種類。

### 2. 動物對照表

| 新 id | 名稱 | 區域 | 沿用 | 本體 | 特色效果 |
|---|---|---|---|---|---|
| sparrow | 麻雀 | 空 | peg | circle | 便宜小碰撞件，成群鋪 |
| parrot | 鸚鵡 | 空 | combo_peg | badge | 學舌：一撞連擊 +3 |
| woodpecker | 啄木鳥 | 空 | mushroom | badge | 啄：把球啄開（kick 430） |
| hummingbird | 蜂鳥 | 空 | rotor | rotor | 翅膀高速旋轉，沿切線甩球 |
| peacock | 孔雀 | 空 | mult_peg | badge | 開屏：這顆球總分 ×1.18 |
| bat | 蝙蝠 | 空 | pyramid | poly(iso) | 張翼像三角尖，把球分向兩側 |
| eagle | 老鷹 | 空（光環） | magnet | field | 盤旋：把附近的球吸過去 |
| owl | 貓頭鷹 | 空（光環） | focus | field | 夜視：盯住的動物分數 ×1.8 |
| geese | 雁群 | 空（穿過） | accel | field | 順風：球穿過時加速往下 |
| hedgehog | 刺蝟 | 陸 | 新增（同 peg） | circle | 便宜小碰撞件 |
| armadillo | 犰狳 | 陸 | peg_big | circle | 縮成硬球：反彈強、+13 |
| turtle | 烏龜 | 陸 | plate | rect | 硬殼平板，擋球導流 |
| rhino | 犀牛 | 陸 | wedge | poly | 犀角斜面，把球帶往一側 |
| snake | 蛇 | 陸 | arc_plate | arc | 盤成弧，順著凹面甩球 |
| kangaroo | 袋鼠 | 陸 | spring_kick | rect | 後腿一蹬（kick 620、彈性 1.35） |
| monkey | 猴子 | 陸 | lever | rotor(swing) | 抓藤蔓盪來盪去掃球 |
| hamster | 倉鼠 | 陸 | wheel | rotor(2 葉) | 跑滾輪，沿切線帶球 |
| lion | 獅子 | 陸 | score_target | badge | 萬獸之王：一撞 +18 |
| rabbit | 兔子 | 陸 | splitter | badge | 一窩一窩生：60% 分裂 |
| mole | 鼴鼠 | 陸 | portal | badge | 挖地道：傳到另一隻鼴鼠 |
| snail | 蝸牛 | 陸（穿過） | decel | field | 黏液：球速剩 62% |
| urchin | 海膽 | 海 | 新增（同 peg） | circle | 便宜小碰撞件 |
| crab | 螃蟹 | 海 | gold_peg | rect | 大螯：一撞 +16 |
| dolphin | 海豚 | 海 | **新** | badge | 躍出水面：把球往上拋回陸區（`leap`） |
| sardine | 沙丁魚群 | 海（穿過） | boost | field | 成群：這顆球總分 ×1.10 |
| clam | 蛤蜊 | 海（洞口） | hole_1 | zone | +90 |
| starfish | 海星 | 海（洞口） | hole_copy | zone | 再生：複製一顆分身 |
| eel | 電鰻 | 海（洞口） | hole_chain | zone | 放電：+140、×1.5、連擊 +6 |
| whale | 鯨魚 | 海（洞口） | hole_gold | zone | 大嘴：×2、+160 |
| stone | 石頭 | 任何（場地） | 起始釘 | circle | 不是卡片；耐久 4 |

所有沿用項目的 `shape w h r bar_r bounce kick pts combo eff p mult_step pocket_mult rarity cost` 都與原零件相同，
只有犰狳 `pts` 11 → 13：分區後群獸流的小動物被拆到三個區域，密度打法變弱，用陸區主力補一點（見風險）。
海豚：badge 2×2、`r 34`、`bounce 0.6`、`pts 8`、`combo 2`、`leap 780`、epic、220。
刺蝟／海膽：與原圓釘相同（circle 1×1、r 19、pts 5、common、40）。

### 3. `leap`（海豚）
在「每零件每球一次」的效果段落新增：`v = (sign(球x − 海豚x) × 160 + v.x × 0.3, −leap)`（`leap` 預設 780）。
重力約 800 px/s²，拋高約 380 px，球從海區回到陸區中段。受既有的每球 70 次、每投 96 次碰撞與 10 秒壽命限制，不會無限循環。

### 4. 場地石頭（`wild`）
`stone` 的 `wild: true`：商店上架池、圖鑑、起始牌庫都排除 `wild` 零件（`DB.card_ids()` 回傳非 wild 的 id）。
`_seed_pegs` 改放 `stone`；`_placed_cards` 改判斷 `seed` 旗標，不再比對 id。

### 5. 外觀：`look` 資料＋`animal_art.gd`
每隻動物有 `look` 字典，例如 `{"eyes": "dot", "beak": "short", "wings": true}`。
`animal_art.gd` 提供 `back(ci, look, ctr, r, col, t)`（本體後面的特徵）、`front(ci, look, ctr, r, col)`（本體上面的特徵）、
`flock(...)`（群體剪影）、`pocket(...)`（洞口動物），形狀本體仍由各 shape 的繪製負責（剪影＝碰撞體）。
特徵位置依形狀：圓釘／徽章在中心、長條桿在一端、轉子在軸心、多邊形在重心、弧形板在弧端（蛇頭＋蛇信）。
支援的欄位：

| 欄位 | 值 | 例 |
|---|---|---|
| `eyes` | `dot`／`big`／`sleepy` | 一般／貓頭鷹／蝸牛 |
| `beak` | `short`／`long`／`hook` | 麻雀／啄木鳥、蜂鳥／老鷹、鸚鵡 |
| `ears` | `round`／`long`／`pointy`／`tuft` | 倉鼠／兔子、袋鼠／蝙蝠／貓頭鷹 |
| `spikes` | 數量 | 刺蝟 9、海膽 12 |
| `shell` | `hex`／`band`／`spiral` | 烏龜／犰狳／蝸牛 |
| `mane` | true | 獅子 |
| `horn` | true | 犀牛 |
| `fan` | true | 孔雀 |
| `fins` | true | 海豚、鯨魚 |
| `claws` | true | 螃蟹 |
| `whiskers` | true | 鼴鼠、倉鼠、兔子 |
| `scales` | true | 蛇 |
| `crest` | 顏色 | 啄木鳥、鸚鵡 |
| `tail` | `curl` | 猴子 |
| `flock` | 數量 | 雁群、沙丁魚群（場上畫小隊形） |
| `wings` | true | 鳥類 |

徽章的中央圖示與標籤、桿子的彈簧紋改依 `eff`／`kick`／`pts` 決定，拿掉所有零件 id 比對。

### 6. 介面
- `_draw_field`：三帶以區域顏色的低透明度平塗（無漸層）區分，分隔虛線移到區域分界，左側標籤「空・天空／陸・陸地／海・海洋」。
- 拖曳中：可放的區域外框以區域顏色畫粗虛線；放到別區時預覽轉紅並提示「○○只能放在○區」。
- 手牌色條、放置環形特效：區域顏色。懸浮說明第二行：「區域・本體・形狀・W×H格」（本體＝實體／穿過／光環）。
- 封面流派卡片的小膠囊、圖鑑的「層別簡稱」改成區域簡稱；圖鑑副標「空、陸、海三區各有動物」。
- 觸控旋轉：手機沒有 Q／E 與滾輪，原本完全無法旋轉。在盤面動物上點一下（350 ms 內、移動 ≤ 10 px）＝原地轉 45°，
  以佔格中心為準，轉不過去就維持原角度並提示。
- 圖鑑卡片高度 112 → 108，29 種動物排 8 列才放得下（底邊 ≤ 1108）。

## Risks / Trade-offs

- **[平衡] 區域限制縮小每張卡可放的範圍** → 每套起始牌庫都有三區各一隻便宜碰撞件；自動擺盤機器人只在合法區域找位置；跑 `sim5` 三流派比較 v4.38。
- **[平衡] 海豚把球拋回陸區，可能讓一顆球撞更多次** → 每球只觸發一次、受碰撞上限與 10 秒壽命限制；只能從商店取得（epic、220）。
- **[測試] 大量舊 id** → 所有測試一起改；`consume_test` 的分裂器改兔子，檢查邏輯不變。
- **[字型] 新漢字** → 安裝 `fontTools` 後重產子集，`font_check` 確認沒有缺字。
- **[協作] `ui-*` 主 spec 有 UI session 未 commit 的封存** → 本 change 在那之前不封存；v4.39 commit 不含 `openspec/specs/ui-*`。
- **[平衡] 機器人分數** → 實測 v4.39：群獸流 L3 穩定差一點沒過（664／742，v4.38 為 780），犰狳 +2 分後仍未過；繁殖流 L3 時過時不過（791／715）；王者流穩過。區域限制主要打到「用碰撞次數換分」的群獸流，後續可再調整群獸流的牌組或小動物數值。
