# Tasks

## 0. 前置

- [x] 0.1 確認 `fix-ball-inconsistencies`（v4.36）已合併到 `main`，`git log` 看得到 `v4.36` commit 後才開始；
  驗證：`git log --oneline -5` 含 v4.36，`openspec list` 不再列出該變更（或已封存）

## 1. 回歸測試骨架

- [x] 1.1 新增 `tests/ui_fix_test.gd/.tscn`（headless，仿 `consume_test`：載入 `Game.tscn`、`start_run`），
  先寫好以下 CHECK 的架構，各自印 `CHECK <name> OK/FAIL`：`shop_repro`、`shop_reroll_repro`、`codex_esc_shop`、`codex_esc_select`、
  `rclick_noop`、`levelclear_click`；驗證：在**未修改**的程式上執行
  `godot --headless --fixed-fps 120 --path . "res://tests/ui_fix_test.tscn"`，確認能跑完，且 `rclick_noop` OK、其餘預期 FAIL

## 2. 輸入路由修正

- [x] 2.1 刪除 `_on_right_click()` 與 `_unhandled_input` 的 `MOUSE_BUTTON_RIGHT` 分支；
  驗證：`grep -n "right_click\|MOUSE_BUTTON_RIGHT" scripts/v4/game.gd` 無結果，`ui_fix_test` 的 `rclick_noop` 仍 OK
  （送右鍵事件前後 `hand`、`board.parts`、`deck` 張數不變）
- [x] 2.2 `KEY_ESCAPE` 分支在 `shop` 判斷之前加入 `codex → state = codex_back`；
  驗證：`codex_esc_shop`（商店開圖鑑按 Esc 回到 `shop`，`level` 不變）與 `codex_esc_select` OK
- [x] 2.3 `_on_press` 在 `select` 分支之後加入 `levelclear → _open_shop()`；
  驗證：`levelclear_click`（設 `state = "levelclear"`、`state_t = 0.5`，送左鍵 → `state == "shop"`，且下一幀不會再次重抽貨架）OK

- [x] 2.4 `_draw()` 的盤面／HUD 區塊改為 `state != "select" and deck != null` 才畫；`_draw_debug` 牌庫欄在 `deck == null` 時顯示 `-`；
  驗證：`ui_fix_shots` 開頭在封面按 C 拍 `v4_37_codex_cover.png`、再按 F1，執行輸出沒有 `SCRIPT ERROR`；Godot MCP 從封面按 C 不再停在 debugger break

## 3. 商店可重現

- [x] 3.1 新增成員 `shop_rng: RandomNumberGenerator`；`_open_shop()` 設定 `shop_rng.seed = 5300 + level * 43`，
  `_roll_shop()` 兩段洗牌改用 `shop_rng.randi_range(0, i)`，`_reroll_shop()` 不重設種子；
  驗證：`shop_repro`（同一關開店兩次，6 格 `kind/id` 完全相同）與 `shop_reroll_repro`（兩次開店後各刷新 2 次，逐次結果相同）OK，
  且 `grep -n "randi()" scripts/v4/game.gd` 在商店函式內無結果

## 4. 文字與訊息修正

- [x] 4.1 `_draw_select`：玩法簡述改用 `BALLS_PER_LEVEL`／`DRAW_PER_BALL`／`PLACE_PER_BALL`，便條改「共 %d 關」（`LEVELS`），
  操作列刪除「右鍵丟棄」；驗證：`godot --path . "res://tests/ui_fix_shots.tscn"`（專用截圖場景，避免 `shots5` 覆寫舊截圖）的 `v4_37_select.png` 寫「共 9 關」、沒有「右鍵」
- [x] 4.2 `_draw_hand` 標題「放 %d 張上機台」與 `_drag_update` 擺滿訊息「本球 %d 個零件已擺滿」改用 `place_cap()`；
  `_draw_status` 底部規則改用 `balls_max`；驗證：`grep -n "3 個零件\|放 1 張\|最多 5 顆" scripts/v4/game.gd` 無結果，`v4_37_build.png`／`v4_37_boss_msg.png` 的手牌標題與底部規則文字正確
- [x] 4.3 `_draw_levelclear`、`_draw_over` 的「5 顆球：」改成 `"%d 顆球：" % ball_scores.size()`；
  驗證：`grep -n "5 顆球：" scripts/v4/game.gd` 無結果，`v4_37_over_3balls.png`（第 9 關必有球數限制）顯示「3 顆球：」
- [x] 4.4 `_draw_message` 移除魔王關 `return`，改為限制列可見（`boss and state != "flying" and cam_zoom < 1.05`）時畫在 `y = 172`；
  驗證：`v4_37_boss_msg.png`（第 9 關擺盤）確認開球訊息在限制列下方、兩者不重疊；拉把沒拉開時提示可見
- [x] 4.5 若 4.1～4.4 新增了字型子集沒有的漢字，執行 `python tests/make_font.py`；
  驗證：用 Godot `FontFile.has_char()` 檢查改動字串的每個字都在子集內（結果：無缺字，不需重產字型）；截圖中沒有字落回系統字型

## 5. 文件與整合驗證

- [x] 5.1 `README.md` 新增 `## v4.37` 章節（8 項修正、`ui_fix_test` 用法、sim 結果），並把開頭摘要的「共 6 關」改成 9 關；
  `shots/` 新增 `v4_37_select/build/boss_msg/over_3balls.png`；驗證：README 章節存在、截圖檔已提交
- [x] 5.2 跑 `sim5` 三流派各 3 關（`school=0/1/2 levels=3`）確認三流派都能過關（本變更不碰計分；`sim5` 不可重現，v4.36 已註明，所以不比對逐項數字），
  `consume_test` 確認 CHECK1..6 OK，`ui_fix_test` 全部 OK
- [x] 5.3 用 Godot MCP 在編輯器實機注入輸入，確認：封面開圖鑑不再中斷、右鍵無反應、達標點擊進店、商店開圖鑑按 Esc 回商店、日誌沒有錯誤
  （魔王關畫面由 `ui_fix_shots` 第 9 關截圖驗證；MCP 拖曳放卡無法生效、只打基本珠過不了關，所以用 `tests/ui_live_setup.tscn` 把第 1 關目標降到 60 並讓達標畫面停住，只有真實點擊能離開）
- [x] 5.4 `openspec validate fix-ui-inconsistencies --strict` 通過

## Workflow follow-up

- Commit：`v4.37 fix ui text and input inconsistencies`。
- 匯出 web build 到 `docs/` 並另開 commit：`docs: export v4.37 web build`。
- 封存變更（`/opsx:archive`），把 delta 合併進 `openspec/specs/ui-*`，並移除主 spec 中已解決的「註：」
  （`ui-screen-flow`、`ui-build-controls`、`ui-hud`、`ui-select-screen`、`ui-shop`、`ui-codex`、`ui-result-screens`）。
