# ui-visual-style Specification

## Purpose
描述所有 UI 共用的美術規則、色票、繪圖工具、字型與文字規範。
實作位置：`scripts/v4/comic.gd`（色票與繪圖函式）、`scripts/v4/game.gd`（`C_*` 常數、`_get_ui_font`、`_text`、`_wrap_ci`）、
`assets/ui_font.otf`、`tests/make_font.py`、`tests/font_check.tscn`。

## Requirements

### Requirement: 全程序化繪製
所有 UI SHALL 以 `_draw()`／`paint_overlay()` 的繪圖指令產生。MUST NOT 新增圖片或貼圖資源，
MUST NOT 在 `.tscn` 裡用 Control 節點組 UI。唯一的資產是 `assets/ui_font.otf`。

#### Scenario: 新增一個面板
- **WHEN** 需要新的 UI 面板
- **THEN** 用 `COMIC.rrect`／`rrect_outline`／`panel`／`box` 等函式畫出，不引入 Texture 或 Control 節點

### Requirement: 平塗粗框漫畫風
UI SHALL 遵守：平塗色塊、墨紫黑 `#17142b` 粗外框（面板 4–6 px、小元件 2–3.5 px）、
單一位移的硬陰影（約 `(0, 5..10)`、半透明深色），MUST NOT 使用漸層或柔光暈。

#### Scenario: 面板陰影
- **WHEN** 畫任何浮起的面板或按鈕
- **THEN** 先在下方偏移位置畫一塊半透明深色同形，再畫本體與外框

### Requirement: 色票與用途
UI 配色 SHALL 取自下列色票，並遵守用途限制：

| 名稱 | 色碼 | 用途 |
|---|---|---|
| 墨紫黑 `INK` | `#17142b` | 外框、黑字 |
| 霧白 `CREAM`／`C_WHITE` | `#f6f4fb` | 面板、卡片底 |
| 桃紅 `RED`／`C_CAB` | `#d81b70` | 機台框、強調字、警示 |
| 冷光青 `SKY`／`C_NEON` | `#5fe3e8` | **只用於可互動元素**（主按鈕、目前分頁、訊息膠囊、可按提示） |
| 金幣黃 `YEL` | `#ffd23f` | 金幣、價格、達標 |
| 丹寧藍 `BLUE`／`C_SLATE` | `#3f5a7d` | 次要說明字、稀有色條 |
| 背景 `C_BG`／`C_CAVE` | `#1d1834`／`#241d44` | 深紫洞穴背景 |
| 魔王紅 `C_BOSS_RED` | `#e8273a` | 魔王關專用 |

#### Scenario: 不可按的元素
- **WHEN** 某按鈕目前不能按（例如非 `build` 時的主按鈕）
- **THEN** 改用灰紫 `#8f86ad`，不使用冷光青

### Requirement: 文字外框規則
黑色（墨紫黑）文字 MUST NOT 加外框；白字、亮色字或紅字放在複雜背景上時才加墨紫黑外框（`COMIC.text` 的最後一個參數）。

#### Scenario: 分數牌文字
- **WHEN** 飛行分數牌用墨紫黑字
- **THEN** 外框寬為 0；改為紅字時才加 2.4/zoom 的黑外框

### Requirement: 繁體中文介面與字型子集
所有玩家可見文字 SHALL 為繁體中文（英文只用於「ROGUELIKE」「BOSS STAGE」與漫畫音效字）。
`assets/ui_font.otf` 是子集字型：任何 `.gd` 新增 CJK 字元後 MUST 執行 `python tests/make_font.py` 重新產生，
並可用 `tests/font_check.tscn` 檢查是否有字落回系統字型。

#### Scenario: 新增 UI 文字
- **WHEN** 在 `game.gd` 加入含新漢字的字串
- **THEN** 同一個變更必須重新產生字型，否則該字顯示為缺字

### Requirement: 字型載入
系統 SHALL 在第一次繪製時從 `UI_FONT_PATH` 載入字型並快取在 `ui_font`；檔案不存在時退回預設字型，不得當機。

#### Scenario: 字型檔遺失
- **WHEN** `assets/ui_font.otf` 不存在
- **THEN** UI 仍可繪製（使用 Godot 預設字型）

### Requirement: 文字自動縮放與換行
放在固定寬度容器的名稱 SHALL 以「從預設字級逐級縮小直到放得下（有下限）」處理；
多行說明使用 `_wrap_ci` 逐字換行並裁在框內。

#### Scenario: 名稱太長
- **WHEN** 手牌卡片寬度放不下 11 號字的零件名
- **THEN** 字級逐級降到最小 7 號

### Requirement: 截圖驗證
影響畫面的變更 SHALL 更新或新增 `tests/` 下的截圖場景（`shots5`、`tray_test`、`zoom_test`、`boss_test`、
`shop_shot` 等），並把截圖存進 `shots/`（檔名 `v4_NN_描述.png`）。

#### Scenario: 調整 HUD
- **WHEN** 修改 `_draw_hud`
- **THEN** 執行 `godot --path . "res://tests/shots5.tscn"` 並提交新截圖

### Requirement: 按鈕 hover 回饋
可以點擊、且目前可用的按鈕與卡片，在游標停留時 SHALL 呈現 hover 樣式：本體往上浮 3 px（硬陰影位置不變，所以陰影露出更多）、
外框加粗 1.5 px。停用中的按鈕 MUST NOT 有 hover 樣式。hover 樣式只用位移與外框，MUST NOT 使用漸層或柔光暈。
本規則適用於發射主按鈕、商店貨架卡（未售出）、刷新與離開按鈕、結算畫面按鈕。

#### Scenario: 懸停離開按鈕
- **WHEN** 商店中游標停在「前往第 N 關」按鈕上
- **THEN** 按鈕上浮 3 px、外框變粗，底下的硬陰影露出 3 px

#### Scenario: 停用按鈕
- **WHEN** 金幣不足時游標停在刷新鈕上
- **THEN** 刷新鈕維持停用樣式，不浮起

#### Scenario: 已售出的卡
- **WHEN** 游標停在已售出的貨架卡上
- **THEN** 卡片不浮起

### Requirement: 游標形狀
系統 SHALL 依游標下的目標切換滑鼠游標：可點擊目標（按鈕、可用的貨架卡、流派卡、圖鑑按鈕與分頁、結算按鈕）用手指游標；
可拖曳目標（`build` 狀態下的未放置手牌、盤面零件、拉把）用抓取游標；其他地方恢復箭頭。

#### Scenario: 移到流派卡
- **WHEN** 封面上游標移到流派卡
- **THEN** 游標變成手指

#### Scenario: 移到拉把
- **WHEN** `build` 狀態游標移到拉把抓取範圍
- **THEN** 游標變成抓取形狀

#### Scenario: 移開
- **WHEN** 游標離開所有可互動目標
- **THEN** 游標恢復箭頭
