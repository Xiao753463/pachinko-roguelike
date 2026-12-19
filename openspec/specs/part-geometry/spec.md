# part-geometry Specification

## Purpose
描述零件的形狀系統：形狀種類、旋轉、佔格框（footprint）、碰撞體、機械零件的運動，以及繪製輪廓與碰撞體的一致性。
實作位置：`scripts/v4/part_geom.gd`（`foot`、`radius_of`、`poly_points`、`arc_points`、`arc_slices`、`collider`、`has_collider`）、
`scripts/v4/board.gd`（`_spawn_body`、`_physics_process`）、`scripts/v4/game.gd`（`_draw_parts` 與各 `_draw_*_part`）。
格線常數在 `scripts/v4/geom.gd`：`CELL = 610 / 30 ≈ 20.33 px`、盤面 `COLS × ROWS = 28 × 38`。

## Requirements

### Requirement: 形狀種類
每個零件的 `shape` SHALL 是下列之一，形狀決定碰撞體與繪製方式；同一份形狀函式 MUST 同時供物理與繪圖使用，
新增零件不需要改 `board` 或繪圖程式。形狀與碰撞體的對應見下方情境。

#### Scenario: 形狀對照
- **WHEN** 依 `shape` 建立零件
- **THEN** 用途、碰撞體與物理本體如下

| shape | 用途（動物例） | 碰撞體 | 物理本體 |
|---|---|---|---|
| circle | 圓形小動物（麻雀、刺蝟、犰狳、石頭） | `CircleShape2D`，半徑 `radius_of` | StaticBody2D |
| badge | 大徽章動物（獅子、孔雀、兔子、鼴鼠、海豚…） | 同 circle | StaticBody2D |
| rect | 長條動物（烏龜、袋鼠、螃蟹） | 已旋轉的矩形 `ConvexPolygonShape2D` | StaticBody2D |
| poly | 多邊形動物（犀牛、蝙蝠） | `poly` 輪廓的 `ConvexPolygonShape2D` | StaticBody2D |
| arc | 弧形導板（蛇） | 切成 4 段凸四邊形 | StaticBody2D |
| rotor | 旋轉／擺動機械（蜂鳥、猴子、倉鼠） | `blades` 根膠囊 | AnimatableBody2D |
| field | 光環與穿過效果場（老鷹、貓頭鷹、雁群、蝸牛、沙丁魚群） | 無 | 無 |
| zone | 洞口（蛤蜊、海星、電鰻、鯨魚） | 無 | 無 |

### Requirement: 零件物理本體
只有中層零件 SHALL 生成物理本體（`has_collider` 為 circle／badge／rect／poly／arc／rotor）。
所有零件本體 `collision_layer = 2`、`collision_mask = 0`，`physics_material` 的 `bounce` 取零件資料、
摩擦力固定（靜態 0.04、rotor 0.06），並以 meta `pi` 記錄零件 idx。

#### Scenario: 中層零件生成碰撞體
- **WHEN** 在盤面放下一頭犀牛（poly）
- **THEN** 生成一個 StaticBody2D，掛一個由 `poly_points` 產生的凸多邊形，彈性 0.92

註：`CLAUDE.md` 的形狀清單列了 `tri`，但沒有這種 shape；`poly_points` 只在沒填 `poly` 時以 `tri == "iso"` 選預設輪廓。

### Requirement: 自由旋轉
零件 SHALL 以整數角度 `rot ∈ [0, 360)` 存放，操作以 15° 為一格（UI 見 `ui-build-controls`「旋轉」）。
碰撞體與輪廓都依 `rot` 旋轉；`rotor` 則把 `rot` 當作本體的初始角度（擺動槓桿當作擺動中心）。

#### Scenario: 三角板轉 90°
- **WHEN** 三角板以 `rot = 90` 放置
- **THEN** 碰撞多邊形與繪製輪廓都是原始直角三角形繞中心轉 90°，斜邊方向改變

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
本體的運動見「機械零件運動」。

#### Scenario: 旋轉靶 0°
- **WHEN** 旋轉靶以 `rot = 0` 放置
- **THEN** 碰撞膠囊是橫的，和畫出來的橫桿重疊

#### Scenario: 轉盤
- **WHEN** 轉盤（`blades = 2`、`spin = 1`）放在 `(cx + cy)` 為奇數的位置
- **THEN** 兩根交叉的膠囊（四支葉片）以每秒 2 rad 逆向旋轉

#### Scenario: 轉盤斜擺
- **WHEN** 轉盤以 45° 放置（佔格 6×6）
- **THEN** 膠囊長度與 0° 時相同（約 75.6 px），畫出來的葉片也一樣長

### Requirement: 機械零件運動
`rotor` 本體 SHALL 以 `rot` 為初始角度，每物理幀：有 `swing_amp`（擺動）時 `rotation = rot + swing_amp · sin(t · swing_speed)`（`t` 為牆鐘秒數），
否則 `rotation += ROTOR_OMEGA (2.0 rad/s) × spin × delta`。
`spin` 取自盤面零件的 `p.spin = 資料 spin（預設 1）×（(cx + cy) 為偶數 ? +1 : −1）`。

#### Scenario: 擺動槓桿
- **WHEN** 猴子（擺動槓桿）以 `rot = 0` 放置
- **THEN** 本體在 ±42° 之間以 2.4 rad/s 的正弦來回擺動，碰撞桿與畫面一起擺動

### Requirement: 繪製順序與對應
`_draw_parts` SHALL 依「下層 → 上層 → 中層」繪製，讓碰撞件永遠疊在效果帶上。
`field` 畫成場、`rotor` 依本體目前角度、以與碰撞體相同的資料尺寸畫葉片、`poly`／`arc` 畫輪廓、`zone` 不在這裡畫（畫在結算帶）、
其餘畫成圓釘或徽章；非 field／zone 的零件被撞後 0.17 秒內疊一層白色閃光。
繪製位置使用含擊退偏移的 `center_of`／`rect_of`（見 `part-board`「擊退偏移」）。

形狀本體（＝碰撞剪影）畫完後，動物特徵由 `scripts/v4/animal_art.gd` 依資料的 `look` 疊上：
`back()` 畫在本體後面（尖刺、鬃毛、尾屏、翅膀、耳朵、冠羽、鰭、鉗、捲尾），`front()` 畫在本體上面（眼睛、嘴喙、角、鬍鬚、殼紋、鱗片），
`flock()` 畫群體剪影，`pocket()` 在結算杯上畫洞口動物。
特徵只裝飾，MUST NOT 改變碰撞體；徽章下方的小標依 `eff`（倍率／分裂／彈射／傳送／躍起）或 `combo`、`pts` 產生，不比對 id。

#### Scenario: 聚光燈蓋在旋轉靶上
- **WHEN** 蜂鳥被貓頭鷹強化（`boost > 1`）
- **THEN** 蜂鳥外圍畫一圈暖色圓弧

#### Scenario: 特徵位置
- **WHEN** 畫各種形狀的動物
- **THEN** 圓釘與徽章在中心畫臉、長條桿在桿的一端畫頭、轉子在軸心、多邊形在重心、弧形板在弧的一端畫蛇頭
- **AND** 雁群在天空畫 V 字小鳥、沙丁魚群在海裡畫小魚

#### Scenario: 動物特徵不改碰撞體
- **WHEN** 刺蝟的尖刺畫到半徑外
- **THEN** 碰撞體仍是半徑 `r` 的圓，球只在圓周反彈
