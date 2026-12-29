extends RefCounted

# 機台幾何：所有模組共用一份，畫圖與物理才不會各算各的。
# 盤面 28×42 細格、格寬 610/30×41/42；發射器在機台最右側的獨立軌道，不佔建造區。
# v4.72：盤面往下移 150 px，機台上方多出「軌道頭部」，圓弧整個搬到盤面之上，
#        盤面 28×38 全部格子都能擺零件（右上角不再有任何禁放區）。

const VIEW_W := 720.0
const VIEW_H := 1430.0

const FX0 := 55.0
const FY0 := 239.0           # v4.73：鳥園往上加 3 格（盤面頂端上移，陸/海與底部不動）
const GS := 2                            # 網格密度：每個設計格切成幾格（零件 w,h 會 ×GS）
const COLS := 28
const ROWS := 42           # v5.4：41 → 42，讓空/陸/海剛好各 14 列（三等分）
const CELL := 610.0 / 30.0 * 41.0 / 42.0   # v5.4：42 列壓進原本 41 列的高度（盤底維持 1072.7）
const FX1 := FX0 + COLS * CELL          # 610.8
const FIELD_BOTTOM := FY0 + ROWS * CELL # 1072.66（跟 v5.3 一樣，站台與手牌不用動）

const LAND_Y := 1086.0
const LAND_H := 38.0
const LAND_CELLS := 10

const BALL_R := 25.0
# v4.80：小豬整體快慢（1.0＝v4.79）。所有給小豬的速度 ×BALL_SPEED、重力 ×平方，
# 所以路線、彈跳高度都不變，只是跑得更快；要調快慢只改這一個數字，新增速度常數時也要乘它
const BALL_SPEED := 1.45   # v4.84：1.15 → 1.45，一進場就快
const BALL_GRAVITY := 1.10 * BALL_SPEED * BALL_SPEED   # v4.57：0.82 → 1.10

# --- 發射軌道（v6.2：夜市彈珠台「貼軌」拱門） ---
# 發射道在右側，往上接一個 180° 的橢圓拱門，拱門左端直接掉進天空區最左側。
# 球在軌上不是靠碰撞體彈跳，而是被「約束在球心線」上跑（見 launch_rail.gd / ball_mgr._advance_lrail）。
const RAIL_CH_X := 675.0        # 發射道球心線 x
const RAIL_W := 39.0            # 軌道半寬（畫面上的溝寬；球半徑 25 剛好躺進去）
const ARC_CX := 462.5           # 拱門中心 x（右端 675、左端 250）
const ARC_CY := 240.0           # 拱門兩端高度＝盤面頂端（球在這裡掉進天空區）
const RAIL_A := 212.5           # 拱門半寬
const RAIL_B := 140.0           # 拱門高（頂點 y=100）
# 貼軌發射：力道只決定「離手瞬間」的初速，而且是純垂直向上（vx=0、vy<0）。
# 速度要夠大才爬得上 806px 的發射道（地表重力 2267px/s²），到拱門底剩 550～1250，
# 那個區間才會出現「60% 在拱頂脫軌、100% 繞過左肩」的分岔。
const LAUNCH_V_MIN := 2105.0
const LAUNCH_V_MAX := 2295.0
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

# 空／陸／海三區的分界（單位＝設計列，程式裡要 ×GS 才是實際格列）
# v5.4 三等分：天空 < 7*GS（格列 0–13）、陸地 7*GS..14*GS-1（14–27）、海洋 ≥ 14*GS（28–41），各 14 列＝33.3%
# 原本是 8／17：天空 16 列、陸地 18 列、海洋 7 列（39.0／43.9／17.1）
const REGION_SKY_END := 7
const REGION_SEA_START := 14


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