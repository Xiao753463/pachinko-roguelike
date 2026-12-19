# Spec Delta

## MODIFIED Requirements

### Requirement: 滑鼠點擊依狀態路由
左鍵按下時系統 SHALL 先以按下的位置更新 hover 狀態（讓沒有游標移動事件的觸控點擊也有正確的 hover 目標），再依 `state` 依序判定：
`codex`（分頁／返回）→ `select`（圖鑑按鈕／流派卡）→ `levelclear`（任意位置進商店）→ `over`／`clear`（重新開始／換流派按鈕）→
`shop`（刷新／離開／貨架）→ `flying`（蜘蛛絲）→ `build`（球種托盤 → 發射鈕 → 拉把 → 手牌 → 盤面零件）。其他狀態不處理點擊。
右鍵在任何狀態都 MUST NOT 有作用。

#### Scenario: 飛行中點盤面
- **WHEN** `flying` 狀態點擊盤面範圍 `[FX0-12, FX1+12] × [FY0-12, LAND_Y]`
- **THEN** 呼叫 `balls.web_pull(pos)`；成功時在點擊處放一圈紫色環形特效

#### Scenario: 達標畫面點擊
- **WHEN** `levelclear` 狀態在畫面任意位置按下左鍵
- **THEN** 立刻進入 `shop`，不必等 2.2 秒

#### Scenario: 結算按鈕
- **WHEN** `over` 或 `clear` 狀態點「重新開始／再開一台」
- **THEN** 以目前流派呼叫 `start_run`
- **AND** 點「換流派」時 `state = "select"`；點彈窗以外的地方沒有反應

#### Scenario: 擺盤時點球種托盤
- **WHEN** `build` 狀態點在某顆球種圖示 24 px 內
- **THEN** 顯示該球說明並結束這次點擊判定，不檢查發射鈕、拉把、手牌與盤面零件

#### Scenario: 右鍵
- **WHEN** 任何狀態按下右鍵
- **THEN** 沒有任何反應，手牌、盤面與牌庫都不變
