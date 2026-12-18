# ui-build-controls Specification

## Purpose
描述擺盤階段的操作介面：手牌列、拖曳放置、移動已放零件、旋轉、放置預覽（ghost）、懸浮說明視窗與右鍵。
實作位置：`scripts/v4/game.gd`（`_draw_hand`、`_hand_rect`、`_on_press`、`_on_release`、`_drag_update`、
`_rotate`、`_rotate_step`、`_draw_ghost`、`_update_hover`、`_draw_tooltip`、`_effect_summary`、`_on_right_click`）。
牌庫循環規則（抽 4 放 1）見 CLAUDE.md「Deck loop」。

## Requirements

### Requirement: 手牌列
擺盤可見時系統 SHALL 在 `HAND_Y = 1000` 畫奶油底面板，標題列「手牌 N　本球可擺 a/b　（放 1 張上機台・其餘發射時進棄牌區）」。
每張卡寬 `clamp((640 - (n-1)×4) / n, 40, 112)`、高 `TILE_H = 74`，間距 4，水平置中於 `x = 40..680`。

#### Scenario: 卡片內容
- **WHEN** 手牌未放上機台
- **THEN** 卡片為霧白底、頂部 6 px 色條為所屬層的 `LAYER_COLOR`，中央畫零件圖示
- **AND** 下方一行零件名（字級從 11 逐級縮到 7 以塞進卡寬）、再下一行桃紅效果字：
  一般零件「+pts」、倍率「×mult_step」、聚光「過×mult_step」、場「tag」、彈射「彈＋tag」

#### Scenario: 已放上機台的卡
- **WHEN** `hand[i].placed == true`
- **THEN** 卡片底色轉灰 `#d9d4e8`，中央蓋一個斜 -0.18 rad 的桃紅「已放」章，不畫圖示與文字

### Requirement: 拖曳放置零件
`build` 狀態按住未放置的手牌 SHALL 進入拖曳；放開時若位置合法就放上機台並扣 `place_left`。

#### Scenario: 合法放置
- **WHEN** 拖曳到 `drag_valid == true` 的格子並放開
- **THEN** 呼叫 `board.place(id, cx, cy, rot)`，把被蓋住的金幣挪到空位
- **AND** 該卡標記 `placed`，`place_left -= 1`，零件中心放一圈層色環形特效並輕微震動畫面（1.0）
- **AND** 訊息列顯示「本球可放 a/b 個零件」

#### Scenario: 不合法位置放開
- **WHEN** `drag_valid == false` 時放開
- **THEN** 不放置，手牌保持原狀

#### Scenario: 合法性判定
- **WHEN** 拖曳中游標移動
- **THEN** 以游標為中心換算佔格左上角 `(cx, cy)`；`zone` 形狀的 `cy` 一律貼在最底列 `ROWS - h`
- **AND** `drag_valid` 為「該層格子全空」且「`place_left > 0`」且「不碰禁放區」

#### Scenario: 本球額度用完
- **WHEN** `place_left <= 0` 時拖曳手牌且沒有其他訊息顯示中
- **THEN** 訊息列提示已擺滿、請直接發射

註：額度用完的訊息文字寫「本球 3 個零件已擺滿」，但目前 `place_cap() = PLACE_PER_BALL + place_extra = 1`
（`place_extra` 沒有任何地方會加），文字與實際上限不一致。

### Requirement: 移動已放置的零件
`build` 狀態按住盤面上的零件 SHALL 把它從佔格中拿起來拖曳；合法位置放開就移過去，否則彈回原位。
移動不消耗 `place_left`。挑選順序為上層 → 中層 → 下層，同層取最後放的。

#### Scenario: 移到新位置
- **WHEN** 拖曳既有零件到合法格子後放開
- **THEN** `board.move_to(idx, cx, cy, move_rot)`，並挪開被蓋住的金幣

#### Scenario: 移到不合法位置
- **WHEN** 拖曳既有零件到不合法格子後放開
- **THEN** 零件回到 `move_origin`，保留拖曳期間調整過的旋轉角度

### Requirement: 旋轉
拖曳或移動零件時系統 SHALL 支援自由旋轉，角度以 15° 為一格、範圍 0..359。
`Q`／滾輪上 = 逆時針 15°，`E`／滾輪下 = 順時針 15°，`R` = +90°。
拖曳手牌時旋轉角度記在 `hand[i].rot`，下次再拖曳同一張會沿用。

#### Scenario: 長按 E
- **WHEN** 拖曳中按住 `E`
- **THEN** 首次 +15°，0.26 秒後開始每 0.045 秒 +15°

#### Scenario: 手牌卡片顯示角度
- **WHEN** 正在拖曳的卡片 `rot != 0`
- **THEN** 卡片圖示跟著旋轉，右上角顯示「N°」，卡片外圍畫黃色 3.5 px 外框

### Requirement: 放置預覽（ghost）
拖曳或移動中，系統 SHALL 在 Overlay 層畫出零件的旋轉後佔格框與形狀預覽：
合法時半透明綠 `(0.20, 0.85, 0.62, 0.26)`、不合法時半透明紅 `(1.0, 0.32, 0.30, 0.26)`，
外框墨紫黑 4 px。另外畫一個桃紅方向箭頭（指向旋轉後的「上」）與奶油底名稱小標「名稱 N°」。

#### Scenario: 下層零件
- **WHEN** 預覽的零件屬於 `L_BOTTOM`
- **THEN** 額外在結算列 `LAND_Y` 畫同寬的提示帶，顏色同合法／不合法

### Requirement: 懸浮說明視窗
`build` 狀態、沒有在拖曳時，游標停在盤面零件或手牌上 SHALL 顯示 372 px 寬的漫畫對話框，內容依序為：
零件色標題條＋名稱（亮色底用墨字、暗色底用白字＋描邊）、右上分類小標（`cat`）、
「層名・形狀名・W×H格」（**設計格**尺寸，即 `w/h ÷ GS`）、桃紅效果摘要、零件描述。
框體在游標右上方，夾在畫面內 8 px，並畫指向游標的小尾巴。

#### Scenario: 懸停盤面零件
- **WHEN** 游標在某存活零件的 `rect_of` 內
- **THEN** `hover_idx` 設為該零件，顯示其說明；盤面零件優先於手牌

#### Scenario: 效果摘要資料驅動
- **WHEN** 顯示任一零件說明
- **THEN** 效果摘要由 `_effect_summary(d)` 從 `pts`、`combo`、`eff`、`mult_step`、`p`、`kick`、`bounce`、
  `pocket_mult` 等欄位組成，以「・」串接；全部沒有時顯示「無效果」
- **AND** 新增零件 MUST NOT 需要修改說明視窗的程式碼

#### Scenario: 截圖測試指定游標
- **WHEN** `tip_pos.x >= 0`
- **THEN** 說明視窗改以 `tip_pos` 為游標位置定位

### Requirement: 右鍵丟棄／拆除
`build` 狀態右鍵 SHALL 依設計：點未放置手牌 → 丟進棄牌區並浮字「進棄牌區」；
點盤面零件 → 拆除，若來自本回合手牌則把圖紙還回牌庫並浮字「拆除・回牌庫」。

#### Scenario: 右鍵點手牌
- **WHEN** `build` 狀態右鍵點未放置的手牌
- **THEN** 設計上應丟入棄牌區

註：**目前未生效。** `_on_right_click` 在 `if state != "build": return` 之後的程式碼縮排多了一層，
全部落在 `return` 底下成為死碼，所以任何狀態右鍵都沒有反應。封面操作說明仍寫「右鍵丟棄」。
