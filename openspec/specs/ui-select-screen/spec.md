# ui-select-screen Specification

## Purpose
描述開局封面：標題、三張流派卡、圖鑑入口與操作說明便條。
實作位置：`scripts/v4/game.gd`（`_draw_select`、`_school_rect`、`_on_press` 的 `select` 分支）；
流派資料來自 `scripts/v4/part_db.gd` 的 `SCHOOLS`。

## Requirements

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

### Requirement: 流派卡片
系統 SHALL 為 `DB.SCHOOLS` 每一項畫一張卡，第 i 張位置 `Rect2(32 + i×220, 330, 204, 380)`。
卡片內容：流派色標題條＋名稱、桃紅「[i+1]　tag」、描述（自動換行）、
牌組中**不重複**的動物清單（最多 8 項，每項有動物色點、名稱、區域小膠囊：區域色底＋區域簡稱「空／陸／海」）。

#### Scenario: 點卡片開局
- **WHEN** 點擊第 i 張卡片範圍
- **THEN** 以 `SCHOOLS[i].id` 呼叫 `start_run()`

#### Scenario: 鍵盤選流派
- **WHEN** 按 `1`／`2`／`3`
- **THEN** 等同點第 1／2／3 張卡

#### Scenario: 牌組有重複卡
- **WHEN** 某流派 `deck` 含兩張同 id 動物
- **THEN** 清單只列一次

### Requirement: 圖鑑入口
封面 SHALL 在 `CDX_OPEN = Rect2(226, 792, 268, 46)` 畫奶油按鈕「動物與球種圖鑑　C」，點擊進入圖鑑（`codex_back = "select"`）。

#### Scenario: 點圖鑑按鈕
- **WHEN** 點擊 `CDX_OPEN`
- **THEN** `state = "codex"`、`codex_tab = 0`

### Requirement: 說明便條
封面 SHALL 在 `Rect2(60, 856, 600, 120)` 畫霧白便條，四行分別說明：
牌庫流程、過關與商店、空／陸／海三區的放置規則（桃紅字）、操作鍵位。
便條中的關數、抽牌數 MUST 由 `LEVELS`、`DRAW_PER_BALL` 產生；操作鍵位 MUST 只列出實際有作用的操作。

#### Scenario: 說明文字與實際規則一致
- **WHEN** 玩家閱讀便條
- **THEN** 文字描述的關數、區域規則、操作與程式行為一致

#### Scenario: 關數
- **WHEN** `LEVELS = 9`
- **THEN** 便條寫「共 9 關」

#### Scenario: 操作鍵位
- **WHEN** 顯示操作鍵位列
- **THEN** 列出拖曳放置、點一下動物轉 45°、Q／E／滾輪微調 15°、拉把發射、1／2／3 選流派、C 圖鑑
- **AND** 不出現「右鍵丟棄」
