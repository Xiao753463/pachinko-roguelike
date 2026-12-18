# Proposal

## Why

整理 UI spec 時找到 8 處畫面文字和實際行為對不上的地方：按了沒反應的操作、寫錯的關數和上限，
以及魔王關把所有提示都藏起來。玩家照畫面說明操作會碰壁。先把說明和行為對齊，之後要改 UI 時，spec 才能當作可信的基準。

## What Changes

- **移除右鍵**：`_on_right_click` 縮排錯誤，整段都跑不到，所以右鍵從來沒有作用過。
  如果直接恢復舊程式碼，會出現三個問題：拆掉本球放的零件不會還回擺放額度、拆掉前幾球的零件會讓圖紙從循環中消失、
  丟光手牌會觸發空手自動補牌（等於免費重抽）。決定整段刪除，並拿掉封面「右鍵丟棄」的說明。**行為不變**（本來就沒作用）。
- **達標畫面點擊直接進商店**：畫面寫「點畫面進商店」但點擊無效。改成點擊立刻進商店，2.2 秒自動進商店的行為保留。
- **圖鑑頁 Esc 返回**：提示寫「ESC／C 返回」，但 Esc 沒作用。補上 Esc 返回 `codex_back`。
- **封面與說明文字改用常數**：「共 6 關」改成依 `LEVELS`（目前 9）；「一關 5 顆球」、「抽 4 張，選 1 張」、
  手牌標題的「放 1 張上機台」和底部「最多 5 顆球／關」都改由 `BALLS_PER_LEVEL`／`DRAW_PER_BALL`／`place_cap()`／`balls_max` 產生。
- **擺滿訊息**：「本球 3 個零件已擺滿」改成依 `place_cap()` 顯示實際上限。
- **結算顆數**：達標與失敗畫面的「5 顆球：」改成實際打過的顆數（`ball_scores.size()`）。
- **魔王關顯示提示**：魔王限制列可見時不再隱藏訊息膠囊，改畫在限制列下方（`y = 172`），
  這樣魔王關開球訊息、「拉把沒拉開」「力道不足」等提示看得到，也不會壓到限制列。
- **封面開圖鑑不再當機**（實作驗證時發現的既有 bug，經使用者同意併入）：還沒開局時 `deck` 是 null，
  但盤面／HUD 繪製在 `state != "select"` 時就會讀 `deck.draw_pile`，從封面開圖鑑（按 C 或點按鈕）會中斷；封面按 F1 開 debug 面板同樣會。
  改成沒有對局資料時不畫盤面 UI、debug 面板不讀牌庫。
- **商店貨架可重現**：商店改用以關卡為種子的 RNG（刷新沿用同一個 RNG 往下抽），同一關、同樣的購買／刷新順序會得到相同貨架，
  符合專案「新的隨機都要用關卡種子」的規範。**影響平衡的隨機性**：貨架內容改變，但商品池、價格與格數不變。

## Capabilities

### New Capabilities

（無）

### Modified Capabilities

- `ui-screen-flow`：鍵盤綁定表移除右鍵相關說明並加入圖鑑 Esc；滑鼠路由加入 `levelclear` 點擊進商店。
- `ui-build-controls`：移除「右鍵丟棄／拆除」需求；手牌標題與擺滿訊息改用實際上限。
- `ui-hud`：訊息膠囊在魔王關改畫在限制列下方而不是隱藏；底部規則提示改用 `balls_max`。
- `ui-select-screen`：說明便條的關數、球數、抽牌數與操作鍵位必須和程式常數一致。
- `ui-shop`：貨架改用關卡種子 RNG。
- `ui-codex`：Esc 可返回；從封面開圖鑑（尚未開局）不得出錯。
- `ui-result-screens`：達標畫面可點擊進商店；結算顆數文字改用實際顆數。

## Impact

- 程式：只改 `scripts/v4/game.gd`：`_unhandled_input`（Esc、右鍵分支）、`_on_press`（`levelclear`）、刪除 `_on_right_click`、
  `_drag_update`（訊息）、`_draw_hand`、`_draw_status`、`_draw_message`、`_draw_select`、`_draw_levelclear`、`_draw_over`、
  `_open_shop`／`_roll_shop`／`_reroll_shop`、`_draw`、`_draw_debug`。
- 和進行中的 `fix-ball-inconsistencies`（v4.36）會改到的 `_live_shot`、全破畫面、`add_oil/add_ember` 都不重疊；
  本變更以 **v4.37** 出貨，在 v4.36 合併之後再開始實作，避免同時改 `game.gd` 造成衝突。
- 文件：`README.md` 新增 `## v4.37` 章節，並修正開頭摘要的「共 6 關」；封存時合併進 `openspec/specs/ui-*`，移除已解決的「註：」。
- 字型：新字串若用到新的漢字，需要重跑 `python tests/make_font.py`。
- 測試：`sim5` 不受影響（不經過商店與 UI），照跑三流派確認數字不變；`consume_test` 照跑；
  新增 `tests/ui_fix_test.tscn` 驗證商店可重現與輸入路由；新增 `tests/ui_fix_shots.tscn` 拍封面、圖鑑、魔王關擺盤與結算截圖（不覆寫 `shots5` 的舊截圖）。
