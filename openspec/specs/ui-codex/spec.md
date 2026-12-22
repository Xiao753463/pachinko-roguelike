# ui-codex Specification

## Purpose
描述圖鑑頁：零件與球種兩個分頁的卡片牆、分頁切換與返回。
實作位置：`scripts/v4/game.gd`（`_draw_codex`、`CDX_*` 常數、`_on_press` 的 `codex` 分支）。

## Requirements

### Requirement: 資料驅動的圖鑑內容
圖鑑 SHALL 直接列出 `DB.card_ids()`（動物頁，不含場地石頭）與 `BDB.TYPES`（球種頁）的所有項目，標題顯示數量：
「動物圖鑑　N 種」、「球種圖鑑　M 顆」；分頁按鈕寫「動物 N」「球種 M」。
動物依 `REGION_ORDER`（空 → 陸 → 海）排序，同區照資料表順序。新增動物或球種 MUST NOT 需要修改圖鑑程式碼。

#### Scenario: 新增一個零件
- **WHEN** `part_db.gd` 的 `PARTS` 多一隻非 `wild` 的動物
- **THEN** 動物頁標題數字 +1，卡片牆在該區域的最後多一張卡

### Requirement: 零件分頁版面
動物頁 SHALL 用 4 欄小卡：每張 164×108，間距 4，起點 `(26, 200)`。
卡片內容：稀有度色條、動物圖示、名稱（字級 14 逐級縮到 9）、「區域簡稱・分類」、描述（8 號字自動換行）。
副標「空、陸、海三區各有動物：鳥在天上、走獸在陸地、魚蟹與洞口在海裡」。

#### Scenario: 卡片超出可視範圍
- **WHEN** 某張卡的底邊 `> 1108`
- **THEN** 該卡不畫（目前 4 欄可容納 8 列 = 32 張，`card_ids()` 有 29 項，全部畫得下）

### Requirement: 球種分頁版面
球種頁 SHALL 改用 3 欄大卡：每張 220×190，間距 8，起點 `(24, 200)`，讓球體看得清楚。
卡片內容：色條（基本珠冷光青、特殊桃紅）、半徑 28 的實體球＋tag、名稱（17 號）、
「球種・基本珠／特殊」、描述（11 號）。副標「開局 5 顆全是基本珠，其餘 M-1 種到商店解鎖」。

#### Scenario: 球種數量上限
- **WHEN** 球種頁排版
- **THEN** 3 欄可容納 4 列 = 12 張；`BDB.TYPES` 超過 12 項時多出的卡不會顯示

### Requirement: 分頁與返回按鈕
圖鑑底部 SHALL 有三顆按鈕：`CDX_TAB_PARTS`「零件 N」、`CDX_TAB_BALLS`「球種 M」、`CDX_BACK`「返回」（桃紅）。
目前分頁的按鈕為冷光青，另一顆為奶油色。點返回、按 `C` 或按 Esc 都 MUST 回到開啟圖鑑前的畫面。

#### Scenario: 切換分頁
- **WHEN** 點 `CDX_TAB_BALLS`
- **THEN** `codex_tab = 1`，畫面換成球種頁

#### Scenario: 返回
- **WHEN** 點 `CDX_BACK`、按 `C` 或按 Esc
- **THEN** 回到 `codex_back`（`select` 或 `shop`）

#### Scenario: 底部提示
- **WHEN** 顯示圖鑑頁
- **THEN** 底部提示「ESC／C 返回」與實際行為一致

### Requirement: 尚未開局也能開圖鑑
從封面開啟圖鑑時，玩家還沒有開局（沒有牌庫、盤面與球組），系統 SHALL 正常顯示圖鑑，
MUST NOT 讀取不存在的對局資料而出錯。圖鑑底下的盤面與對局 UI 只在已經開局時才畫。
同理，封面按 `F1` 開 debug 面板時，牌庫欄位 MUST 在沒有牌庫時略過，不得出錯。

#### Scenario: 啟動後直接開圖鑑
- **WHEN** 遊戲剛啟動、還沒選流派，在封面按 `C` 或點圖鑑按鈕
- **THEN** 圖鑑正常顯示，沒有腳本錯誤；按 Esc 或 `C` 回到封面

#### Scenario: 封面開 debug 面板
- **WHEN** 遊戲剛啟動，在封面按 `F1`
- **THEN** debug 面板顯示，牌庫欄位顯示為空，沒有腳本錯誤
