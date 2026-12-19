# Tasks

## 1. 物理統一

- [x] 1.1 `ball_mgr.gd` 新增 `BALL_MASS := 0.8`，`spawn()` 不再讀 `mass`／`mat_bounce`、不設定物理材質；`ball_db.gd` 刪除所有 `mass`／`mat_bounce` 欄位；
  驗證：`ball_type_test` 新增 CHECK：12 種球與一筆帶 `mass`／`mat_bounce` 的執行期球種，`mass == 0.8` 且 `physics_material_override == null`

## 2. 痕跡改為計分效果

- [x] 2.1 `_drop_mark`／`_apply_marks` 改為 `{pts, combo}`、移除速度與偏轉；`MARK_KINDS` 改 `confetti`／`ember`；meta `oil_last` → `mark_last`；
  `game.gd` 陣列 `confetti_marks`、回呼 `on_confetti_hit`、`_draw_marks` 畫彩帶；驗證：`ball_type_test` 的痕跡檢查改為「速度不變、彩帶 raw +30、火痕連擊 +2、自己不吃」並通過

## 3. 新球種資料與行為

- [x] 3.1 `ball_db.gd`：`oil` → `confetti`（彩帶珠）、`fat` → `bag`（福袋珠）、`rubber` → `beat`（節拍珠），火焰珠移除 `mark_speed`，更新 `SPECIALS`、說明文字；
  `game.gd` 的 `BALL_COST` 改新 id；驗證：`grep -n '"oil"\|"fat"\|"rubber"\|mat_bounce\|hit_push\|swerve' scripts/v4` 無結果
- [x] 3.2 `_on_body` 的 `match beff` 移除 `rubber`、新增 `beat`（`hit_combo`）；驗證：`ball_type_test` 新增「節拍珠撞 combo 1 零件後連擊 2、速度不變」與「執行期 `eff = beat`、`hit_combo = 3` 的球種 +3」
- [x] 3.3 `_settle()` 加入 `pocket_pts_mul`／`pocket_mult_add`；驗證：`ball_type_test` 新增「福袋珠進 90 分洞口 → 510」「進黃金洞口 → 1375」「沒進洞 → 70」
- [x] 3.4 `BallVisual` 為彩帶珠、福袋珠、節拍珠畫新標記；驗證：截圖場景 `tests/ball_look_shot.tscn` 輸出 `shots/v4_4x_balls.png`，12 種球外觀清楚可辨

## 4. 回歸、字型與文件

- [x] 4.1 重跑 `python tests/make_font.py`；驗證：`tests/font_check.tscn` 或截圖中新名稱（彩帶珠、福袋珠、節拍珠）沒有缺字
- [x] 4.2 `ball_type_test` 全部 OK，且幸運 77/60/49、蜂巢 0.487、炸藥 (-184.95, -794.72) 指紋不變；`consume_test` CHECK1..6 OK；`sim5` 三流派各 3 關沒有錯誤
- [x] 4.3 README 新增版本章節（新球種表、物理統一、炸藥珠／蜘蛛珠待決定）、修正 CLAUDE.md 中提到 oil swerve 的句子；驗證：`openspec validate unify-ball-physics --strict` 通過

## Workflow follow-up

- v4.39 合進 main 後 rebase；版本號為 v4.41（UI session 先拿 v4.40），合進 main 並 commit。
- 匯出 web build 到 `docs/` 另開 commit。
- 封存變更，把 delta 合併進主 spec。
