# Spec Delta

## REMOVED Requirements

### Requirement: 刀珠
**Reason**: 路障系統已刪除（從未在遊戲中出現），刀珠的路障削耐久與 `chip` 欄位一併移除；剩下的起始釘行為改寫為「刀珠削耐久」。
**Migration**: 由「刀珠削耐久」需求取代；球種資料的 `chip` 欄位刪除，只保留 `peg_chip`。

## ADDED Requirements

### Requirement: 刀珠削耐久
刀珠 SHALL 對起始釘每次削 2 點耐久（一般球 1）。
這個數值 MUST 來自球種資料表的 `peg_chip`（未填時為 1），任何球種都可以設定。

#### Scenario: 刀珠撞起始釘
- **WHEN** 刀珠撞到剩 2 點的起始釘
- **THEN** 起始釘碎掉，這顆球 `raw += 45`、連擊 +2

#### Scenario: 其他球種設定削耐久
- **WHEN** 某球種資料沒有設定 `peg_chip`
- **THEN** 它每次削起始釘 1 點
