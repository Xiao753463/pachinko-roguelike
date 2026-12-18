# Tasks

## 1. 球種回歸測試（先在舊程式上建立基準）

- [x] 1.1 新增 `tests/ball_type_test.gd/.tscn`（headless）：建立 board／score／ball_mgr 與一個最小 host，
  對 11 種特殊球各自在固定條件下觸發一次碰撞或每幀邏輯，斷言：刀珠削路障 3／起始釘 2、彈簧珠速度 +195、倍率珠 `ball_mult` ×1.06 與 gain ×0.7、
  蜂巢 `split_p` 0.45（以 `seed()` 固定）、幸運三種結果、油痕 ×1.08 與偏轉、火痕 ×1.12 與連擊 +2、炸藥 1.6 秒自爆與速度範圍、
  蜘蛛絲速度 `max(0.9v, 820)`、金幣珠撿金幣 ×2 與落地 ×2；每項印出 `CHECK <name> OK/FAIL`
- [x] 1.2 在**未修改**的程式上執行 `godot --headless --fixed-fps 120 --path . "res://tests/ball_type_test.tscn"`，確認全部 OK 後才開始重構
- [x] 1.3 在改動前執行 `sim5` 三流派各 3 關（`school=0/1/2 levels=3`），記下 LEVEL／CLEAR／OVER 數字作為基準

## 2. 分數公式統一與機台倍率移除

- [x] 2.1 在 `ball_mgr.gd` 加 `SPLIT_DECAY/LAND_BASE/LAND_PER_HIT` 常數與 `ball_value(ball, extra, pmul)`，`_settle()` 改用它；
  修正「只算 55%」註解為 0.45；驗證：`ball_type_test` 新增「第 1 層分身 raw=100 hits=5 → 85.95」與「第 2 層 → 14.175」兩個 CHECK 並通過
- [x] 2.2 `game._live_shot()` 改用 `balls.ball_value(b, 0.0, 1.0)`；驗證：`ball_type_test` 新增「raw=200 hits=10 mult=1.5 → 468」並比對同條件下無洞口 `_settle` 加進 `shot_total` 的值相同
- [x] 2.3 刪除 `score_mgr` 的 `machine_mult`／`MACHINE_CAP` 與所有引用，全破畫面改為只顯示牌庫張數，改寫 `score_mgr.gd` 檔頭公式；
  驗證：`grep -rn machine_mult scripts/v4` 無結果，專案在編輯器載入無錯誤，新增 `tests/clear_shot.tscn` 輸出 `shots/v4_36_allclear.png`，全破畫面版面正常（`shots5` 沒有拍全破畫面）

## 3. 球種行為資料驅動

- [x] 3.1 `ball_db.gd` 加 `param(id, key, default)` 並依 design 表格補上參數欄位（`chip/peg_chip/coin_mul/hit_push/hit_mult/luck_*/mark_*/swerve_*/fuse_t/burst_*/web_*`）；
  驗證：`ball_type_test` 新增 CHECK：未知 id 與未填欄位回傳預設值
- [x] 3.2 `spawn()` 快取 meta `beff`；碰撞中的刀／蜂巢／彈簧／倍率／幸運行為與路障、起始釘削耐久改為 `match beff` 並讀參數；
  驗證：`ball_type_test` 全部 OK，且 `grep -n "BDB\.\(OIL\|FAT\|BLADE\|SPIDER\|HIVE\|RUBBER\|EMBER\|MULT\|COIN\|FUSE\|LUCKY\)" scripts/v4` 無結果
- [x] 3.3 油痕／火痕合併為 `_drop_mark`／`_apply_marks` 與 `host.add_mark(kind, pos, life, fx)`，痕跡帶效果參數；炸藥、蜘蛛改讀參數；
  `game._collect_coins()` 改用 `coin_mul`；驗證：`ball_type_test` 全部 OK，並在 Godot MCP 實際發射油膩珠與火焰珠，截圖確認痕跡外觀與以前相同
- [x] 3.4 `ball_type_test` 新增「用既有行為新增球種」CHECK：在測試中臨時加一筆 `eff = "rubber"`、`hit_push = 300` 的資料，碰撞後速度 +300；以及未知 `eff` 不報錯、無特殊行為

## 4. 複製洞繼承球種

- [x] 4.1 `_copy_from_pocket()` 傳入來源球種；驗證：`ball_type_test` 新增 CHECK：金幣珠落進複製洞後生成的分身 `btype == "coin"`、`splits == 1`

## 5. 文件與整合驗證

- [x] 5.1 修正 `CLAUDE.md` 的 `0.55^depth` 為 `0.45^depth`，修正 `README.md` 舊章節中「只算 55%」與機台倍率（≤1.9）的敘述，
  新增 `## v4.36` 章節描述 5 項修正、`ball_type_test` 用法與 sim 結果；驗證：`grep -n "0.55^\|55%" CLAUDE.md README.md` 只剩歷史章節中已註明過時的內容
- [x] 5.2 執行 `sim5` 三流派各 3 關，與 1.3 基準比對：`sim5` 本身不可重現（同一份程式連跑兩次分數不同，商店與飛行中亂數未種子化），所以只確認沒有錯誤、結果落在基準兩次執行的範圍內；行為等價改由 `ball_type_test` 的固定種子指紋（幸運 77/60/49、蜂巢 0.487、油偏轉 0.235、炸藥 (-184.95, -794.72)）完全一致來保證，`consume_test` 確認 CHECK1..6 OK
- [x] 5.3 用 Godot MCP 實際跑一局，確認發射與落地正常、遊戲日誌沒有錯誤（飛行中 HUD 與落地一致由 `ball_type_test` 的 `live_eq_settle*` 精確驗證；MCP 截圖來不及捕捉結算那 1.2 秒）
- [x] 5.4 `openspec validate fix-ball-inconsistencies --strict` 通過

## Workflow follow-up

- Commit：`v4.36 align ball system code with docs, data-driven ball types`。
- 匯出 web build 到 `docs/` 並另開 commit：`docs: export v4.36 web build`。
- 封存變更（`/opsx:archive`），把 delta 合併進 `openspec/specs/ball-scoring` 與 `ball-types`，並移除主 spec 裡已解決的「註：」。
