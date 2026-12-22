## 1. 資料與區域

- [x] 1.1 `geom.gd` 加 `REGION_SKY_END`、`REGION_SEA_START`
- [x] 1.2 `part_db.gd`：`REGIONS`、`REGION_ORDER`、`region_*` 查詢、`card_ids()`；`LAYER_NAME` 改為本體名稱，移除 `LAYER_SHORT`／`LAYER_COLOR`
- [x] 1.3 29 隻動物＋場地石頭取代 26 個零件（`region`、`look`、`wild`），`def()` 未知 id 退回 `stone`
- [x] 1.4 三套起始牌庫改用動物（群獸流／繁殖流／王者流），每套空陸海各一

## 2. 放置規則

- [x] 2.1 `board.can_place()`（區域＋同層佔格），`move_to` 改用它
- [x] 2.2 `game.gd` 拖曳、自動擺盤、沿球路擺放改用 `can_place`；放錯區提示「○○只能放在○區」
- [x] 2.3 起始釘改放 `stone`；`_placed_cards` 改看 `seed` 旗標；商店上架池改用 `card_ids()`
- [x] 2.4 觸控旋轉：點一下盤面動物原地轉 45°

## 3. 效果

- [x] 3.1 `ball_mgr.gd` 新增 `leap`（海豚把球往上拋），`game.on_leap` 水花特效
- [x] 3.2 `_effect_summary` 加 `leap`、徽章小標改依 `eff` 產生

## 4. 外觀與介面

- [x] 4.1 新增 `scripts/v4/animal_art.gd`（`back`／`front`／`flock`／`pocket`）
- [x] 4.2 圓釘、徽章、長條桿、轉子、多邊形、弧形板、場、洞口、手牌圖示疊上動物特徵；拿掉依 id 的繪圖分支
- [x] 4.3 盤面三區平塗、分界虛線、「空・天空／陸・陸地／海・海洋」標籤
- [x] 4.4 拖曳預覽畫出可放區域；手牌色條、放置特效、懸浮說明、封面流派卡片、圖鑑改用區域
- [x] 4.5 圖鑑排除石頭、依區域排序、卡片高度 108
- [x] 4.6 洞口標籤去掉墨色描邊（黑字不描邊）

## 5. 測試與文件

- [x] 5.1 所有測試的舊 id 改成動物 id；`showcase` 改成依區域自動排版
- [x] 5.2 新增 `tests/animal_region_test.tscn`
- [x] 5.3 重產字型子集
- [x] 5.4 回歸：`part_fix_test`、`ball_type_test`、`consume_test`、`animal_region_test`
- [x] 5.5 `sim5` 三流派各 3 關
- [x] 5.6 截圖 `shots/v4_39_*.png`
- [x] 5.7 README `## v4.39`、CLAUDE.md 更新，commit `v4.39 …`
- [x] 5.8 匯出 web build 到 `docs/`，commit `docs: export v4.39 web build`
