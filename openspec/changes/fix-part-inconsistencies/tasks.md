# Tasks

## 1. 基準與回歸測試

- [x] 1.1 在未修改的程式上跑 `consume_test`（CHECK1..6 OK）、`ball_type_test`（全部 OK）與 `sim5` 三流派各 3 關，記下基準
- [x] 1.2 用 headless 探測確認問題：旋轉靶／擺動槓桿 0°、45° 時膠囊與畫面垂直；轉盤 45° 膠囊 116.3（0° 為 75.6）；弧形板 45° 碰撞外緣 59.0、畫面 38.7
- [x] 1.3 新增 `tests/part_fix_test.gd/.tscn`（headless），每項印出 `CHECK <name> OK/FAIL`：
  膠囊沿本體 X 軸（rotor／lever 在 0／45／90／180°）、轉盤 0° 與 45° 膠囊長度相同、弧形板 45° 碰撞外緣等於 `arc_points` 外緣、
  圓釘／得分靶 45° 佔格等於資料尺寸、長條板佔格 5×2／2×5、旋轉方向 = 資料 spin × 奇偶（轉盤結果和舊版相同）、
  加速道／倍率帶連擊等於資料 `combo`、`reseed` 同種子兩次抽牌順序相同、`_start_level` 後的手牌可重現

## 2. 不碰 game.gd 的修正（可與 v4.37 並行）

- [x] 2.1 `part_geom.gd`：`foot()` 對 circle／badge 回傳資料尺寸並修正註解；`arc_slices(d, rot, n)` 改用資料尺寸，`collider()` 同步
- [x] 2.2 `board.gd`：膠囊一律 `rotation = π/2 + π·k/blades`、長度用資料長邊；`place()` 的 `spin` 乘上資料 `spin`；刪除 `_bar_len／_bar_rot／_tri_points`
- [x] 2.3 `part_db.gd`：`cat` 改用 `CAT_*`、新增 `CAT_AUX`；轉盤 `spin` 改 1；刪除複製洞 `p`；修正分裂器、複製洞說明
- [x] 2.4 `ball_mgr.gd`：`_apply_fields` 的連擊改讀 `combo`
- [x] 2.5 `deck_mgr.gd`：新增 `reseed(seed)`（先排序成固定順序再洗，不受建構時用時間種子洗過的牌序影響）
- [x] 2.6 跑 `part_fix_test`（game.gd 相關的 CHECK 先預期 FAIL）、`ball_type_test`、`consume_test`：
  `part_fix_test` 除 `level_hand_repro`（待 3.1）外全部 OK；`consume_test` CHECK1..6 OK；`ball_type_test` 無 FAIL

## 3. game.gd 與路障刪除（等 v4.37 commit 後）

- [x] 3.1 `game.gd`：`_start_level` 補牌前呼叫 `deck.reseed(8300 + level × 41)`；`_draw_rotor_part` 改用資料尺寸
- [x] 3.2 刪除路障：`board.gd` 路障系統與 `cells_free` 條件、`ball_mgr` 的 `oi` 分支、`game.gd` 的 `on_obstacle_hit`／`_draw_obstacles`、
  `ball_db` 的 `chip` 欄位與註解；`ball_type_test` 移除三個路障 CHECK、`custom_chip_peg_default` 改寫；`shots5.gd` 移除路障段落；
  驗證：`grep -rn "obstacle\|\"oi\"" scripts/v4 tests` 無結果（歷史截圖檔名除外）
- [x] 3.3 說明文字有新漢字時跑 `python tests/make_font.py`：比對新增字串的字都已在 HEAD 程式碼中出現（字型子集來源），不需重產
- [x] 3.4 `part_fix_test` 全部 OK、`ball_type_test` 全部 OK、`consume_test` CHECK1..6 OK、`sim5` 三流派各 3 關無錯誤
- [x] 3.5 新增 `tests/part_shot.tscn`（`--debug-collisions`），拍旋轉靶、擺動槓桿、轉盤、弧形板在 0°／45°／90° 的畫面存到 `shots/v4_38_part_colliders.png`，人工確認碰撞體疊在畫面上
- [x] 3.6 `README.md` 新增 `## v4.38` 章節（修正項目、測試與 sim 數字）；commit `v4.38 align part colliders with visuals, remove dead obstacle code`
- [ ] 3.7 匯出 web build 到 `docs/`，commit `docs: export v4.38 web build`（**卡住**：這台機器沒有 Godot 4.8 Web 匯出範本，v4.36／v4.37 也都還沒匯出；裝好範本後用乾淨的 git worktree 匯出）
- [x] 3.8 `openspec validate fix-part-inconsistencies --strict` 通過
