extends RefCounted

# 機台幾何：所有模組共用一份，畫圖與物理才不會各算各的。
# 盤面 15×19 格、格寬 610/15；發射器在機台最右側的獨立軌道，不佔建造區。

const VIEW_W := 720.0
const VIEW_H := 1280.0

const FX0 := 55.0
const FY0 := 150.0
const GS := 2                            # 網格密度：每個設計格切成幾格（零件 w,h 會 ×GS）
const COLS := 28
const ROWS := 38
const CELL := 610.0 / 30.0
const FX1 := FX0 + COLS * CELL          # 665
const FIELD_BOTTOM := FY0 + ROWS * CELL # 923.3

const LAND_Y := 936.0
const LAND_H := 38.0
const LAND_CELLS := 10

const BALL_R := 25.0
const BALL_GRAVITY := 1.10   # v4.57：0.82 → 1.10，小豬掉得更快、節奏更爽快

# --- 發射軌道（右側，x 670..714，軌道加高、球從更高處進場） ---
const RAIL_CH_X := 675.0
const RAIL_R_IN := 6.0
const RAIL_R_OUT := 84.0
const ARC_CX := 630.0
const ARC_CY := 238.0   # v4.71：245 → 238，出口再往上抬一點（外圈頂 238-84=154，剛好貼著機台頂框）
const ARC_DEG := 105.0
const LAUNCH_Y := 896.0

# 拉把：拉到底 120 px，力道在最小與最大之間線性對應（太輕會上不去，球會滾回拉把）
const LAUNCH_MIN := 1150.0   # v4.57：配合重力加大，發射力道 ×1.15
const LAUNCH_MAX := 2450.0
const PULL_MAX := 120.0
const KNOB_Y := 856.0

# 右上角被圓弧佔用的格子（不能蓋零件）
const ARC_BLOCK_COLS := 4
const ARC_BLOCK_ROWS := 10

# 發射口禁放區（v4.71）：出口正前方這段不准擺零件，
# 不然一隻動物擺在洞口就能白撿每一顆球。7 欄 × 7 列的 L 形，
# 和上面的圓弧佔用區一起由 blocked_cell() 判定，畫圖與規則共用同一份。
const MOUTH_GUARD_COLS := 7
const MOUTH_GUARD_ROWS := 7

# 空／陸／海三區的分界（設計列，乘 GS 後是實際列）：空 0..9、陸 10..27、海 28..37
const REGION_SKY_END := 5
const REGION_SEA_START := 14


static func cell_rect(cx: int, cy: int, w: int, h: int) -> Rect2:
	return Rect2(FX0 + float(cx) * CELL, FY0 + float(cy) * CELL,
		float(w) * CELL, float(h) * CELL)


static func cell_center(cx: float, cy: float, w: float, h: float) -> Vector2:
	return Vector2(FX0 + (cx + w * 0.5) * CELL, FY0 + (cy + h * 0.5) * CELL)


# 這一格能不能擺零件（圓弧佔用 ＋ 發射口禁放）；board 與畫圖都問這一個
static func blocked_cell(cx: int, cy: int) -> bool:
	if cx >= COLS - ARC_BLOCK_COLS and cy < ARC_BLOCK_ROWS:
		return true
	if cx >= COLS - MOUTH_GUARD_COLS and cy < MOUTH_GUARD_ROWS:
		return true
	return false
