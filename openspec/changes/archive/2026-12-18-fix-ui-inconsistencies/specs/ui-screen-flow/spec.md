# Spec Delta

## MODIFIED Requirements

### Requirement: 鍵盤綁定依狀態路由
系統 SHALL 只在對應狀態處理按鍵，其餘狀態忽略：

| 按鍵 | 狀態 | 行為 |
|---|---|---|
| `F1` | 任何 | 切換 debug 面板 |
| `P` | 任何 | 切換球路預覽 `show_path`，訊息列提示開／關 |
| `Q`／`E` | 拖曳或移動零件中 | 逆／順時針旋轉 15°，長按每 0.045 秒連發（首次延遲 0.26 秒） |
| `R` | 拖曳或移動零件中 | 旋轉 90° |
| `R` | `select`／`over`／`clear` | 以目前 `school` 重新開局 |
| `1`／`2`／`3` | `select` | 選對應流派開局 |
| Enter／Space | `build` | 呼叫 `fire()`（自動拉滿發射） |
| Enter／Space／Esc | `shop` | 離開商店 |
| Esc | `codex` | 回到 `codex_back` |
| `C` | `select`／`shop`／`codex` | 開關圖鑑 |
| 滾輪 | 拖曳或移動零件中 | 旋轉 ±15° |

#### Scenario: 非擺盤狀態按 Enter
- **WHEN** 在 `flying` 按 Enter
- **THEN** 沒有任何反應

#### Scenario: 圖鑑頁按 Esc
- **WHEN** 從商店開啟圖鑑後按 Esc
- **THEN** 回到 `shop`，不會連帶離開商店

#### Scenario: 從封面開圖鑑後按 Esc
- **WHEN** 從 `select` 開啟圖鑑後按 Esc
- **THEN** 回到 `select`

### Requirement: 滑鼠點擊依狀態路由
左鍵按下時系統 SHALL 依 `state` 依序判定：
`codex`（分頁／返回）→ `select`（圖鑑按鈕／流派卡）→ `levelclear`（任意位置進商店）→ `shop`（刷新／離開／貨架）→
`flying`（蜘蛛絲）→ `build`（發射鈕 → 拉把 → 手牌 → 盤面零件）。其他狀態不處理點擊。
右鍵在任何狀態都 MUST NOT 有作用。

#### Scenario: 飛行中點盤面
- **WHEN** `flying` 狀態點擊盤面範圍 `[FX0-12, FX1+12] × [FY0-12, LAND_Y]`
- **THEN** 呼叫 `balls.web_pull(pos)`；成功時在點擊處放一圈紫色環形特效

#### Scenario: 達標畫面點擊
- **WHEN** `levelclear` 狀態在畫面任意位置按下左鍵
- **THEN** 立刻進入 `shop`，不必等 2.2 秒

#### Scenario: 右鍵
- **WHEN** 任何狀態按下右鍵
- **THEN** 沒有任何反應，手牌、盤面與牌庫都不變
