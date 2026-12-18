# Spec Delta

## MODIFIED Requirements

### Requirement: 封面版面
`state == "select"` 時系統 SHALL 以整頁深紫洞穴背景蓋住盤面，由上而下畫：
白色大標「彈珠台」、冷光青膠囊「ROGUELIKE」、副標「夜市彈珠台・平塗粗框版」、兩行玩法簡述、
三張流派卡、圖鑑按鈕、說明便條、底部三顆裝飾水晶與一行提示。
玩法簡述中的每關球數與每球抽牌／擺放張數 MUST 由 `BALLS_PER_LEVEL`、`DRAW_PER_BALL`、`PLACE_PER_BALL` 產生。

#### Scenario: 進入封面
- **WHEN** 遊戲啟動
- **THEN** 封面完整顯示，盤面、HUD、手牌皆不可見

#### Scenario: 玩法簡述
- **WHEN** `BALLS_PER_LEVEL = 5`、`DRAW_PER_BALL = 4`、`PLACE_PER_BALL = 1`
- **THEN** 簡述寫「一關 5 顆球．每球從牌庫抽 4 張，選 1 張擺上機台」；常數改變時文字跟著改變

### Requirement: 說明便條
封面 SHALL 在 `Rect2(60, 856, 600, 120)` 畫霧白便條，四行分別說明：
牌庫流程、過關與商店、三層盤面分工（桃紅字）、操作鍵位。
便條中的關數、抽牌數 MUST 由 `LEVELS`、`DRAW_PER_BALL` 產生；操作鍵位 MUST 只列出實際有作用的操作。

#### Scenario: 說明文字與實際規則一致
- **WHEN** 玩家閱讀便條
- **THEN** 文字描述的關數、操作與程式行為一致

#### Scenario: 關數
- **WHEN** `LEVELS = 9`
- **THEN** 便條寫「共 9 關」

#### Scenario: 操作鍵位
- **WHEN** 顯示操作鍵位列
- **THEN** 列出拖曳放置、Q／E 旋轉、滾輪微調、拉把發射、1／2／3 選流派、C 圖鑑
- **AND** 不出現「右鍵丟棄」
