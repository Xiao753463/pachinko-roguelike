# Spec Delta

## MODIFIED Requirements

### Requirement: 佔格框（footprint）
零件佔用的格數 SHALL 由 `PG.foot(d, rot)` 計算。`circle`／`badge` 旋轉後形狀不變，佔格 MUST 固定為資料尺寸 `(w, h)`，不受 `rot` 影響。
其他形狀取零件半寬高 `(hx, hy)`，求旋轉後的外接框，`fw = ceil(2·ax / CELL − 0.02)`、`fh = ceil(2·ay / CELL − 0.02)`，至少 1 格。
一般形狀 `hx = w·CELL/2`、`hy = h·CELL/2`；`rect` 改用桿子的實際長度與厚度：
`b = clamp(bar_r, 4, 19.5)`、`hx = max(w,h)·CELL/2 − b`、`hy = b + 5`，所以長條零件的佔格是貼著桿子的緊湊框，0° 時可能比資料尺寸小。

#### Scenario: 各角度的佔格（GS = 2）
- **WHEN** 計算以下零件在 0°／45°／90° 的佔格
- **THEN** 結果如下

| 零件 | 資料 w×h（實際格） | 0° | 45° | 90° |
|---|---|---|---|---|
| peg（circle） | 2×2 | 2×2 | 2×2 | 2×2 |
| score_target（badge） | 4×4 | 4×4 | 4×4 | 4×4 |
| wedge（poly） | 4×4 | 4×4 | 6×6 | 4×4 |
| rotor | 6×2 | 6×2 | 6×6 | 2×6 |
| magnet（field） | 6×6 | 6×6 | 9×9 | 6×6 |
| hole_gold（zone） | 6×2 | 6×2 | 6×6 | 2×6 |
| plate（rect） | 6×2 | 5×2 | 5×5 | 2×5 |
| spring_kick（rect） | 4×2 | 3×2 | 4×4 | 2×3 |
| gold_peg（rect） | 4×2 | 3×3 | 4×4 | 3×3 |

#### Scenario: 斜擺圓釘
- **WHEN** 圓釘以 45° 拖曳到盤面
- **THEN** 佔格仍是 2×2，可以放進 2×2 的空隙

### Requirement: 弧形導板
`arc` 以 `{r0, r1, deg}` 描述一條圓弧帶：開口中心朝 `rot − 90°`，張角 `deg`，內外緣半徑為 `half × r0`、`half × r1`，
`half = min(w, h)·CELL/2 − 2`（**資料尺寸**）。繪製（`arc_points`）與碰撞（`arc_slices`）MUST 使用同一個 `half`，
所以任何角度下碰撞弧帶都和畫面相同。因為整條弧帶是凹形，碰撞體 SHALL 切成 4 段、每段 4+4 個點的近似凸四邊形分別掛上（退化切片略過）。

#### Scenario: 弧形板碰撞
- **WHEN** 弧形板以 0° 放置
- **THEN** StaticBody2D 底下有 4 個 `ConvexPolygonShape2D`，球可以沿凹面滑過

#### Scenario: 弧形板斜擺
- **WHEN** 弧形板以 45° 放置（佔格 6×6）
- **THEN** 碰撞切片外緣半徑約 38.7 px，與畫出來的外緣相同

### Requirement: 機械零件（rotor）
`rotor` 形狀 SHALL 生成 `AnimatableBody2D`（`sync_to_physics = true`），掛 `blades` 根（預設 1）膠囊：
半徑 `min(bar_r, 19.5)`，長度 `max(2·半徑 + 4, (L − 1)·CELL + 0.72·CELL)`，`L = max(w, h)`（**資料尺寸**，不隨旋轉變化）。
每根膠囊 MUST 沿本體的 X 軸擺放（`CollisionShape2D.rotation = π/2 + π·k / blades`），和繪製的葉片方向一致。
本體初始角度為 `rot`，每物理幀：

- 有 `swing_amp`（擺動槓桿）：`rotation = rot + swing_amp · sin(t · swing_speed)`，`t` 為牆鐘秒數。
- 否則：`rotation += ROTOR_OMEGA (2.0 rad/s) × spin × delta`。

`spin` 取自盤面零件的 `p.spin = 資料 spin（預設 1）×（(cx + cy) 為偶數 ? +1 : −1）`。

#### Scenario: 旋轉靶 0°
- **WHEN** 旋轉靶以 `rot = 0` 放置
- **THEN** 碰撞膠囊是橫的，和畫出來的橫桿重疊

#### Scenario: 轉盤
- **WHEN** 轉盤（`blades = 2`、`spin = 1`）放在 `(cx + cy)` 為奇數的位置
- **THEN** 兩根交叉的膠囊（四支葉片）以每秒 2 rad 逆向旋轉

#### Scenario: 轉盤斜擺
- **WHEN** 轉盤以 45° 放置（佔格 6×6）
- **THEN** 膠囊長度與 0° 時相同（約 75.6 px），畫出來的葉片也一樣長

#### Scenario: 擺動槓桿
- **WHEN** 擺動槓桿以 `rot = 0` 放置
- **THEN** 本體在 ±42° 之間以 2.4 rad/s 的正弦來回擺動，碰撞桿與畫面一起擺動

### Requirement: 繪製順序與對應
`_draw_parts` SHALL 依「下層 → 上層 → 中層」繪製，讓碰撞件永遠疊在效果帶上。
`field` 畫成場、`rotor` 依本體目前角度、以與碰撞體相同的資料尺寸畫葉片、`poly`／`arc` 畫輪廓、`zone` 不在這裡畫（畫在結算帶）、
其餘畫成圓釘或徽章；非 field／zone 的零件被撞後 0.17 秒內疊一層白色閃光。
繪製位置使用含擊退偏移的 `center_of`／`rect_of`（見 `part-board`「擊退偏移」）。

#### Scenario: 聚光燈蓋在旋轉靶上
- **WHEN** 旋轉靶被聚光燈強化（`boost > 1`）
- **THEN** 旋轉靶外圍畫一圈暖色圓弧
