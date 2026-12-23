extends RefCounted

# 機台幾何：所有模組共用一份，畫圖與物理才不會各算各的。
# 盤面 28×38 細格、格寬 610/30；發射器在機台最右側的獨立軌道，不佔建造區。
# v4.72：盤面往下移 150 px，機台上方多出「軌道頭部」，圓弧整個搬到盤面之上，
#        盤面 28×38 全部格子都能擺零件（右上角不再有任何禁放區）。

const VIEW_W := 720.0
const VIEW_H := 1430.0

const FX0 := 55.0
const FY0 := 239.0           # v4.73：鳥園往上加 3 格（盤面頂端上移，陸/海與底部不動）
const GS := 2                            # 網格密度：每個設計格切成幾格（零件 w,h 會 ×GS）
const COLS := 28
const ROWS := 41           # v4.73：38 → 41（鳥園 +3 列）
const CELL := 610.0 / 30.0
const FX1 := FX0 + COLS * CELL          # 624.3
const FIELD_BOTTOM := FY0 + ROWS * CELL # 1072.7

const LAND_Y := 1086.0
const LAND_H := 38.0
const LAND_CELLS := 10

const BALL_R := 25.0
# v4.80：小豬整體快慢（1.0＝v4.79）。所有給小豬的速度 ×BALL_SPEED、重力 ×平方，
# 所以路線、彈跳高度都不變，只是跑得更快；要調快慢只改這一個數字，新增速度常數時也要乘它
const BALL_SPEED := 1.45   # v4.84：1.15 → 1.45，一進場就快
const BALL_GRAVITY := 1.10 * BALL_SPEED * BALL_SPEED   # v4.57：0.82 → 1.10

# --- 發射軌道（v4.72：整條搬到盤面上方，出口在盤面頂端之上，球用拋物線掉進天空區） ---
const RAIL_CH_X := 675.0
const RAIL_R_IN := 6.0
const RAIL_R_OUT := 84.0
const ARC_CX := 630.0
const ARC_CY := 155.0   # v4.73：跟著盤面上移（外圈頂 71、外圈底 239，剛好貼齊盤面頂端）
const ARC_DEG := 105.0
const LAUNCH_Y := 1046.0

# 拉把：拉到底 120 px，力道在最小與最大之間線性對應（太輕會上不去，球會滾回拉把）
const LAUNCH_MIN := 1150.0   # v4.57：配合重力加大，發射力道 ×1.15
const LAUNCH_MAX := 2450.0
const PULL_MAX := 120.0
const KNOB_Y := 1006.0

# 機台上方軌道頭部：屋頂（球的硬上限）、盤面頂端、軌道槽底
const HEAD_ROOF := 71.0        # 頭部屋頂（畫面上盤面背景的上緣，純視覺）
const HEAD_CEIL := 12.0         # v4.72e：物理天花板再拉到最頂（球心最低 37），讓球可以「衝上天」
const RAIL_BOT := 1050.0        # 軌道槽底（彈簧與通道牆的下端）

# v4.72：不再有禁放區，所有格子都能擺零件（圓弧已在盤面上方，不佔任何格子）
const ARC_BLOCK_COLS := 0
const ARC_BLOCK_ROWS := 0

# 空／陸／海三區的分界（設計列，乘 GS 後是實際列）：空 0..9、陸 10..27、海 28..37
const REGION_SKY_END := 8
const REGION_SEA_START := 17


static func cell_rect(cx: int, cy: int, w: int, h: int) -> Rect2:
	return Rect2(FX0 + float(cx) * CELL, FY0 + float(cy) * CELL,
		float(w) * CELL, float(h) * CELL)


static func cell_center(cx: float, cy: float, w: float, h: float) -> Vector2:
	return Vector2(FX0 + (cx + w * 0.5) * CELL, FY0 + (cy + h * 0.5) * CELL)


# v4.72：整個盤面都能擺（保留函式，週邊程式與畫圖共用同一個判斷）
static func blocked_cell(cx: int, cy: int) -> bool:
	if cx < 0 or cy < 0 or cx >= COLS or cy >= ROWS:
		return true
	return false