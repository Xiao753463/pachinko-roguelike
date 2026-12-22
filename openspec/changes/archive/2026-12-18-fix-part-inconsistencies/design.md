# Design

## Context

動機見 proposal.md。實測（headless 探測 `board.place` 後的本體）結果：

| 零件 | rot | 佔格 | 膠囊高度 | 膠囊世界角（相對 Y 軸） | 畫面葉片角（相對 X 軸） |
|---|---|---|---|---|---|
| rotor／lever | 0 | 6×2 | 116.3 | 0（直的） | 0（橫的）→ **垂直** |
| rotor／lever | 45 | 6×6 | 116.3 | 45 | 45 → **垂直** |
| rotor／lever | 90 | 2×6 | 116.3 | 0（直的） | 90（直的）→ 一致 |
| wheel | 0 | 4×4 | 75.6 | 0／90 | 0／90 → 一致（十字對稱） |
| wheel | 45 | 6×6 | **116.3** | 45／135 | 45／135 → 長度變長 |
| arc_plate | 45 | 6×6 | 碰撞外緣 59.0 | — | 畫面外緣 38.7 |

原因：`_spawn_body` 只有在佔格「直長」（`fh > fw`）時才把膠囊轉 90°，又同時把本體轉 `rot`，等於轉了兩次；
長度與弧形大小用的是旋轉後的佔格框，而繪製（`arc_points`）用的是資料尺寸。

## Goals / Non-Goals

**Goals:**
- 任何角度下，中層零件的碰撞體都和畫出來的形狀相符。
- 刪掉從未執行的路障程式，資料欄位要嘛被讀、要嘛刪除。
- 牌庫洗牌可重現。

**Non-Goals:**
- 不改長條零件（`rect`）的緊湊佔格（長條板 0° 為 5×2）：碰撞體與畫面都依佔格框計算，本來就一致，只修註解。
- 不調任何零件數值；不改磁鐵 118 px 的固定引力半徑（是設計值，不是錯誤）。
- 不處理右鍵（屬於 v4.37）。

## Decisions

### 1. 膠囊一律沿本體 X 軸
每根膠囊 `csr.rotation = π/2 + π·k / blades`，本體 `rotation = rot`（擺動槓桿以 `rot` 為擺動中心）。
這和 `_draw_rotor_part` 的「在本體角度下沿 X 軸畫葉片」一致，不需要依佔格判斷方向。

### 2. 機械零件與弧形板的尺寸來自資料，不來自佔格框
- 膠囊長度：`max(2r + 4, (L − 1)·CELL + 0.72·CELL)`，`L = max(d.w, d.h)`（`DB.def` 已乘 GS）。0°／90° 時 `L` 等於佔格長邊，數值不變。
- `_draw_rotor_part` 的葉片半長與底座半徑改用同一個 `L` 與 `min(d.w, d.h)`，不再用 `rect_of` 的大小；
  底座位置仍用含擊退偏移的 `center_of`。
- `PG.arc_slices(d, rot, n)` 拿掉 `fw, fh` 參數，`half = min(d.w, d.h)·CELL/2 − 2`，與 `arc_points` 相同。

替代方案：讓繪製改用佔格框。缺點是斜擺時零件看起來會「長大」，被否決。

### 3. 圓形佔格不隨旋轉
`PG.foot()` 對 `circle`／`badge` 直接回傳 `(w, h)`。這只會讓斜擺圓形的佔格變小，不會讓原本能放的位置變成不能放。
旋轉角度仍然存在零件上（繪製標籤會轉），只是不影響佔格。

### 4. 旋轉方向 = 資料 `spin` × 位置奇偶
`board.place()` 設 `p.spin = d.get("spin", 1) × (1 if (cx+cy) 偶數 else −1)`。
目前三個機械零件中只有轉盤是 −1，把它改成 1 就和現在完全一樣。起始釘的 `spin` 維持 1。

### 5. 場效果的連擊讀 `combo`
`_apply_fields` 中 `accel`／`boost` 的 `add_combo` 改為 `add_combo(int(d.combo))`；`decel` 的 `combo = 0`，維持沒有連擊。
說明視窗本來就從 `combo` 顯示「連擊 +N」，改完說明與行為一定一致。

### 6. 牌庫種子
`DeckManager.reseed(seed)`：設定 `rng.seed`，先把 `draw_pile` 排序成固定順序再洗一次（否則結果會受建構時以時間種子洗過的牌序影響）。`game._start_level()` 在「換關回收＋棄牌洗回」之後、
補牌之前呼叫 `deck.reseed(8300 + level × 41)`；第 1 關也呼叫，所以開局手牌可重現。
之後關內的洗牌（棄牌洗回、商店加牌）沿用同一個 RNG 序列，同樣的操作順序得到同樣的結果。
`DeckManager.new()` 沒給種子時仍用時間，但遊戲流程一定會在第 1 關前 reseed。

### 7. 刪除路障
刪除：`board.gd` 的 `obstacles ob_bodies ob_cells OB_HP clear_obstacles seed_obstacles _spawn_ob_body damage_obstacle center_of_ob`
與 `cells_free` 中的路障條件、`reset()` 的 `clear_obstacles()`；`ball_mgr._on_body` 的 `oi` 分支；
`game.gd` 的 `on_obstacle_hit`、`_draw_obstacles` 與其呼叫；`ball_db` 的 `chip` 欄位與檔頭說明；
`ball_type_test` 的 `blade_obstacle`／`basic_obstacle`／`custom_chip_obstacle` 三個 CHECK（`custom_chip_peg_default` 改用 `peg_chip` 沒填的資料測）；
`shots5.gd` 的路障截圖段落。`shots/v4_14_obstacles.png` 是歷史截圖，保留。

## Risks / Trade-offs

- **[平衡] 0° 擺放的旋轉靶／擺動槓桿手感改變** → 起始牌庫沒有這兩個零件，`sim5` 的機器人只用 0°／90°；
  跑三流派各 3 關確認沒有錯誤、分數在基準範圍內，並用 `rot_test` 截圖人工確認碰撞與畫面一致。
- **[衝突] `game.gd` 同時被 v4.37 修改** → 分兩階段：先做不碰 `game.gd` 的檔案；路障刪除牽涉 `game.gd`
  （`board.obstacles` 一刪 `game.gd` 就編譯失敗），所以整批等 v4.37 commit 後一起做。
- **[可重現性] `sim5` 本身不可重現**（飛行中隨機未種子化） → 行為等價由 `part_fix_test` 的確定性 CHECK 保證。
