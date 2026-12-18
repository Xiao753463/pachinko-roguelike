# Spec Delta

## MODIFIED Requirements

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
