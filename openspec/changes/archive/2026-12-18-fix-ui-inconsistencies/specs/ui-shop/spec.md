# Spec Delta

## MODIFIED Requirements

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
