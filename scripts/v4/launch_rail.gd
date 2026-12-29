extends RefCounted
# v6.3 台灣夜市彈珠台「屋頂圓弧」發射軌道（幾何＋預測）
#
# 球心線＝ ① 右側純垂直發射道（x=RAIL_CH_X，y=LAUNCH_Y → ARC_CY）
#          ＋② 屋頂上半圓（圓心 (ARC_CX, ARC_CY)、半徑 RAIL_R_PATH）
#          ＋③ 左側沿外牆垂直落下的出口（在 theta=-π 之後切成自由落體）
#
# 極座標：右邊 3 點鐘 theta=0、頂端 12 點鐘 -π/2、左邊 9 點鐘 -π（往左是 theta 遞減）
#   x = cx + r·cos(theta)、y = cy + r·sin(theta)
#   往前（逆時針）的單位切線 = (sin(theta), -cos(theta))
#   切線上的重力分量 a_t = -g·cos(theta)
#   貼不住（重力朝圓心分量 > 離心力）的條件：v²/r < -g·sin(theta)

const G = preload("res://scripts/v4/geom.gd")

var grav := 980.0 * G.BALL_GRAVITY   # 球實際感受到的重力（px/s²）
var cx := 0.0
var cy := 0.0
var r := 0.0          # 球心貼軌半徑（已扣掉球半徑）
var lane_len := 0.0


func _init() -> void:
	cx = G.ARC_CX
	cy = G.ARC_CY
	r = G.RAIL_R_PATH
	lane_len = G.LAUNCH_Y - G.ARC_CY


func pos_at(th: float) -> Vector2:
	return Vector2(cx + r * cos(th), cy + r * sin(th))


func tangent_at(th: float) -> Vector2:
	return Vector2(sin(th), -cos(th))


# 依離手初速 v0 預測整條軌跡：回傳 {pts, ok, why, th, v, vel, flight}
# flight 是脫軌後的自由落體取樣（只到掉進盤面頂端 y=FY0 為止），給畫面上的虛線與驗收用
func simulate(v0: float, dt := 1.0 / 120.0) -> Dictionary:
	var pts := PackedVector2Array()
	pts.append(Vector2(G.RAIL_CH_X, G.LAUNCH_Y))
	var v := v0
	var s := 0.0
	var guard := 0
	while s < lane_len and guard < 6000:
		v -= grav * dt
		if v <= 0.0:
			return {"pts": pts, "ok": false, "why": "力道不足（爬不到圓弧）", "th": 0.0, "v": v,
				"vel": Vector2.ZERO, "flight": PackedVector2Array()}
		s += v * dt
		pts.append(Vector2(G.RAIL_CH_X, G.LAUNCH_Y - minf(s, lane_len)))
		guard += 1
	var th := 0.0
	var out := {}
	while th > -PI and guard < 20000:
		v += -grav * cos(th) * dt
		th -= (v / r) * dt
		pts.append(pos_at(th))
		if v * v / r < -grav * sin(th):
			out = {"ok": true, "why": "脫軌", "th": th, "v": v,
				"vel": Vector2(v * sin(th), -v * cos(th))}
			break
		guard += 1
	if out.is_empty():
		out = {"ok": true, "why": "滑到左側出口", "th": -PI, "v": v, "vel": Vector2(0.0, v)}
	# 脫軌後自由落體（只畫到盤面頂端，進盤面後的釘子碰撞交給物理）
	var p := pos_at(float(out["th"]))
	var vel: Vector2 = out["vel"]
	var fl := PackedVector2Array()
	fl.append(p)
	for i in 400:
		vel.y += grav * dt
		p += vel * dt
		fl.append(p)
		if p.y >= G.FY0:
			break
	out["pts"] = pts
	out["flight"] = fl
	return out
