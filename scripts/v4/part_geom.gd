extends RefCounted

# =====================================================================
# PartGeom：通用零件幾何
#
# 一個零件只用六個欄位描述，任何模組都透過這裡算：
#   shape  形狀：circle／rect／poly／arc／badge／field／zone
#   w,h    尺寸（以格為單位）
#   r      圓形半徑（circle／badge）
#   bar_r  桿狀厚度（rect）
#   poly   多邊形輪廓，單位座標（-1..1），例如三角板
#   arc    圓弧帶：{"r0":內緣比例,"r1":外緣比例,"deg":張角}
#   rot    旋轉角度（0..359，15 度為一格）
#
# 新的「三角板」「弧形板」只要在 part_db 加一筆（shape=poly／arc），
# 碰撞體、外框、繪製輪廓都由此產生，不需要改 board 或繪圖程式。
# =====================================================================

const G = preload("res://scripts/v4/geom.gd")

# 預設多邊形（沒填 poly 時用）：直角三角形與等腰三角形
const POLY_TRI := [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1)]
const POLY_ISO := [Vector2(0, -1), Vector2(1, 1), Vector2(-1, 1)]


# 佔用格數：自由角度（15 度為單位）時，算出「旋轉後的邊界框」有多少格
# - circle／badge 轉了形狀也不變，佔格固定是資料尺寸 w×h
# - rect 用桿子的真正長度與厚度算緊湊框，所以 0 度時可能比資料尺寸小（長條板 5×2）
# - 其他形狀 0／90 度回到 w×h（90 度長寬互換），斜擺依外接框長大
static func foot(d: Dictionary, rot: int) -> Vector2i:
	var w := maxi(1, int(d.get("w", 1)))
	var h := maxi(1, int(d.get("h", 1)))
	if String(d.get("shape", "")) in ["circle", "badge"]:
		return Vector2i(w, h)
	var a := rot_rad(rot)
	var hx := float(w) * G.CELL * 0.5
	var hy := float(h) * G.CELL * 0.5
	if String(d.get("shape", "")) == "rect":
		# 桿子只有一條細長帶，用真正的長度與厚度算外接框，不要用整格方框
		hx = float(maxi(w, h)) * G.CELL * 0.5 - clampf(float(d.get("bar_r", 11.0)), 4.0, 19.5)
		hy = clampf(float(d.get("bar_r", 11.0)), 4.0, 19.5) + 5.0
	var ax := absf(hx * cos(a)) + absf(hy * sin(a))
	var ay := absf(hx * sin(a)) + absf(hy * cos(a))
	# 用 ceil 無條件進位，保證旋轉後的零件一定完整落在佔格框內
	return Vector2i(maxi(1, int(ceil(ax * 2.0 / G.CELL - 0.02))), maxi(1, int(ceil(ay * 2.0 / G.CELL - 0.02))))


# 零件在盤面上的矩形（以格為單位）
static func rect_at(cx: int, cy: int, fw: int, fh: int) -> Rect2:
	return G.cell_rect(cx, cy, fw, fh)


# v4.77：斜擺佔格＝「實際輪廓覆蓋的格子」。
# 回傳相對邊界框左上角 (cx, cy) 的格子偏移陣列；回傳空陣列表示沿用整個邊界框（0 度、洞口、場地型）。
# 判斷方式：每格中心轉回未旋轉座標後，看有沒有落在真正的形狀裡（多邊形用射線法）。
static func cell_mask(d: Dictionary, rot: int) -> Array:
	var f := foot(d, rot)
	var shape := String(d.get("shape", ""))
	if shape in ["zone", "field", "rect", "rotor", "arc"] or int(rot) % 360 == 0:
		return []
	var out: Array = []
	var a := -rot_rad(rot)
	var half := Vector2(float(f.x) * 0.5, float(f.y) * 0.5)
	for y in f.y:
		for x in f.x:
			var u := (Vector2(float(x) + 0.5, float(y) + 0.5) - half).rotated(a)
			if _inside_local(d, u):
				out.append(Vector2i(x, y))
	return out


# 未旋轉座標（以邊界框中心為原點、單位是格）裡，這個點在不在形狀內
static func _inside_local(d: Dictionary, u: Vector2) -> bool:
	var w := maxf(1.0, float(int(d.get("w", 1))))
	var h := maxf(1.0, float(int(d.get("h", 1))))
	var half := Vector2(w, h) * 0.5
	var shape := String(d.get("shape", ""))
	if shape == "circle" or shape == "badge":
		var r := float(d.get("r", 0.0))
		if r <= 0.0:
			r = minf(half.x, half.y) * G.CELL
		# 留 0.35 格的容差，避免圓形邊緣那一格被判成沒佔到
		return u.length() <= r / G.CELL + 0.35
	if shape == "poly":
		var src: Array = d.get("poly", POLY_ISO if String(d.get("tri", "")) == "iso" else POLY_TRI)
		var pts := PackedVector2Array()
		for q in src:
			pts.append((q as Vector2) * (half - Vector2(2.0, 2.0) / G.CELL))
		return _point_in_poly(u, pts)
	return true


static func _point_in_poly(p: Vector2, poly: PackedVector2Array) -> bool:
	var inside := false
	var n := poly.size()
	if n < 3:
		return true
	var j := n - 1
	for i in n:
		var a := poly[i]
		var b := poly[j]
		if ((a.y > p.y) != (b.y > p.y)) \
				and (p.x < (b.x - a.x) * (p.y - a.y) / (b.y - a.y) + a.x):
			inside = not inside
		j = i
	return inside


static func rot_rad(rot: int) -> float:
	return deg_to_rad(float(rot))


# 圓形半徑（依佔用格夾住，避免溢出格子太多）
static func radius_of(d: Dictionary, fw: int, fh: int) -> float:
	var r := float(d.get("r", 0.0))
	var lim := minf(float(fw), float(fh)) * G.CELL * 0.5
	if r <= 0.0:
		r = lim
	return minf(r, lim + 4.0)


# 桿狀：半長與方向（沿著比較長的一邊）
static func bar_axis(fw: int, fh: int) -> Dictionary:
	var horizontal := fw >= fh
	var half := (float(fw) if horizontal else float(fh)) * G.CELL * 0.5
	return {"horizontal": horizontal, "half": half}


# 多邊形輪廓（世界座標，已旋轉）：用未旋轉的尺寸造形再旋轉，旋轉後剛好貼合格子
static func poly_points(d: Dictionary, ctr: Vector2, rot: int) -> PackedVector2Array:
	var src: Array = d.get("poly", POLY_ISO if String(d.get("tri", "")) == "iso" else POLY_TRI)
	var half := Vector2(float(int(d.get("w", 1))) * G.CELL * 0.5 - 2.0,
		float(int(d.get("h", 1))) * G.CELL * 0.5 - 2.0)
	var a := rot_rad(rot)
	var out := PackedVector2Array()
	for q in src:
		var v: Vector2 = (q as Vector2) * half
		out.append(ctr + v.rotated(a))
	return out


# 圓弧帶（弧形板）：回傳外緣、內緣兩串點，以及封閉輪廓
static func arc_points(d: Dictionary, ctr: Vector2, rot: int, segs := 10) -> Dictionary:
	var fw := int(d.get("w", 1))
	var fh := int(d.get("h", 1))
	var half := minf(float(fw), float(fh)) * G.CELL * 0.5 - 2.0
	return arc_band(d, ctr, rot, half, segs)


static func arc_band(d: Dictionary, ctr: Vector2, rot: int, half: float, segs: int) -> Dictionary:
	var spec: Dictionary = d.get("arc", {})
	var deg := float(spec.get("deg", 150.0))
	var r0 := float(spec.get("r0", 0.55))
	var r1 := float(spec.get("r1", 1.0))
	var a := rot_rad(rot) - PI * 0.5
	var outer := PackedVector2Array()
	var inner := PackedVector2Array()
	for i in segs + 1:
		var t := float(i) / float(segs)
		var ang := a + deg_to_rad(-deg * 0.5 + deg * t)
		outer.append(ctr + Vector2(cos(ang), sin(ang)) * (half * r1))
		inner.append(ctr + Vector2(cos(ang), sin(ang)) * (half * r0))
	var loop := PackedVector2Array()
	for q in outer:
		loop.append(q)
	for i in range(inner.size() - 1, -1, -1):
		loop.append(inner[i])
	return {"outer": outer, "inner": inner, "loop": loop}


# 弧形板的碰撞：把圓弧帶切成 n 段「近似凸」的四邊形，逐段掛碰撞體
# （整條弧形帶是凹多邊形，直接丟給 ConvexPolygonShape2D 會出錯）
# 大小用資料尺寸（跟 arc_points 繪製同一個 half），斜擺時碰撞才不會比畫面大
static func arc_slices(d: Dictionary, rot: int, n := 4) -> Array:
	var half := minf(float(int(d.get("w", 1))), float(int(d.get("h", 1)))) * G.CELL * 0.5 - 2.0
	var spec: Dictionary = d.get("arc", {})
	var deg := float(spec.get("deg", 150.0))
	var r0 := float(spec.get("r0", 0.55))
	var r1 := float(spec.get("r1", 1.0))
	var a := rot_rad(rot) - PI * 0.5
	var out: Array = []
	var pts_per := 4
	for k in n:
		var a0 := a + deg_to_rad(-deg * 0.5 + deg * float(k) / float(n))
		var a1 := a + deg_to_rad(-deg * 0.5 + deg * float(k + 1) / float(n))
		var q := PackedVector2Array()
		for i in pts_per + 1:
			var t := float(i) / float(pts_per)
			var ang := lerpf(a0, a1, t)
			q.append(Vector2(cos(ang), sin(ang)) * (half * r1))
		for i in range(pts_per, -1, -1):
			var t2 := float(i) / float(pts_per)
			var ang2 := lerpf(a0, a1, t2)
			q.append(Vector2(cos(ang2), sin(ang2)) * (half * r0))
		out.append(q)
	return out


# 碰撞輪廓：所有形狀都在這裡產生，board 只負責掛上去
static func collider(d: Dictionary, fw: int, fh: int, rot: int) -> Shape2D:
	match String(d.get("shape", "circle")):
		"circle", "badge":
			var c := CircleShape2D.new()
			c.radius = radius_of(d, fw, fh)
			return c
		"rect":
			# 長條板（v4.47）：跟 _draw_bar 同一個尺寸來源（資料尺寸的 bar_half＋bar_r），
			# 做成兩端半圓的膠囊凸多邊形再旋轉，任何角度都和畫出來的桿子一樣長
			var poly2 := ConvexPolygonShape2D.new()
			poly2.points = bar_points(d, Vector2.ZERO, rot)
			return poly2
		"poly", "arc":
			var poly := ConvexPolygonShape2D.new()
			if String(d.get("shape")) == "arc":
				poly.points = (arc_slices(d, rot, 1)[0] as PackedVector2Array)
			else:
				poly.points = poly_points(d, Vector2.ZERO, rot)
			return poly
	return null


# 長條桿的半徑（桿厚）與中心線半長（兩端圓頭的圓心到中心的距離），畫圖與碰撞共用
static func bar_radius(d: Dictionary) -> float:
	return maxf(4.0, minf(float(d.get("bar_r", 11.0)), 19.5))


static func bar_half(d: Dictionary) -> float:
	return float(maxi(int(d.get("w", 1)), int(d.get("h", 1)))) * G.CELL * 0.5 - bar_radius(d)


# 長條桿的膠囊輪廓（中心線沿本體 X 軸，兩端各 6 段半圓）
static func bar_points(d: Dictionary, ctr: Vector2, rot: int) -> PackedVector2Array:
	var half := bar_half(d)
	var rad := bar_radius(d)
	var a := rot_rad(rot)
	var out := PackedVector2Array()
	for k in 7:
		var t := -PI * 0.5 + PI * float(k) / 6.0
		out.append(ctr + (Vector2(half, 0) + Vector2(cos(t), sin(t)) * rad).rotated(a))
	for k in 7:
		var t2 := PI * 0.5 + PI * float(k) / 6.0
		out.append(ctr + (Vector2(-half, 0) + Vector2(cos(t2), sin(t2)) * rad).rotated(a))
	return out


static func has_collider(d: Dictionary) -> bool:
	return String(d.get("shape", "")) in ["circle", "badge", "rect", "poly", "arc", "rotor"]
