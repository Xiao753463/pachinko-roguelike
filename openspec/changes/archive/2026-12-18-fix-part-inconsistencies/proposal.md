# Proposal

## Why

寫零件系統 spec（`part-catalog`／`part-geometry`／`part-board`／`part-deck`）時，找到幾處程式與畫面、資料或專案規範對不上的地方。
最嚴重的是機械零件的碰撞體和畫面方向不一致：旋轉靶、擺動槓桿在 0° 擺放時，球撞的是一根跟畫面**垂直**的看不見的桿子。
先把這些落差對齊，零件 spec 才能當作調平衡與新增零件的可信基準。

## What Changes

- **機械零件碰撞體對齊畫面**：`CapsuleShape2D` 預設沿 Y 軸，但旋轉靶／擺動槓桿沿 X 軸繪製，
  所以只有 90°／270° 對得上，0°／180°／斜角時碰撞桿和畫面垂直。改成膠囊一律沿本體的 X 軸。
  膠囊長度改用**資料尺寸**的長邊，不再用旋轉後的佔格框，轉盤斜擺時葉片不會變長；繪製也改用同一個長度。
  **影響平衡**：0° 擺放的旋轉靶與擺動槓桿實際撞擊範圍改變（不在起始牌庫，只能從商店買）。
- **弧形板斜擺的碰撞範圍**：碰撞切片改用資料尺寸計算（和繪製一致），45° 時碰撞外緣從 59 px 縮回 38.7 px。
  0°／90° 不變。
- **圓形零件的佔格不隨旋轉變大**：`circle`／`badge` 旋轉後形狀不變，佔格框固定為資料尺寸（圓釘 45° 從 3×3 變回 2×2）。
  修正 `foot()` 註解中「0／90 度回到原始 w×h」的錯誤描述，記明長條零件的佔格是依桿長計算的緊湊框。
- **刪除路障死碼**：`seed_obstacles` 從來沒有被呼叫。刪除 `board.gd` 的路障系統、`ball_mgr` 的路障碰撞分支、
  `game.gd` 的 `on_obstacle_hit`／`_draw_obstacles`、球種資料的 `chip` 欄位，以及 `board.gd` 沒用到的 `_bar_len`／`_bar_rot`／`_tri_points`。
  **行為不變**（本來就不會出現）。
- **零件資料改由程式讀取，行為不變**：
  - 加速道／倍率帶的連擊改讀零件的 `combo` 欄位（現值 2／1，與寫死的值相同）。
  - 旋轉方向改為 `資料 spin × 位置奇偶`；轉盤的 `spin` 從 −1 改成 1，結果和現在相同，之後設 −1 就能整體反向。
  - 刪除沒被讀取的複製洞 `p = 0.5`。
  - 分裂器、複製洞的說明改成實際上限（分身最多 2 層、場上最多 6 顆）。
  - `PARTS` 的 `cat` 改用 `CAT_*` 常數，新增 `CAT_AUX = "輔助裝置"`。
- **牌庫洗牌改用關卡種子**：每關開始時以 `8300 + level × 41` 重新設定牌庫 RNG 並洗牌，
  同一關、同樣的購買順序會抽到相同的手牌，符合專案「新的隨機都要用關卡種子」的規範。
  **影響隨機性**：抽牌順序改變，但牌的組成不變。
- 右鍵拆除／丟棄的死碼**不在本變更處理**，由 `fix-ui-inconsistencies`（v4.37）刪除。

## Capabilities

### New Capabilities

（無）

### Modified Capabilities

- `part-catalog`：分類改用常數並加入「輔助裝置」；數值表移除複製洞 `p`、轉盤 `spin` 改為 1，刪除已解決的「註：」。
- `part-geometry`：圓形佔格不隨旋轉變化；弧形與機械零件的碰撞體改用資料尺寸；膠囊沿本體 X 軸；旋轉方向納入資料 `spin`。
- `part-board`：移除路障需求與可放置判定中的路障條件；放置時的旋轉方向納入資料 `spin`。
- `part-deck`：起始牌庫與換關時用關卡種子洗牌。
- `ball-lifecycle`：「起始釘與路障耐久」改名為「起始釘耐久」並移除路障；場效果的連擊改讀零件資料；剛體碰撞對象移除路障。
- `ball-types`：刀珠只保留削起始釘耐久（`peg_chip`），移除 `chip`。
- `ui-flight-feedback`：事件浮字移除路障。

## Impact

- 程式：`scripts/v4/part_geom.gd`、`board.gd`、`part_db.gd`、`ball_mgr.gd`、`ball_db.gd`、`deck_mgr.gd`、`game.gd`
  （`start_run`／`_start_level` 的牌庫種子、`_draw_rotor_part`、刪除路障繪製與回呼）。
- 測試：新增 `tests/part_fix_test.tscn`（headless）；`tests/ball_type_test.gd` 移除路障相關的 CHECK；
  `tests/shots5.gd` 移除路障截圖段落；`consume_test`、`sim5` 三流派照跑。
- 文件：`README.md` 新增 `## v4.38` 章節；封存時合併進 `openspec/specs/*`。
- 順序：`game.gd` 也正在被 `fix-ui-inconsistencies`（v4.37）修改。本變更以 **v4.38** 出貨；
  不碰 `game.gd` 的部分先做，`game.gd` 與路障刪除等 v4.37 commit 之後再做。
- 字型：說明文字若有新漢字，重跑 `python tests/make_font.py`。
