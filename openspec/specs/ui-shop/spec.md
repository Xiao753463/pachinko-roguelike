# ui-shop Specification

## Purpose
描述過關後的金幣商店：貨架組成、價格、購買／刷新／離開，以及畫面版面。
實作位置：`scripts/v4/game.gd`（`_open_shop`、`_roll_shop`、`_part_price`、`_ball_price`、`_buy_shop`、
`_reroll_shop`、`_leave_shop`、`_draw_shop`、`_shop_rect`）。

## Requirements

### Requirement: 開店
`levelclear` 停留 2.2 秒後系統 SHALL 呼叫 `_open_shop()`：`state = "shop"`、重新上架、
訊息列顯示「商店開張：金幣 N　零件 +2 張／球種解鎖」2.4 秒。

#### Scenario: 過關進商店
- **WHEN** `levelclear` 的 `state_t > 2.2`
- **THEN** 進入 `shop` 並顯示新貨架

### Requirement: 貨架組成
貨架 SHALL 有 `SHOP_SLOTS = 6` 格，2 欄 × 3 列，第 i 格 `Rect2(40 + (i%2)×340, 302 + (i/2)×152, 300, 148)`。
已解鎖球種 `< MAX_BALL_TYPES (3)` 時：4 格不重複零件＋2 格**未解鎖**球種；否則 6 格都是零件。
零件從 `DB.PARTS` 洗牌後挑，球種從 `BDB.SPECIALS` 扣掉已解鎖後洗牌挑。
洗牌 MUST 使用以關卡數決定種子的 RNG（開店時重設），MUST NOT 使用全域亂數；刷新沿用同一個 RNG 繼續抽。

#### Scenario: 已解鎖 3 種球
- **WHEN** `ball_pool.size() == 3` 時開店
- **THEN** 6 格全部是零件，不出現球種

#### Scenario: 同一關重玩
- **WHEN** 兩次在同一關、同樣已解鎖球種的情況下開店
- **THEN** 兩次的 6 格貨架內容與順序完全相同

#### Scenario: 刷新可重現
- **WHEN** 兩次在同一關開店後都刷新 2 次
- **THEN** 兩次的第 1 次刷新結果相同、第 2 次刷新結果也相同

#### Scenario: 不同關卡
- **WHEN** 分別在第 1 關與第 2 關後開店
- **THEN** 使用不同的種子，貨架一般會不同

### Requirement: 價格
零件價格 SHALL 為 `max(8, round(cost × 0.8))`（`cost` 取自零件表，預設 100）；
球種價格為 `round(BALL_COST[id] × 0.8)`（未列出的預設 160）。

#### Scenario: 零件 cost 40
- **WHEN** 上架 `cost = 40` 的零件
- **THEN** 標價 32

### Requirement: 購買
點擊未售出的貨架格 SHALL 嘗試購買。金幣足夠時扣款並標記已售出：
零件 → 牌庫加入**兩張**該零件；球種 → 加入 `ball_pool`（下一關起每關最多抽 3 種進球組）。

#### Scenario: 買零件
- **WHEN** 金幣足夠時點零件格
- **THEN** `coin_total -= price`、`deck.add([id, id])`
- **AND** 底部提示與訊息列顯示「買下「名稱」　牌庫 +2 張」2 秒，畫面放一圈黃色環

#### Scenario: 買球種
- **WHEN** 金幣足夠時點球種格
- **THEN** `ball_pool.append(id)`，提示「解鎖球種「名稱」　下一關起每關最多 3 種」，放冷光青環

#### Scenario: 金幣不夠
- **WHEN** `coin_total < price`
- **THEN** 不購買，提示「金幣不夠，還差 N」1.8 秒

#### Scenario: 點已售出的格子
- **WHEN** 點擊 `sold == true` 的格子
- **THEN** 沒有反應

### Requirement: 刷新
`SHOP_REROLL = Rect2(46, 1036, 190, 56)` SHALL 以 `SHOP_REROLL_COST = 20` 金幣重新上架全部 6 格。
金幣不足時刷新鈕 SHALL 呈現停用樣式（灰色底、文字標「金幣不足」），游標停留時也不浮起。

#### Scenario: 金幣足夠刷新
- **WHEN** `coin_total >= 20` 時點刷新
- **THEN** 扣 20 金幣、重新上架，提示「換一批新貨（-20 金幣）」

#### Scenario: 金幣不足刷新
- **WHEN** `coin_total < 20`
- **THEN** 不刷新，提示「刷新要 20 金幣」

#### Scenario: 停用樣式
- **WHEN** `coin_total < 20` 時顯示商店
- **THEN** 刷新鈕為灰色並寫「刷新（金幣不足）」，不使用可互動的奶油色

### Requirement: 離開
`SHOP_LEAVE = Rect2(424, 1036, 250, 56)` 主按鈕 SHALL 顯示「前往第 N+1 關」，最後一關改為「收工・全台制霸」。
點擊、Enter、Space、Esc 都會離開（流程見 `ui-screen-flow`）。

#### Scenario: 最後一關的商店
- **WHEN** `level >= LEVELS` 時離開商店
- **THEN** 進入 `clear`，畫面大震動

### Requirement: 商店版面
商店頁 SHALL 以 `_page_bg` 蓋住盤面，由上而下畫：黃色爆星標題「金 幣 商 店」、黃色金幣膠囊、
奶油緞帶副標「彈珠撿到的金幣，換零件或解鎖球種」、6 格貨架、牌庫／本關撿到金幣、已解鎖球種清單、
三顆裝飾金幣、刷新與離開按鈕、提示列與最下方金幣說明。
買不起的未售出貨架卡 SHALL 整張變暗，並在價格膠囊下方以桃紅字標「差 N」。

#### Scenario: 貨架卡片
- **WHEN** 畫任一貨架格
- **THEN** 頂部 6 px 稀有度色條（普通銀、稀有丹寧藍、史詩桃紅、傳說黃、球種冷光青）、
  左側圖示（零件用 `_draw_icon`，球種畫實體球＋tag）、名稱（字級 19 逐級縮到 11）、「稀有度・分類」、描述
- **AND** 右上價格膠囊：買得起且未售出為黃色，否則灰粉 `#d9c6cf`
- **AND** 已售出時中央蓋斜 -0.2 rad 的桃紅「已售出」章

#### Scenario: 買不起的卡
- **WHEN** 某未售出商品價格 120、`coin_total = 61`
- **THEN** 該卡蓋一層半透明深色，價格膠囊下方寫「差 59」

#### Scenario: 提示列
- **WHEN** `shop_note_t > 0`
- **THEN** `y = 1004` 以黃字顯示 `shop_note`；否則顯示預設說明「零件：牌庫 +2 張　球種：解鎖後每關最多 3 種　ESC 離開」

### Requirement: 商品詳細說明
游標停在未售出的**零件**貨架卡上時，系統 SHALL 顯示與盤面零件相同的懸浮說明視窗（名稱、分類、尺寸、效果摘要、描述）。
球種貨架卡的描述已完整顯示在卡上，不另外跳說明。觸控玩家點一下貨架卡即購買，不經過說明視窗。

#### Scenario: 懸停零件卡
- **WHEN** 游標停在第 2 格（零件）上
- **THEN** 顯示該零件的懸浮說明視窗，內容與盤面上同一零件的說明相同

#### Scenario: 懸停球種卡
- **WHEN** 游標停在球種貨架卡上
- **THEN** 不顯示懸浮說明視窗，只有卡片的 hover 浮起效果

#### Scenario: 懸停已售出的卡
- **WHEN** 游標停在已售出的零件卡上
- **THEN** 不顯示懸浮說明視窗
