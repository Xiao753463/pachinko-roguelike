extends RefCounted
# v6.5 台灣夜市彈珠台「平頂＋左右兩個 90° 小圓角」發射軌道（幾何＋預測）
#
# 球心線＝ ① 右側純垂直發射道（x=RAIL_CH_X，y=LAUNCH_Y → CORNER_Y）
#          ＋② 右上 90° 圓角（圓心 (CORNER_TR_X, CORNER_Y)、半徑 RAIL_R_PATH，theta 0 → -π/2）
#          ＋③ 平頂水平段（y=RAIL_FLAT_Y，x=CORNER_TR_X → CORNER_TL_X）
#          ＋④ 左上 90° 圓角（theta -π/2 → -π）→ 沿左側內壁垂直落下
#
# 極座標：右邊 3 點鐘 theta=0、頂端 12 點鐘 -π/2、左邊 9 點鐘 -π（往左是 theta 遞減）
#   x = cx + r·cos(theta)、y = cy + r·sin(theta)
#   往前（逆時針）的單位切線 = (sin(theta), -cos(theta))
#   切線上的重力分量 a_t = -g·cos(theta)
#   貼不住（重力朝圓心分量 > 離心力）的條件：v²/r < -g·sin(theta)
#
# 狀態機（ball_mgr._advance_lrail）：
#   A 發射道純垂直上升 → B 右上圓角（可能中途脫軌）→ 平頂：離手瞬間純水平向左（vx=-v, vy=0）
#   之後就是「自然貼頂飛行」：太快就靠 ball_mgr._roof_clamp 壓在平頂滑、左上圓角接住往下掉；
#   太慢就在平頂前中段畫出高弧線落進中央釘陣。左右兩個圓角都由 _roof_clamp 當牆處理。

const G = preload("res://scripts/v4/geom.gd")

var grav := 980.0 * G.BALL_GRAVITY   # 球實際感受到的重力（px/s²）
var cx := 0.0          # 右上圓角圓心
var cy := 0.0
var r := 0.0           # 球心貼壁半徑（已扣掉球半徑）
var lane_len := 0.0
var flat_x0 := 0.0     # 平頂右端（＝右上圓角圓心 x）
var flat_x1 := 0.0     # 平頂左端（＝左上圓角圓心 x）


func _init() -> void:
	cx = G.CORNER_TR_X
	cy = G.CORNER_Y
	r = G.RAIL_R_PATH
	lane_len = G.LAUNCH_Y - G.CORNER_Y
	flat_x0 = G.CORNER_TR_X
	flat_x1 = G.CORNER_TL_X


# 右上圓角上的點（theta 0 → -π/2）
func pos_at(th: float) -> Vector2:
	return Vector2(cx + r * cos(th), cy + r * sin(th))


func tangent_at(th: float) -> Vector2:
	return Vector2(sin(th), -cos(th))


# 左上圓角上的點（theta -π/2 → -π）
func pos_left(th: float) -> Vector2:
	return Vector2(G.CORNER_TL_X + r * cos(th), G.CORNER_Y + r * sin(th))


# 整條球心線取樣（給 HUD 讓位檢查與預覽用）：發射道 → 右上角 → 平頂 → 左上角 → 左牆
func path_pts() -> Array:
	var pts: Array = []
	pts.append(Vector2(G.RAIL_CH_X, G.LAUNCH_Y))
	for i in 13:
		pts.append(Vector2(G.RAIL_CH_X, lerpf(G.LAUNCH_Y, G.CORNER_Y, float(i) / 12.0)))
	for i in 13:
		pts.append(pos_at(-PI * 0.5 * float(i) / 12.0))
	for i in 13:
		pts.append(Vector2(lerpf(G.CORNER_TR_X, G.CORNER_TL_X, float(i) / 12.0), G.RAIL_FLAT_Y))
	for i in 13:
		pts.append(pos_left(-PI * 0.5 - PI * 0.5 * float(i) / 12.0))
	pts.append(Vector2(G.RAIL_LEFT_X, G.FY0))
	return pts


# 平頂＋左右圓角的「天花板」約束（預測軌跡要跟實際物理一致，所以模擬時照樣夾一次）
# 回傳 [位置, 速度]
func _clamp_roof(p: Vector2, vel: Vector2) -> Array:
	if p.y >= cy:
		# 圓角以下：左右兩側內壁（左牆 80、發射道內牆 675）
		if p.x < G.RAIL_LEFT_X:
			p.x = G.RAIL_LEFT_X
			vel.x = maxf(vel.x, 0.0)
		elif p.x > G.RAIL_CH_X:
			p.x = G.RAIL_CH_X
			vel.x = minf(vel.x, 0.0)
		return [p, vel]
	if p.x > cx or p.x < G.CORNER_TL_X:
		var c := Vector2(cx, cy) if p.x > cx else Vector2(G.CORNER_TL_X, cy)
		var d := p - c
		var dist := d.length()
		if dist > r and dist > 0.001:
			var n := d / dist
			var vr := vel.dot(n)
			p = c + n * r
			if vr > 0.0:
				vel -= n * vr
		return [p, vel]
	if p.y < G.RAIL_FLAT_Y:
		p.y = G.RAIL_FLAT_Y
		vel.y = maxf(vel.y, 0.0)
	return [p, vel]


# 依離手初速 v0 預測整條軌跡：回傳 {pts, ok, why, th, v, vel, flight, land}
# flight 是脫離軌道後（含平頂貼頂飛行與左上圓角）的自由飛行取樣，只畫到掉進盤面頂端 y=FY0 為止
func simulate(v0: float, dt := 1.0 / 120.0) -> Dictionary:
	var pts := PackedVector2Array()
	pts.append(Vector2(G.RAIL_CH_X, G.LAUNCH_Y))
	var v := v0
	var s := 0.0
	var guard := 0
	while s < lane_len and guard < 6000:
		v -= grav * dt
		if v <= 0.0:
			return {"pts": pts, "ok": false, "why": "力道不足（爬不到右上圓角）", "th": 0.0, "v": v,
				"vel": Vector2.ZERO, "flight": PackedVector2Array(), "land": Vector2.ZERO}
		s += v * dt
		pts.append(Vector2(G.RAIL_CH_X, G.LAUNCH_Y - minf(s, lane_len)))
		guard += 1
	# 右上 90° 圓角
	var th := 0.0
	var out := {}
	while th > -PI * 0.5 and guard < 20000:
		v += -grav * cos(th) * dt
		th -= (v / r) * dt
		pts.append(pos_at(maxf(th, -PI * 0.5)))
		if v * v / r < -grav * sin(th):
			out = {"why": "右上圓角脫軌", "th": th, "v": v,
				"vel": Vector2(v * sin(th), -v * cos(th))}
			break
		guard += 1
	if out.is_empty():
		out = {"why": "平頂自然貼頂飛行", "th": -PI * 0.5, "v": v, "vel": Vector2(-v, 0.0)}
	# 脫離軌道後的自由飛行（照 _roof_clamp 的規則夾，才會跟實機一致）
	var p := Vector2(G.CORNER_TR_X, G.RAIL_FLAT_Y)
	if float(out["th"]) > -PI * 0.5 + 0.0001:
		p = pos_at(float(out["th"]))
	var vel: Vector2 = out["vel"]
	var fl := PackedVector2Array()
	fl.append(p)
	var land := p
	for i in 900:
		vel.y += grav * dt
		p += vel * dt
		var cq := _clamp_roof(p, vel)
		p = cq[0]
		vel = cq[1]
		fl.append(p)
		land = p
		if p.y >= G.FY0:
			break
	if p.x <= G.RAIL_LEFT_X + 1.0 and p.y > G.CORNER_Y:
		out["why"] = "沿左側內壁落下"
	var o := {"pts": pts, "ok": true, "land": land}
	o.merge(out)
	o["flight"] = fl
	return o
