# Design

## Context

動機見 proposal.md。現況：

- `ball_mgr.spawn()` 讀 `BDB` 的 `mass`（預設 0.8）與 `mat_bounce`（有填才建 `PhysicsMaterial`，friction 0.12）。
  基本珠沒有 `mat_bounce`，用的是 Godot 預設材質；只有大肥珠（0.2）與彈簧珠（1.0）覆寫。
- 痕跡系統（v4.36）：`_drop_mark` 把 `{speed, combo, swerve_p, swerve_deg}` 存進痕跡，`_apply_marks` 吃到時乘速度、機率偏轉、加連擊。
  `game.gd` 用 `oil_marks`／`ember_marks` 兩個陣列與 `on_oil_hit`／`on_ember_hit` 回呼，繪圖在 `_draw_oil()`。
- 彈簧珠的反推在 `_on_body` 的 `match beff` 的 `"rubber"` 分支（`hit_push`）。
- v4.39（動物分區，另一個 session）會改零件 id 與 `ball_type_test` 用的零件，也在 `_on_body` 的零件效果區塊加 `leap`。

## Goals / Non-Goals

**Goals:**
- 物理參數只有一個來源（`ball_mgr` 的常數），球種資料改不到。
- 未重新設計的 7 種特殊球行為與固定種子指紋完全不變（幸運 77/60/49、蜂巢 0.487、炸藥 (-184.95, -794.72)）。

**Non-Goals:**
- 不動炸藥珠、蜘蛛珠（一次性改路線能力，留給使用者決定）。
- 不動零件的速度效果、不調整球的半徑（福袋珠例外：它是新球種，取 25）。

## Decisions

### 1. 物理常數放在 `ball_mgr.gd`
新增 `BALL_MASS := 0.8`；`spawn()` 不再讀 `mass`／`mat_bounce`，也不設定 `physics_material_override`（等同基本珠現況）。
替代方案：在 `geom.gd` 放。`geom.gd` 是幾何常數，質量屬於球的剛體設定，放在建立剛體的地方比較直接。

### 2. 痕跡效果改為 `{pts, combo}`
`_drop_mark` 存 `pts = mark_pts`、`combo = mark_combo`；`_apply_marks` 吃到時 `raw += pts`、`add_combo(combo)`，不碰速度。
偏轉移除後痕跡不再消耗亂數。`MARK_KINDS := ["confetti", "ember"]`，`game.gd` 的陣列改名 `confetti_marks`，
回呼 `on_confetti_hit`（浮字「彩帶 +N」），繪圖 `_draw_oil` 改為 `_draw_marks`：彩帶畫成多色小紙片（平塗＋黑框），火痕維持原樣。
meta `oil_last` 改名 `mark_last`。

### 3. 節拍珠在 `match beff` 加 `"beat"`
`score.add_combo(int(_bp(ball, "hit_combo", 1)))`。碰撞分在 `score.hit()` 內已用撞擊前連擊算完，所以額外連擊只影響之後的碰撞。

### 4. 福袋珠的洞口加成在 `_settle()`
落進洞口時 `extra *= pocket_pts_mul`、`pmul += pocket_mult_add`，再交給 `ball_value(ball, extra, pmul)`；
參數用 `_bp()` 讀，預設 1 與 0，所以其他球種不受影響。即時分數不算洞口，維持不變。

### 5. 外觀
`BallVisual` 的 `oil`／`fat`／`rubber` 分支改成依新 id 畫：彩帶珠 4 片彩色小紙片、福袋珠頂端綁口（黑框三角＋結）、
節拍珠兩條音符豎線。顏色沿用原本的色塊（黃、粉、綠）以外的新色：彩帶 `#ff7ac8`、福袋 `#e8473f`、節拍 `#5ed6ff`。
`BallVisual` 目前依 `btype` 畫標記，這是純外觀，維持依 id（與 v4.36 相同）。

## Risks / Trade-offs

- [刪除質量差異改變了磁力場對特殊球的加速度] → 磁力是 `apply_central_force`，加速度 = 力／質量；統一成 0.8 後所有球受磁力的反應一致，這正是需求。
- [彩帶 +30 分可能偏強或偏弱] → 油膩珠原本是 100 金幣的入門球，彩帶珠維持 100；+30 約等於一次 5 分零件在連擊 1.5 時的碰撞分，量級合理，README 記錄供之後調整。
- [福袋珠倍率疊加洞口很強（黃金洞口 1375）] → 需要先買並擺好洞口零件（底層、稀有），且只有落進洞口才有，風險可接受；README 記錄。
- [與 v4.39、UI session 的衝突] → 獨立 worktree 開發，main 更新後 rebase；`ball_type_test` 的零件 id 跟著 v4.39 改。
