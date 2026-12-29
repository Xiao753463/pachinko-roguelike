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

# --- 發射軌道（v6.3：台灣夜市彈珠台「屋頂圓弧」） ---
# 屋頂就是機台外框：右側純垂直發射道 → 上半圓拱（屋頂）→ 左側沿外牆垂直落下。
# 球不是靠碰撞在通道裡彈，而是「貼軌狀態機」把它約束在球心線上（見 launch_rail.gd / ball_mgr._advance_lrail）：
#   狀態 A：發射道純垂直上升，v -= g·dt
#   狀態 B：貼合屋頂圓弧（極座標 theta：右 3 點鐘 0 → 頂端 -π/2 → 左 9 點鐘 -π），
#           a_t = -g·cos(theta)、v += a_t·dt、theta -= (v/r)·dt，
#           當 v²/r < -g·sin(theta)（重力朝圓心分量 > 離心力）就脫軌 → 狀態 C 自由落下
#   狀態 C：一般物理（重力＋釘子碰撞）
const RAIL_CH_X := 675.0        # 發射道球心線 x
const RAIL_W := 39.0            # 軌道／外框半寬（球半徑 25 剛好躺在溝裡）
const ARC_CX := 378.5           # 屋頂圓心 x（左右兩端 x = 82 / 675）
const ARC_CY := 392.0           # 屋頂圓心 y（＝左右兩端的球心高度，已在盤面頂端 239 之下）
const RAIL_R_PATH := 296.5      # 球心貼軌半徑 r（＝外框內緣半徑 − 球半徑）
# 力道 → 離手初速（狀態 A 的 vy = -v）。校準依據（g=2267、發射道高 654、拱高 r=296.5）：
#   剛好爬到圓弧入口：sqrt(2·g·654) ≈ 1,723
#   貼過頭頂不脫軌：sqrt(2·g·654 + 3·g·r) ≈ 2,232
# 所以 0% → 2100 只在右肩就脫軌、58% → 約在頭頂前中段（theta≈-82°）脫軌、100% → 一路滑到左側出口。
const LAUNCH_V_MIN := 1735.0    # 0%：剛好爬到屋頂圓弧入口（1722 是理論值），再低就滑回拉把
const LAUNCH_V_MAX := 2320.0    # 100%：貼過頭頂一路滑到左側（2245 剛好能過頭頂 + 左側落下）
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


# v6.4：屋頂是圓弧也是會撞的牆，所以「盤面」只到弧的內壁為止 —— 最上面幾列的左右角落會被弧吃掉
const ROOF_WALL_R := RAIL_R_PATH + BALL_R   # 321.5：外框內壁半徑（球心 296.5 ＋ 球半徑 25）

# 這個 x 上「盤面天花板」的高度（屋頂內壁）；x 不在弧的範圍內就回一個很負的值（＝不影響）
# r 可以傳比內壁更小的半徑，畫虛線框時往盤面內縮幾 px 才不會被外框蓋住
static func roof_y_at(x: float, r := ROOF_WALL_R) -> float:
	var dx := absf(x - ARC_CX)
	if dx > r:
		return -1.0e9
	return ARC_CY - sqrt(maxf(0.0, r * r - dx * dx))


# 這一點在不在屋頂弧的內側空間（＝球跑得到、零件擺得下的地方）
static func in_roof_room(p: Vector2) -> bool:
	if p.y >= ARC_CY:
		return true
	return p.distance_to(Vector2(ARC_CX, ARC_CY)) <= ROOF_WALL_R - 1.0


static func cell_center(cx: float, cy: float, w: float, h: float) -> Vector2:
	return Vector2(FX0 + (cx + w * 0.5) * CELL, FY0 + (cy + h * 0.5) * CELL)


# v4.72：整個盤面都能擺（保留函式，週邊程式與畫圖共用同一個判斷）
# v6.4：屋頂弧線吃掉的角落格子算「盤面外」——擺了球也碰不到
static func blocked_cell(cx: int, cy: int) -> bool:
	if cx < 0 or cy < 0 or cx >= COLS or cy >= ROWS:
		return true
	return not in_roof_room(cell_center(cx, cy, 1, 1))