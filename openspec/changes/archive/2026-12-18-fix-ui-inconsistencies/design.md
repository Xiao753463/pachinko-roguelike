# Design

## Context

所有改動都在 `scripts/v4/game.gd`（動機見 proposal.md）。需要知道的現況：

- `paint_overlay()` 的繪製順序是「浮字 → 訊息膠囊 → 整頁畫面 → 說明視窗」，所以整頁畫面一定會蓋住訊息膠囊。
- 魔王限制列在 `Rect2(152, 90, 544, 74)`（`y = 90..164`），只在非 `flying` 且鏡頭倍率 `< 1.05` 時畫。
  盤面頂端 `FY0 = 150`，球路預覽小標畫在 `(FX0 + 4, FY0 + 30)`。
- 現有的關卡種子：魔王 `8200 + level×17`、起始釘 `7100 + level×13`、金幣 `3100 + level×29`、
  球組 `9900 + level×37 + ball_pool.size()×5`。商店是唯一還在用全域 `randi()` 的關卡內容。
- 進行中的 `fix-ball-inconsistencies`（v4.36）也會改 `game.gd`：`_live_shot`、`_draw_allclear`、`add_oil/add_ember`、`_collect_coins`。

## Goals / Non-Goals

**Goals:**
- 每項修正只動最小範圍，不重排既有版面。
- 新加的隨機性沿用專案的「關卡種子」寫法。

**Non-Goals:**
- 不重新設計右鍵或「收回零件」的功能（使用者決定直接移除）。
- 不讓牌庫洗牌（`deck_mgr` 用 `Time` 當種子）變成可重現，那是另一個議題。
- 不改整頁畫面蓋住訊息膠囊的繪製順序。
- 不改 `_draw_allclear`（避開 v4.36 的改動範圍）。

## Decisions

### 1. 右鍵：整段刪除，不做替代
刪掉 `_on_right_click()` 以及 `_unhandled_input` 裡的 `MOUSE_BUTTON_RIGHT` 分支。
- 另一種作法是保留函式但修正縮排並補上防呆（還額度、還圖紙、禁拆起始釘、丟牌不觸發補牌），但這等於設計一個新功能，
  而且「丟光手牌重抽」的平衡影響需要另外評估。使用者已選擇移除。
- `deck.add` 與 `board.remove_idx` 仍有其他呼叫者（商店、`_start_level`），不能一起刪。

### 2. 達標畫面點擊：在 `_on_press` 加 `levelclear` 分支並呼叫 `_open_shop()`
- 保留 `_process` 裡 `state_t > 2.2` 的自動進店，兩條路都呼叫同一個 `_open_shop()`。
  `_open_shop()` 會先把 `state` 改成 `shop`，所以同一幀不會進兩次。
- 達標爆牌（`gate_t`）在進商店後仍會計時到 1.15 秒結束，但商店整頁會蓋住它，不需要特別取消。
- 另一種作法是把畫面文字改成「即將進入商店…」。不採用：可以跳過等待的體驗比較好，改動也一樣小。

### 3. 圖鑑 Esc：在 `KEY_ESCAPE` 分支先判斷 `codex`
`codex` 的判斷必須放在 `shop` 之前，並且直接 `return`。從商店開圖鑑時 `state == "codex"`，不會誤觸 `_leave_shop()`。

### 4. 文字常數化
- 封面：`LEVELS`、`BALLS_PER_LEVEL`、`DRAW_PER_BALL`、`PLACE_PER_BALL` 用 `%d` 帶入；操作列刪掉「右鍵丟棄」。
- 手牌標題、擺滿訊息改用 `place_cap()`；底部規則列改用 `balls_max`。
- 結算的「N 顆球：」用 `ball_scores.size()`，因為那才是實際打過的顆數；`balls_max` 在提前過關時不對。

### 5. 魔王關訊息膠囊：移到 `y = 172`，不再隱藏
在 `_draw_message` 計算 `boss_bar_visible = boss and state != "flying" and cam_zoom < 1.05`
（和 `_draw_boss_chips` 的顯示條件相同），成立時 `r.position.y = 172`，否則維持 `112`。
- 172 在限制列下緣（164）往下 8 px，膠囊高 28，所以佔 `172..200`，位置在盤面頂端。
- 膠囊會暫時蓋住球路預覽小標（`y = 180`）。小標是常駐提示，而 Overlay 層在主層之上，所以訊息仍可讀；接受這個短暫重疊。
- 考慮過的替代方案：(a) 訊息顯示時暫時蓋住限制列 → 玩家剛好最需要看限制時被擋住；
  (b) 移到手牌上方 → 離拉把與 HUD 太遠，和一般關位置差太多。

### 6. 商店 RNG：成員變數 `shop_rng`，開店時以關卡重設種子
- `_open_shop()` 設定 `shop_rng.seed = 5300 + level × 43`，`_roll_shop()` 的兩段 Fisher–Yates 改用 `shop_rng.randi_range(0, i)`。
- `_reroll_shop()` 不重設種子，沿用同一個 `shop_rng` 繼續抽，所以「第 k 次刷新」也可以重現。
- 種子不納入 `ball_pool.size()`：已解鎖球種數量已經會改變上架格數與球種候選，再放進種子沒有額外好處。
- `5300 + level×43` 與現有四組種子在 1..9 關都不會重複（各組基數相差 ≥ 1000，增量都 < 400）。

### 7. 尚未開局時的繪製保護（實作中追加）
`_draw()` 裡畫盤面零件、HUD、手牌、狀態列的區塊條件由 `state != "select"` 改成 `state != "select" and deck != null`；
`_draw_debug` 的牌庫那一行在 `deck == null` 時顯示 `-`。
- 用 `deck != null` 當「已開局」的判斷，因為 `deck` 只在 `start_run()` 建立，而且所有出錯的讀取都是它。
- 另一種作法是在 `codex` 狀態一律不畫盤面。不採用：從商店開圖鑑時底下有盤面也無妨（整頁蓋住），沒必要改那條路徑。

## Risks / Trade-offs

- [與 v4.36 同時改 `game.gd` 造成合併衝突] → 等 `fix-ball-inconsistencies` 合併後才開始實作；本變更碰到的函式與它不重疊，衝突只會發生在行號附近。
- [達標後立刻點擊，玩家看不到爆牌動畫] → 這是玩家主動選擇；不點擊仍會完整播放。
- [魔王關訊息蓋住球路預覽小標] → 訊息只顯示 1.4～5 秒，之後小標就露出來。
- [商店變成可重現，玩家可以靠讀檔／重開記貨架] → 遊戲沒有存檔，重開會從第 1 關開始，影響很小；而且與起始釘、金幣、球組一致。
- [新字串用到字型子集沒有的漢字] → 優先沿用已有的字；實作後一律重跑 `python tests/make_font.py`，並用 `font_check` 檢查。

## Migration Plan

1. 等 v4.36 合併到 `main`。
2. 實作並驗證後，以 `v4.37 fix ui text and input inconsistencies` 提交，web build 另開 commit。
3. 封存本變更，把 delta 合併進 `openspec/specs/ui-*`，並移除主 spec 中已解決的「註：」。
4. 回滾：直接 revert v4.37 那個 commit 即可，沒有資料或存檔格式改動。
