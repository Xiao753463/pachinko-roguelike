# Design

## Context

動機見 proposal.md。需要知道的現況：

- 所有 UI 都在 `scripts/v4/game.gd` 以 `_draw()`／`paint_overlay()` 畫出；hover 只追蹤 `hover_idx`（盤面零件）、`hover_card`（手牌）、`hover_ball`（托盤），
  只在 `InputEventMouseMotion` 時由 `_update_hover()` 更新。
- 觸控在 Godot 預設會模擬成滑鼠按鍵事件，但輕點通常沒有先送 motion，所以 hover 類的 UI 在手機上打不開。
- 進行中的 `redesign-animal-regions`（v4.39）會大改 `game.gd` 的擺盤、零件繪製、封面與圖鑑，也會改 `_draw_tooltip` 中段與 `_draw_hand`。
  本變更在 worktree 分支開發，rebase 時以 v4.39 的版本為準處理衝突。

## Goals / Non-Goals

**Goals:**
- 觸控玩家不會在任何畫面卡住；所有 hover 才看得到的資訊都有點擊替代。
- 互動回饋集中成一個繪圖輔助函式，之後新增按鈕直接沿用。

**Non-Goals:**
- 不碰擺盤／拖曳／旋轉（觸控旋轉已建議零件 session 在 v4.39 處理）。
- 不重畫封面與圖鑑的按鈕外觀（屬於 v4.39 範圍）；只在 `_update_hover` 為它們切換游標形狀。
- 不改任何玩法數值。

## Decisions

### 1. 單一 hover 目標字串 `hover_btn`
`_update_hover()` 尾端依 `state` 計算 `hover_btn`：`"fire"`、`"reroll"`、`"leave"`、`"shop:<i>"`、`"retry"`、`"menu"`、
`"school:<i>"`、`"cdx_open"`、`"cdx_tab0"`、`"cdx_tab1"`、`"cdx_back"`，沒有就是 `""`。另存 `hover_shop`（零件卡索引，給說明視窗用）。
- 用字串而不是多個布林，繪圖端只要 `hover_btn == "leave"` 判斷，新增按鈕不必加變數。
- 停用中的按鈕（非 `build` 的主按鈕、金幣不足的刷新、已售出的卡）不設為 hover 目標，繪圖與游標自然一致。

### 2. 共用按鈕繪圖 `_btn(ci, r, fill, label, size, hovered)`
畫硬陰影（固定位置）→ 本體（hover 時上移 3 px）→ 外框（hover 時 +1.5 px）→ 置中文字。
主按鈕、刷新、離開、結算按鈕都改用它；貨架卡太複雜，只套用「整張上移 3 px＋外框加粗」，在 `_draw_shop` 內處理。

### 3. 游標形狀
`_update_hover()` 算出目標後呼叫 `Input.set_default_cursor_shape()`：`hover_btn != ""` → `CURSOR_POINTING_HAND`；
`build` 狀態的 `hover_idx`／`hover_card`（未放置）或拉把範圍 → `CURSOR_DRAG`；其他 → `CURSOR_ARROW`。只在形狀改變時呼叫。
- 只讀既有的 `hover_idx`／`hover_card` 與既有的矩形常數，不改擺盤邏輯，和 v4.39 衝突最小。

### 4. 觸控：按下時先更新 hover
`_on_press(pos)` 第一行呼叫 `_update_hover(pos)`。`build` 狀態若 `hover_ball >= 0` 就 `return`（顯示說明、不穿透）。
說明會停到下一次 motion 或點擊別處。
- 替代方案是另做「釘選說明」狀態；但 hover 變數本來就會在下次點擊被覆寫，不需要額外狀態。

### 5. 結算按鈕
常數 `RES_RETRY = Rect2(130, 704, 220, 56)`、`RES_MENU = Rect2(370, 704, 220, 56)`，失敗與全破共用（彈窗分別到 y=670／680）。
「換流派」設 `state = "select"`，不清資料：`start_run()` 會全部重建；封面不畫對局 UI。

### 6. 達標畫面倒數條
彈窗加高到 `Rect2(110, 390, 500, 280)`。倒數條寬 300、高 8，長度 `1 - state_t / 2.2`，冷光青填色＋墨框。
2.2 秒常數抽成 `LEVELCLEAR_WAIT`，`_process` 與繪圖共用。

### 7. 商店說明視窗
`_draw_tooltip()` 開頭的 id 判斷加一條 `elif state == "shop" and hover_shop >= 0` 取零件 id，其餘內容沿用（v4.39 改中段文字也會自動套用）。

## Risks / Trade-offs

- [v4.39 大改 `game.gd`，rebase 衝突多] → 修改集中在少數函式；衝突以 v4.39 內容為底、重新套上本變更的增量；rebase 後重跑全部測試與截圖。
- [`Input.set_default_cursor_shape` 在 headless 無作用] → 測試只檢查 `hover_btn`／`_cursor_shape` 變數，不依賴實際游標。
- [觸控點擊後 hover 樣式殘留] → 只是外觀，下次點擊就更新；接受。

## Migration Plan

1. 在 `ui-ux-polish` 分支完成並測試。
2. v4.39 commit 後 rebase 到 main、解衝突、重跑測試／截圖、更新 README `## v4.40`，commit `v4.40 ui/ux polish: ...`。
3. 從乾淨 worktree 匯出 web build，commit `docs: export v4.40 web build`；封存本變更。
