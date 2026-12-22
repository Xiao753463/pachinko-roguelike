# Spec Delta

## MODIFIED Requirements

### Requirement: 手牌列
擺盤可見時系統 SHALL 在 `HAND_Y = 1000` 畫奶油底面板，標題列「手牌 N　本球可擺 a/b　（放 b 張上機台・其餘發射時進棄牌區）」，
其中 `b` 為本球擺放上限 `place_cap()`，MUST NOT 寫死數字。
每張卡寬 `clamp((640 - (n-1)×4) / n, 40, 112)`、高 `TILE_H = 74`，間距 4，水平置中於 `x = 40..680`。

#### Scenario: 卡片內容
- **WHEN** 手牌未放上機台
- **THEN** 卡片為霧白底、頂部 6 px 色條為所屬層的 `LAYER_COLOR`，中央畫零件圖示
- **AND** 下方一行零件名（字級從 11 逐級縮到 7 以塞進卡寬）、再下一行桃紅效果字：
  一般零件「+pts」、倍率「×mult_step」、聚光「過×mult_step」、場「tag」、彈射「彈＋tag」

#### Scenario: 已放上機台的卡
- **WHEN** `hand[i].placed == true`
- **THEN** 卡片底色轉灰 `#d9d4e8`，中央蓋一個斜 -0.18 rad 的桃紅「已放」章，不畫圖示與文字

#### Scenario: 標題列反映擺放上限
- **WHEN** `place_cap()` 為 1
- **THEN** 標題列寫「放 1 張上機台」；若上限變成 2，同一處寫「放 2 張上機台」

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
- **THEN** 訊息列提示「本球 N 個零件已擺滿——直接發射吧」，其中 N 為 `place_cap()`

## REMOVED Requirements

### Requirement: 右鍵丟棄／拆除
**Reason**: 這段程式因縮排錯誤從未生效。若恢復，會讓拆掉的零件不還擺放額度、前幾球零件的圖紙從循環中消失，
並讓「丟光手牌 → 空手自動補牌」變成免費重抽，破壞抽 4 放 1 的牌庫循環。
**Migration**: 無需遷移，玩家原本就無法使用右鍵。要調整已放零件的位置，繼續用左鍵拖曳移動；
擺錯的卡會隨下一關開始回到牌庫。封面操作說明移除「右鍵丟棄」。
