# Spec Delta

## MODIFIED Requirements

### Requirement: 分頁與返回按鈕
圖鑑底部 SHALL 有三顆按鈕：`CDX_TAB_PARTS`「零件 N」、`CDX_TAB_BALLS`「球種 M」、`CDX_BACK`「返回」（桃紅）。
目前分頁的按鈕為冷光青，另一顆為奶油色。點返回、按 `C` 或按 Esc 都 MUST 回到開啟圖鑑前的畫面。

#### Scenario: 切換分頁
- **WHEN** 點 `CDX_TAB_BALLS`
- **THEN** `codex_tab = 1`，畫面換成球種頁

#### Scenario: 返回
- **WHEN** 點 `CDX_BACK`、按 `C` 或按 Esc
- **THEN** 回到 `codex_back`（`select` 或 `shop`）

#### Scenario: 底部提示
- **WHEN** 顯示圖鑑頁
- **THEN** 底部提示「ESC／C 返回」與實際行為一致

## ADDED Requirements

### Requirement: 尚未開局也能開圖鑑
從封面開啟圖鑑時，玩家還沒有開局（沒有牌庫、盤面與球組），系統 SHALL 正常顯示圖鑑，
MUST NOT 讀取不存在的對局資料而出錯。圖鑑底下的盤面與對局 UI 只在已經開局時才畫。
同理，封面按 `F1` 開 debug 面板時，牌庫欄位 MUST 在沒有牌庫時略過，不得出錯。

#### Scenario: 啟動後直接開圖鑑
- **WHEN** 遊戲剛啟動、還沒選流派，在封面按 `C` 或點圖鑑按鈕
- **THEN** 圖鑑正常顯示，沒有腳本錯誤；按 Esc 或 `C` 回到封面

#### Scenario: 封面開 debug 面板
- **WHEN** 遊戲剛啟動，在封面按 `F1`
- **THEN** debug 面板顯示，牌庫欄位顯示為空，沒有腳本錯誤
