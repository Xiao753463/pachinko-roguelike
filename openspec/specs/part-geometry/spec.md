# part-geometry Specification

## Purpose
描述零件的形狀系統：形狀種類、旋轉、佔格框（footprint）、碰撞體、機械零件的運動，以及繪製輪廓與碰撞體的一致性。
實作位置：`scripts/v4/part_geom.gd`（`foot`、`radius_of`、`poly_points`、`arc_points`、`arc_slices`、`collider`、`has_collider`）、
`scripts/v4/board.gd`（`_spawn_body`、`_physics_process`）、`scripts/v4/game.gd`（`_draw_parts` 與各 `_draw_*_part`）。
格線常數在 `scripts/v4/geom.gd`：`CELL = 610 / 30 ≈ 20.33 px`、盤面 `COLS × ROWS = 28 × 38`。

## Requirements

### Requirement: 形狀種類
每個零件的 `shape` SHALL 是下列之一，形狀決定碰撞體與繪製方式；同一份形狀函式 MUST 同時供物理與繪圖使用，
新增零件不需要改 `board` 或繪圖程式。

| shape | 用途 | 碰撞體 | 物理本體 |
|---|---|---|---|
| circle | 圓釘 | `CircleShape2D`，半徑 `radius_of` | StaticBody2D |
| badge | 大靶（得分／倍率／分裂／傳送／蘑菇） | 同 circle | StaticBody2D |
| rect | 長條桿 | 已旋轉的矩形 `ConvexPolygonShape2D` | StaticBody2D |
| poly | 多邊形板（三角板、三角尖） | `poly` 輪廓的 `ConvexPolygonShape2D` | StaticBody2D |
| arc | 弧形導板 | 切成 4 段凸四邊形 | StaticBody2D |
| rotor | 旋轉／擺動機械 | `blades` 根膠囊 | AnimatableBody2D |
| field | 上下層效果場 | 無 | 無 |
| zone | 下層洞口 | 無 | 無 |

只有中層零件會生成物理本體（`has_collider` 為 circle／badge／rect／poly／arc／rotor）。
所有零件本體 `collision_layer = 2`、`collision_mask = 0`，`physics_material` 的 `bounce` 取零件資料、
摩擦力固定（靜態 0.04、rotor 0.06），並以 meta `pi` 記錄零件 idx。

#### Scenario: 中層零件生成碰撞體
- **WHEN** 在盤面放下一個三角板
- **THEN** 生成一個 StaticBody2D，掛一個由 `poly_points` 產生的凸多邊形，彈性 0.92

註：`CLAUDE.md` 的形狀清單列了 `tri`，但沒有這種 shape；`poly_points` 只在沒填 `poly` 時以 `tri == "iso"` 選預設輪廓。

### Requirement: 自由旋轉
零件 SHALL 以整數角度 `rot ∈ [0, 360)` 存放，操作以 15° 為一格（UI 見 `ui-build-controls`「旋轉」）。
碰撞體與輪廓都依 `rot` 旋轉；`rotor` 則把 `rot` 當作本體的初始角度（擺動槓桿當作擺動中心）。

#### Scenario: 三角板轉 90°
- **WHEN** 三角板以 `rot = 90` 放置
- **THEN** 碰撞多邊形與繪製輪廓都是原始直角三角形繞中心轉 90°，斜邊方向改變

### Requirement: 佔格框（footprint）
零件佔用的格數 SHALL 由 `PG.foot(d, rot)` 計算：取零件半寬高 `(hx, hy)`，求旋轉後的外接框，
`fw = ceil(2·ax / CELL − 0.02)`、`fh = ceil(2·ay / CELL − 0.02)`，至少 1 格。
一般形狀 `hx = w·CELL/2`、`hy = h·CELL/2`；`rect` 改用桿子的實際長度與厚度：
`b = clamp(bar_r, 4, 19.5)`、`hx = max(w,h)·CELL/2 − b`、`hy = b + 5`。

#### Scenario: 各角度的佔格（GS = 2）
- **WHEN** 計算以下零件在 0°／45°／90° 的佔格
- **THEN** 結果如下

| 零件 | 資料 w×h（實際格） | 0° | 45° | 90° |
|---|---|---|---|---|
| peg（circle） | 2×2 | 2×2 | 3×3 | 2×2 |
| wedge（poly） | 4×4 | 4×4 | 6×6 | 4×4 |
| rotor | 6×2 | 6×2 | 6×6 | 2×6 |
| magnet（field） | 6×6 | 6×6 | 9×9 | 6×6 |
| hole_gold（zone） | 6×2 | 6×2 | 6×6 | 2×6 |
| plate（rect） | 6×2 | **5×2** | 5×5 | 2×5 |
| spring_kick（rect） | 4×2 | **3×2** | 4×4 | 2×3 |
| gold_peg（rect） | 4×2 | **3×3** | 4×4 | 3×3 |

註：`foot()` 的註解說「0／90／180／270 度會剛好回到原始 w×h」，但 `rect` 零件因為改用桿長計算，
0° 時就比資料尺寸小（長條板 5×2 而非 6×2、金幣靶 3×3 而非 4×2）。
圓形零件轉斜角時佔格會變大（圓釘 45° 佔 3×3），但形狀完全沒變。

### Requirement: 圓形半徑
`circle`／`badge` 的半徑 SHALL 為 `min(r, min(fw, fh)·CELL/2 + 4)`；`r ≤ 0` 時用 `min(fw, fh)·CELL/2`。

#### Scenario: 倍率靶
- **WHEN** 倍率靶（`r = 40`、佔格 4×4）以 0° 放置
- **THEN** 半徑 `min(40, 40.67 + 4) = 40`

### Requirement: 長條桿碰撞體
`rect` 的碰撞體 SHALL 是以 `half = max(fw, fh)·CELL/2 − 2`、厚度 `rad = min(bar_r, 19.5)` 組成的矩形，
再旋轉 `rot`。長度由**佔格框**決定，不是資料尺寸。

#### Scenario: 長條板 0°
- **WHEN** 長條板以 0° 放置（佔格 5×2）
- **THEN** 碰撞矩形半長 `5 × 20.33 / 2 − 2 ≈ 48.8`、半厚 13

### Requirement: 多邊形板
`poly` 的輪廓 SHALL 由資料的單位座標（−1..1）乘上 `(w·CELL/2 − 2, h·CELL/2 − 2)`（**資料尺寸**，未旋轉），再旋轉 `rot`。
沒填 `poly` 時預設直角三角 `POLY_TRI`；`tri == "iso"` 時用等腰三角 `POLY_ISO`。輪廓 MUST 是凸多邊形。

#### Scenario: 三角尖 45°
- **WHEN** 三角尖以 45° 放置
- **THEN** 輪廓大小不變、只是轉 45°，完整落在 6×6 的佔格框內

### Requirement: 弧形導板
`arc` 以 `{r0, r1, deg}` 描述一條圓弧帶：開口中心朝 `rot − 90°`，張角 `deg`，內外緣半徑為 `half × r0`、`half × r1`。
因為整條弧帶是凹形，碰撞體 SHALL 切成 4 段、每段 4+4 個點的近似凸四邊形分別掛上（退化切片略過）。

#### Scenario: 弧形板碰撞
- **WHEN** 弧形板以 0° 放置
- **THEN** StaticBody2D 底下有 4 個 `ConvexPolygonShape2D`，球可以沿凹面滑過

註：繪製用 `arc_points` 以**資料尺寸** `min(w,h)·CELL/2 − 2` 當 `half`，碰撞用 `arc_slices` 以**佔格框** `min(fw,fh)` 計算。
0°／90° 兩者相同；斜角時佔格框變大（45° 為 6×6），碰撞弧帶會比畫出來的大約 1.5 倍。
另外 `collider()` 對 `arc` 只回傳第一段切片，`_spawn_body` 沒有用到這個分支。

### Requirement: 機械零件（rotor）
`rotor` 形狀 SHALL 生成 `AnimatableBody2D`（`sync_to_physics = true`），掛 `blades` 根（預設 1）膠囊：
半徑 `min(bar_r, 19.5)`，長度 `max(2·半徑 + 4, (長邊格數 − 1)·CELL + 0.72·CELL)`，
多葉時第 k 根再轉 `π·k / blades`。本體初始角度為 `rot`，每物理幀：

- 有 `swing_amp`（擺動槓桿）：`rotation = rot + swing_amp · sin(t · swing_speed)`，`t` 為牆鐘秒數。
- 否則：`rotation += ROTOR_OMEGA (2.0 rad/s) × spin × delta`。

`spin` 取自盤面零件的 `p.spin`：放置時 `(cx + cy)` 為偶數則 +1、奇數則 −1（資料的 `spin` 欄位不被讀取）。

#### Scenario: 轉盤
- **WHEN** 轉盤（`blades = 2`）放在 `(cx + cy)` 為奇數的位置
- **THEN** 兩根交叉的膠囊（四支葉片）以每秒 2 rad 逆向旋轉

#### Scenario: 擺動槓桿
- **WHEN** 擺動槓桿以 `rot = 0` 放置
- **THEN** 本體在 ±42° 之間以 2.4 rad/s 的正弦來回擺動

註：膠囊長度依佔格框的長邊計算，轉盤斜擺時佔格框變大，葉片也會跟著變長。
擺動使用 `Time.get_ticks_msec()`，不受關卡種子控制。

### Requirement: 繪製順序與對應
`_draw_parts` SHALL 依「下層 → 上層 → 中層」繪製，讓碰撞件永遠疊在效果帶上。
`field` 畫成場、`rotor` 依本體目前角度畫葉片、`poly`／`arc` 畫輪廓、`zone` 不在這裡畫（畫在結算帶）、
其餘畫成圓釘或徽章；非 field／zone 的零件被撞後 0.17 秒內疊一層白色閃光。
繪製位置使用含擊退偏移的 `center_of`／`rect_of`（見 `part-board`「擊退偏移」）。

#### Scenario: 聚光燈蓋在旋轉靶上
- **WHEN** 旋轉靶被聚光燈強化（`boost > 1`）
- **THEN** 旋轉靶外圍畫一圈暖色圓弧
