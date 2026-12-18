# part-deck Specification

## Purpose
描述零件卡（圖紙）的循環：起始牌庫、每顆球抽 4 放 1、棄牌與洗牌、換關回收、商店加牌。
實作位置：`scripts/v4/deck_mgr.gd`（`draw_pile`、`discard_pile`、`draw`、`discard`、`add`、`reshuffle`），
`scripts/v4/game.gd`（`start_run`、`_start_level`、`_refill_hand`、`_recycle_hand`、`_launch`、`_buy_shop`）。
迴歸測試：`tests/consume_test.tscn`（預期 `CHECK1..6 OK`）。手牌列與拖曳 UI 見 `ui-build-controls`，商店見 `ui-shop`。

## Requirements

### Requirement: 卡片位置
每張零件卡在任一時刻 SHALL 恰好位於一個地方：牌庫 `draw_pile`、棄牌區 `discard_pile`、手牌 `hand`，
或以零件的形式擺在機台上。任何流程 MUST NOT 讓同一張卡同時出現在兩處、憑空消失或被複製；
卡片數量只會因為商店購買而增加。

#### Scenario: 一關內的總數
- **WHEN** 一關進行中沒有購買
- **THEN** 牌庫 + 棄牌 + 未放置手牌 + 機台上來自卡片的零件數，等於開局牌庫張數加上已購買張數

### Requirement: 起始牌庫
開新局時 SHALL 以 `DB.deck_for(school_id)` 建立牌庫（見 `part-catalog`「起始流派牌庫」），棄牌區為空。
每關開始時（含第 1 關），在換關回收之後、補牌之前，系統 MUST 呼叫 `deck.reseed(8300 + level × 41)`：
以這個種子重設牌庫 RNG 並洗一次牌庫。關內之後的洗牌（棄牌洗回、商店加牌）沿用同一個 RNG 序列，
所以同一關、同樣的牌庫內容與操作順序會抽到相同的手牌。

#### Scenario: 鋼釘流開局
- **WHEN** 選鋼釘流開新局
- **THEN** 牌庫 8 張、棄牌區 0 張，第 1 顆球抽到其中 4 張

#### Scenario: 重開同一局
- **WHEN** 以同一流派開兩次新局
- **THEN** 兩次第 1 關第 1 顆球的手牌完全相同

### Requirement: 每顆球抽 4 張
每顆球進入擺盤前（關卡開始、上一顆球結算後），系統 SHALL 呼叫 `_refill_hand()`：
先把手上殘留的未放置卡丟進棄牌區，再從牌庫頂端抽 `n = min(DRAW_PER_BALL = 4, 牌庫張數)` 張；
若 `n < 4`，抽完後把棄牌區洗回牌庫（**這一回合**手牌就是不足 4 張，下一回合才有完整的 4 張）。
抽完後 `place_left = place_cap()`。

#### Scenario: 牌庫只剩 1 張
- **WHEN** 牌庫剩 1 張、棄牌區 3 張時補牌
- **THEN** 手牌只有 1 張，接著棄牌區的 3 張洗回牌庫

#### Scenario: 空手保險
- **WHEN** `build` 狀態手牌為空但牌庫＋棄牌還有卡
- **THEN** 自動補牌（見 `ui-screen-flow`「擺盤補牌保險」）

### Requirement: 每顆球放 1 張
每顆球最多 SHALL 從手牌放 `place_cap() = PLACE_PER_BALL (1) + place_extra` 張卡上機台；
放上機台的卡標記 `placed`，它的零件留在機台，**這一關內不再回到循環**。
移動機台上已有的零件（不論是哪一顆球放的）不消耗額度。

#### Scenario: 放第二張
- **WHEN** 本球已放 1 張後再拖曳另一張手牌
- **THEN** `drag_valid` 為 false，無法放置，並提示已擺滿

註：`place_extra` 目前沒有任何地方會增加，所以額度固定為 1。

### Requirement: 發射時棄牌
發射時系統 SHALL 呼叫 `_recycle_hand()`：所有未放置的手牌進棄牌區，手牌清空。

#### Scenario: 放 1 丟 3
- **WHEN** 手牌 4 張、放了其中 1 張後發射
- **THEN** 其餘 3 張進棄牌區，放上去的那張不在牌庫、棄牌區或手牌中

### Requirement: 換關回收
進入下一關時（`level > 1`），系統 SHALL 先把機台上所有**非起始釘**零件的 id 加回牌庫，
再把棄牌區洗回牌庫，然後才清空盤面。起始釘 MUST NOT 被加進牌庫。

#### Scenario: 分裂器回到循環
- **WHEN** 第 1 關把唯一一張分裂器放上機台，然後進入第 2 關
- **THEN** 牌庫＋棄牌＋手牌中恰好有 1 張分裂器（`consume_test` CHECK6）

註：回收依據是「機台上的零件」而不是卡片紀錄，所以任何非起始釘零件都會變成一張卡回到牌庫，
包括自動擺盤（測試用 `auto_build`）放下的零件。

### Requirement: 商店加牌
在商店買下零件 SHALL 把**兩張**該零件加入牌庫並重新洗牌（`deck.add([id, id])`）。

#### Scenario: 買下倍率靶
- **WHEN** 在商店以 144 金幣買下倍率靶
- **THEN** 牌庫多 2 張倍率靶，牌庫順序重新洗過

### Requirement: 手動丟棄（未生效）
設計上擺盤時右鍵未放置的手牌 SHALL 直接丟進棄牌區；右鍵拆除本回合從手牌放上的零件時，圖紙還回牌庫。

#### Scenario: 右鍵點手牌
- **WHEN** `build` 狀態右鍵點一張未放置的手牌
- **THEN** 設計上該卡進棄牌區；目前實際沒有反應

註：`_on_right_click` 目前整段是死碼（見 `ui-build-controls`「右鍵丟棄／拆除」），這兩個行為都不會發生。
