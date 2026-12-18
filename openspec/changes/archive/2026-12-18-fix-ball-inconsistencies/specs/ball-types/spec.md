# Spec Delta

## MODIFIED Requirements

### Requirement: 資料驅動的球種表
每個球種 SHALL 是 `ball_db.gd` `TYPES` 裡的一筆資料，特殊球種的 id 另外列在 `SPECIALS`。
欄位：`name tag color r mass eff desc`，可選 `mat_bounce gain_mul settle_mul` 與各行為的參數欄位。
查詢 MUST 透過 `BDB` 的靜態函式；未知 id 退回 `basic`，未填的參數取基本珠的預設值。

#### Scenario: 球種參數表
- **WHEN** 讀取 `TYPES` 與 `game.gd` 的 `BALL_COST`
- **THEN** 12 種球的數值如下表

| id | 名稱 | r | mass | mat_bounce | gain_mul | settle_mul | 商店原價 |
|---|---|---|---|---|---|---|---|
| basic | 基本珠 | 25 | 0.8 | — | 1.0 | 1.0 | — |
| oil | 油膩珠 | 25 | 0.85 | — | 1.0 | 1.0 | 100 |
| fat | 大肥珠 | 40 | 2.6 | 0.2 | 1.0 | 1.0 | 170 |
| blade | 刀珠 | 26 | 0.9 | — | 1.0 | 1.0 | 160 |
| spider | 蜘蛛珠 | 22 | 0.7 | — | 1.0 | 1.0 | 140 |
| hive | 蜂巢珠 | 24 | 0.8 | — | 1.0 | 1.0 | 170 |
| rubber | 彈簧珠 | 24 | 0.45 | 1.0 | 1.0 | 1.0 | 140 |
| ember | 火焰珠 | 25 | 0.8 | — | 1.0 | 1.0 | 160 |
| mult | 倍率珠 | 24 | 0.8 | — | 0.7 | 1.0 | 200 |
| coin | 金幣珠 | 25 | 0.85 | — | 0.6 | 2.0 | 220 |
| fuse | 炸藥珠 | 26 | 0.9 | — | 1.0 | 1.0 | 160 |
| lucky | 幸運珠 | 23 | 0.75 | — | 1.0 | 1.0 | 200 |

#### Scenario: 查詢未知球種
- **WHEN** 以不存在的 id 呼叫 `BDB.def()`
- **THEN** 回傳基本珠的資料

### Requirement: 刀珠
刀珠 SHALL 對路障每次削 3 點耐久（一般球 1）、對起始釘每次削 2 點耐久（一般球 1）。
這兩個數值 MUST 來自球種資料表（路障 `chip`、起始釘 `peg_chip`，未填時為 1），任何球種都可以設定。

#### Scenario: 刀珠撞路障
- **WHEN** 刀珠撞到剩 3 點的路障
- **THEN** 路障爆掉，這顆球 `raw += 55`、連擊 +2

#### Scenario: 其他球種設定削耐久
- **WHEN** 某球種資料設定 `chip = 2` 但沒有設定 `peg_chip`
- **THEN** 它每次削路障 2 點、削起始釘 1 點

## ADDED Requirements

### Requirement: 球種行為依 eff 分派
球的特殊行為 SHALL 由球種資料的 `eff` 欄位決定，行為的數值 MUST 讀自同一筆資料；
程式 MUST NOT 以球種 id 判斷行為。`eff` 為空或未知時，球的行為與基本珠相同。
新增一個使用既有 `eff` 的球種，只需在資料表加一筆並把 id 加進 `SPECIALS`。

#### Scenario: 用既有行為新增球種
- **WHEN** 資料表新增一個 `eff = "rubber"`、反彈衝量 300 的球種
- **THEN** 它每次碰撞額外得到 300 px/s 的反彈速度，不需要修改碰撞程式

#### Scenario: 未知 eff
- **WHEN** 某球種的 `eff` 是程式不認得的值
- **THEN** 它只依資料表的物理參數運作，沒有任何特殊行為，也不報錯

#### Scenario: 現有球種數值不變
- **WHEN** 以資料驅動的版本執行 11 種特殊球
- **THEN** 每種球的行為數值與本變更前相同（見本規格各球種需求）
