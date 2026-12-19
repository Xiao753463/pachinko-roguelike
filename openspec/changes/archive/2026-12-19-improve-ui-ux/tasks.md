# Tasks

## 1. 互動基礎

- [x] 1.1 新增 `hover_btn`／`hover_shop`／`_cursor_shape` 變數與 `_btn()` 繪圖輔助；`_update_hover()` 尾端計算 hover 目標並切換游標形狀；
  驗證：新增 `tests/ui_ux_test.tscn`（headless），CHECK `hover_fire`、`hover_disabled_fire`（非 build 時為空）、`cursor_school`、`cursor_plunger` OK
- [x] 1.2 `_on_press()` 開頭呼叫 `_update_hover(pos)`；`build` 狀態點球種托盤時顯示說明並 return；
  驗證：CHECK `tray_tap`（無 motion 直接送按下事件 → `hover_ball` 正確、盤面零件未被拿起）OK

## 2. 結算畫面

- [x] 2.1 抽出 `LEVELCLEAR_WAIT`；達標彈窗加高、加金幣資訊與倒數條；驗證：截圖 `v4_40_levelclear.png` 顯示金幣行與倒數條
- [x] 2.2 失敗／全破畫面加 `RES_RETRY`／`RES_MENU` 按鈕（`_btn`），移除「按 R」文字與全破的機台倍率；`_on_press` 加 `over`／`clear` 分支；
  驗證：CHECK `over_retry`、`over_menu`、`clear_retry`、`over_miss`（點彈窗外沒反應）OK，截圖 `v4_40_over.png`、`v4_40_clear.png`

## 3. 商店與 HUD

- [x] 3.1 商店：卡片 hover 浮起、買不起變暗＋「差 N」、刷新停用樣式、刷新／離開改用 `_btn`；`_draw_tooltip` 加商店零件卡分支；
  驗證：CHECK `shop_hover_part`（`hover_shop` 設定）、`shop_hover_sold`（已售出不設）、`reroll_disabled`（金幣不足時不是 hover 目標）OK，截圖 `v4_40_shop.png`
- [x] 3.2 HUD「還差 N 分／已達標」；主按鈕改用 `_btn` 並有 hover；驗證：截圖 `v4_40_build.png`（另：托盤標題改「點選或滑過看說明」、歷關分數改整數顯示、半透明陰影改單一多邊形避免圓角疊色）

## 4. 收尾（在 worktree 分支內）

- [x] 4.1 字型：檢查新字串的每個字都在子集內，缺字就安裝 fontTools 後重跑 `tests/make_font.py`；驗證：Godot `has_char` 檢查無缺字
- [x] 4.2 跑 `ui_fix_test`、`consume_test`、`ui_ux_test` 全部 OK；`sim5` 三流派各 3 關能跑完
- [x] 4.3 `openspec validate improve-ui-ux --strict` 通過

## 5. 合併（等 v4.39 commit 後）

- [x] 5.1 把 `ui-ux-polish` rebase 到含 v4.39 的 main，解衝突（以 v4.39 為底）；驗證：`ui_ux_test`、`ui_fix_test`、`consume_test` 全 OK，重拍 `v4_40_*` 截圖並逐張檢查
- [x] 5.2 README 新增 `## v4.40` 章節；commit `v4.40 ui/ux polish: clickable results, hover feedback, shop clarity`（只 add 本變更的檔案）並快轉合併到 main；
  驗證：`git log` 在 main 上看到 v4.40、主工作目錄不受影響

## Workflow follow-up

- 從乾淨 worktree 匯出 web build，commit `docs: export v4.40 web build`，通知零件 session。
- 封存變更（`/opsx:archive`），同步到 `openspec/specs/ui-*`。
