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
#   rot    旋轉角度（0..355，5 度為一格）
#
# 新的「三角板」「弧形板」只要在 part_db 加一筆（shape=poly／arc），
# 碰撞體、外框、繪製輪廓都由此產生，不需要改 board 或繪圖程式。
# =====================================================================

const G = preload("res://scripts/v4/geom.gd")

# 預設多邊形（沒填 poly 時用）：直角三角形與等腰三角形
const POLY_TRI := [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1)]
const POLY_ISO := [Vector2(0, -1), Vector2(1, 1), Vector2(-1, 1)]


# 佔用格數＝外框：實際形狀（自由角度，5 度一格；跟碰撞體、繪圖同一份頂點）轉好之後的上下左右邊界，對齊格線。
# 舊版是拿整塊 w×h 矩形去轉，三角形、弧形轉了會多出好幾列空白，長條 0 度時又比桿子短。
static func foot(d: Dictionary, rot: int) -> Vector2i:
	return box(d, rot).size


# 形狀中心在外框裡的位置（從外框左上角算起，單位是格）。
# 三角形、弧形的形狀中心不在外框正中間，所以由外框換算中心一律用這個，不要用外框的一半。
static func pivot(d: Dictionary, rot: int) -> Vector2:
	return box(d, rot).pivot


# 外框：{"size": Vector2i 格數, "pivot": Vector2 形狀中心}，每一側的空白都不到一格。
# 形狀中心對齊格線或格子正中央，挑外框比較小的那種；一樣大就沿用 w×h 矩形的奇偶。
# 結果只跟形狀與角度有關，會快取，呼叫端不要改它。
const BOX_TOL := 1.0   # 超出格線不到這麼多像素不算佔到下一格（跟 OVERLAP_TOL 同一個容差）
static var _boxes: Dictionary = {}


static func box(d: Dictionary, rot: int) -> Dictionary:
	var shape := String(d.get("shape", ""))
	var w := maxi(1, int(d.get("w", 1)))
	var h := maxi(1, int(d.get("h", 1)))
	var a := posmod(rot, 360)
	var key := [shape, w, h, a, d.get("r"), d.get("bar_r"), d.get("poly"), d.get("tri"), d.get("arc"), d.get("blades")]
	if _boxes.has(key):
		return _boxes[key]
	# 整塊 w×h 轉好的邊界框：場地型的作用範圍就是它
	var half := Vector2(float(w), float(h)) * 0.5
	var co := absf(cos(rot_rad(a)))
	var si := absf(sin(rot_rad(a)))
	var full := Vector2(half.x * co + half.y * si, half.x * si + half.y * co)
	var fs := Vector2i(maxi(1, int(ceil(full.x * 2.0 - 0.02))), maxi(1, int(ceil(full.y * 2.0 - 0.02))))
	var out := {"size": fs, "pivot": Vector2(fs) * 0.5}
	if shape in ["circle", "badge"]:
		# 圓形轉了也不變，圓心在正中間。至少是資料尺寸；圓（畫出來的 r 與碰撞半徑取大的）
		# 比資料尺寸還大時（犰狳），佔格四邊各加一格直到包得住：圓心跟沒放大的圓形一樣落在格線交點，
		# 不會停在半格的位置，跟牆或別的圓形之間多出卡小豬的窄縫
		var need := int(ceil((maxf(float(d.get("r", 0.0)), radius_of(d)) - BOX_TOL) * 2.0 / G.CELL))
		var fr := Vector2i(w, h)
		while mini(fr.x, fr.y) < need:
			fr += Vector2i(2, 2)
		out = {"size": fr, "pivot": Vector2(fr) * 0.5}
	elif shape in ["rect", "poly", "arc", "rotor"]:
		var lo := Vector2.INF
		var hi := -Vector2.INF
		if shape == "rotor":
			# 葉片會一直轉：看掃過的圓，但不超過整塊 w×h 轉好的框（細長的蜂鳥維持長條框）
			var r := rotor_height(d) * 0.5 / G.CELL
			hi = full.min(Vector2(r, r))
			lo = -hi
		else:
			for q in collider_polys(d, w, h, a):
				for v in q:
					lo = lo.min((v as Vector2) / G.CELL)
					hi = hi.max((v as Vector2) / G.CELL)
		var x := _snap_axis(lo.x, hi.x, fs.x % 2 == 1)
		var y := _snap_axis(lo.y, hi.y, fs.y % 2 == 1)
		out = {"size": Vector2i(x.x, y.x), "pivot": Vector2(float(x.y), float(y.y)) * 0.5}
	_boxes[key] = out
	return out


# 一個軸的外框：lo／hi 是形狀相對中心的範圍（格）。回傳 (格數, 中心位置 × 2)
static func _snap_axis(lo: float, hi: float, odd: bool) -> Vector2i:
	var best := Vector2i.ZERO
	for shift in ([0.5, 0.0] if odd else [0.0, 0.5]):
		var c0 := int(floor(lo + shift + BOX_TOL / G.CELL))
		var c1 := int(ceil(hi + shift - BOX_TOL / G.CELL))
		# 比大小時不到一個設計格（GS）就當一個設計格，細長條平放時才不會被塞進單獨一列小格
		if best.x == 0 or maxi(c1 - c0, G.GS) < maxi(best.x, G.GS):
			best = Vector2i(c1 - c0, int(round((shift - float(c0)) * 2.0)))
	return best


# 零件在盤面上的矩形（以格為單位）
static func rect_at(cx: int, cy: int, fw: int, fh: int) -> Rect2:
	return G.cell_rect(cx, cy, fw, fh)


# v4.77：斜擺佔格＝「實際輪廓覆蓋的格子」。
# 回傳相對邊界框左上角 (cx, cy) 的格子偏移陣列；回傳空陣列表示沿用整個邊界框（0 度、洞口、場地型）。
# 判斷方式：每格中心轉回未旋轉座標後，看有沒有落在真正的形狀裡（多邊形用射線法）。
# 長條（rect）很細，常常蓋不到格子中心，改看「桿子蓋住這格多少面積」（見 _bar_mask）；90 度的倍數沿用整個邊界框。
# 回傳的陣列可能是快取，呼叫端不要改它。
static func cell_mask(d: Dictionary, rot: int) -> Array:
	var f := foot(d, rot)
	var shape := String(d.get("shape", ""))
	if shape in ["zone", "field", "rotor", "arc"] or int(rot) % 360 == 0:
		return []
	if shape in ["circle", "badge"] and f != Vector2i(int(d.get("w", 1)), int(d.get("h", 1))):
		return []   # 為了包住圓而放大過的佔格：任何角度都佔整個外框
	if shape == "rect":
		return [] if int(rot) % 90 == 0 else _bar_mask(d, rot, f)
	var out: Array = []
	var a := -rot_rad(rot)
	var piv := pivot(d, rot)
	for y in f.y:
		for x in f.x:
			var u := (Vector2(float(x) + 0.5, float(y) + 0.5) - piv).rotated(a)
			if _inside_local(d, u):
				out.append(Vector2i(x, y))
	return out


# 斜擺長條的佔格：跟碰撞體同一個輪廓（bar_points），蓋住一格 BAR_COVER 以上的面積才算佔用。
# 盤面每次檢查、每次佔格都會問，結果只跟尺寸與角度有關，所以快取起來。
const BAR_COVER := 0.10
static var _bar_masks: Dictionary = {}


static func _bar_mask(d: Dictionary, rot: int, f: Vector2i) -> Array:
	var key := Vector3(float(maxi(int(d.get("w", 1)), int(d.get("h", 1)))), bar_radius(d), float(posmod(rot, 180)))
	if _bar_masks.has(key):
		return _bar_masks[key]
	var bar := bar_points(d, pivot(d, rot) * G.CELL, posmod(rot, 180))
	var out: Array = []
	for y in f.y:
		for x in f.x:
			var o := Vector2(float(x), float(y)) * G.CELL
			var sq := PackedVector2Array([o, o + Vector2(G.CELL, 0), o + Vector2(G.CELL, G.CELL), o + Vector2(0, G.CELL)])
			var cover := 0.0
			for q in Geometry2D.intersect_polygons(sq, bar):
				cover += _poly_area(q)
			if cover >= BAR_COVER * G.CELL * G.CELL:
				out.append(Vector2i(x, y))
	_bar_masks[key] = out
	return out


static func _poly_area(pts: PackedVector2Array) -> float:
	var s := 0.0
	for i in pts.size():
		s += pts[i].cross(pts[(i + 1) % pts.size()])
	return absf(s) * 0.5


# 未旋轉座標（以形狀中心為原點、單位是格）裡，這個點在不在形狀內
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


# 圓形碰撞半徑（依資料尺寸 w×h 夾住）。佔格可能為了包住圓而比資料尺寸大，
# 所以不看傳進來的佔格（_fw／_fh），不然佔格一放大半徑也會跟著變大
static func radius_of(d: Dictionary, _fw: int = 0, _fh: int = 0) -> float:
	var r := float(d.get("r", 0.0))
	var lim := float(mini(maxi(1, int(d.get("w", 1))), maxi(1, int(d.get("h", 1))))) * G.CELL * 0.5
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
static func bar_points(d: Dictionary, ctr: Vector2, rot: int, mul: float = 1.0) -> PackedVector2Array:
	return _capsule(bar_half(d) * maxf(mul, 0.2), bar_radius(d), ctr, rot_rad(rot))


static func _capsule(half: float, rad: float, ctr: Vector2, a: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	for k in 7:
		var t := -PI * 0.5 + PI * float(k) / 6.0
		out.append(ctr + (Vector2(half, 0) + Vector2(cos(t), sin(t)) * rad).rotated(a))
	for k in 7:
		var t2 := PI * 0.5 + PI * float(k) / 6.0
		out.append(ctr + (Vector2(-half, 0) + Vector2(cos(t2), sin(t2)) * rad).rotated(a))
	return out


# 旋轉件（葉片）：膠囊半徑，以及兩端圓心到中心的距離；board 生碰撞體與下面的重疊檢查共用
static func rotor_radius(d: Dictionary) -> float:
	return minf(float(d.get("bar_r", 9.0)), 19.5)


static func rotor_height(d: Dictionary) -> float:
	var long_cells := maxi(int(d["w"]), int(d["h"]))
	return maxf(2.0 * rotor_radius(d) + 4.0, float(long_cells - 1) * G.CELL + G.CELL * 0.72)


# ---------- 斜放長條與多邊形的碰撞體重疊檢查 ----------
# 格子只能粗略描述斜的桿子（桿端會伸出佔格、別的形狀也會超出自己的格子一點），
# 只看格子會放出互相插進去的組合（多邊形只登記中心被蓋到的格子，也一樣）。所以有一方是斜放長條或多邊形時，再比一次真正的碰撞體，
# 重疊深度超過 OVERLAP_TOL 像素就算擋住。
const OVERLAP_TOL := 1.0


static func tilted_bar(d: Dictionary, rot: int) -> bool:
	return String(d.get("shape", "")) in ["rect", "poly"] and int(rot) % 90 != 0


# 碰撞體的凸多邊形清單（以零件中心為原點）；旋轉件用擺上去時的葉片角度
static func collider_polys(d: Dictionary, fw: int, fh: int, rot: int) -> Array:
	match String(d.get("shape", "")):
		"circle", "badge":
			var r := radius_of(d, fw, fh)
			var ring := PackedVector2Array()
			for k in 24:
				ring.append(Vector2.from_angle(TAU * float(k) / 24.0) * r)
			return [ring]
		"rect":
			return [bar_points(d, Vector2.ZERO, rot)]
		"poly":
			return [_hull(poly_points(d, Vector2.ZERO, rot))]
		"arc":
			return arc_slices(d, rot, 4).map(func(q): return _hull(q))
		"rotor":
			var out: Array = []
			var rad := rotor_radius(d)
			var half := rotor_height(d) * 0.5 - rad
			var blades := int(d.get("blades", 1))
			for k in blades:
				out.append(_capsule(half, rad, Vector2.ZERO, rot_rad(rot) + PI * float(k) / float(blades)))
			return out
	return []


static func _hull(pts: PackedVector2Array) -> PackedVector2Array:
	return Geometry2D.convex_hull(pts)


# 兩組凸多邊形的最大重疊深度（像素，分離軸法）；off 是 b 的中心相對 a 的中心
static func overlap_depth(a: Array, b: Array, off: Vector2) -> float:
	var deep := 0.0
	for pa in a:
		for pb in b:
			deep = maxf(deep, _sat_depth(pa, pb, off))
	return deep


# v6.6：兩組凸多邊形（Array of PackedVector2Array）的最小平移向量（把 b 推離 a）；
# 沒重疊回傳 Vector2.ZERO。off 是 b 的中心相對 a 的中心。分離軸法逐軸算重疊，
# 取重疊最少的那條軸，方向依兩個中心的相對位置決定（b 往離 a 的那一側推），
# 用來做「貼邊滑移」的解算。多邊形對多邊形時取重疊最深的那一組。
static func sep_push(a: Array, b: Array, off: Vector2) -> Vector2:
	var best := Vector2.ZERO
	var deep := 0.0
	for pa in a:
		for pb in b:
			var s := _poly_sep(pa as PackedVector2Array, pb as PackedVector2Array, off)
			var m := s.length()
			if m > deep:
				deep = m
				best = s
	return best


static func _poly_sep(a: PackedVector2Array, b: PackedVector2Array, off: Vector2) -> Vector2:
	var best := INF
	var axis_best := Vector2.ZERO
	for src in [a, b]:
		var n: int = (src as PackedVector2Array).size()
		for i in n:
			var p0: Vector2 = (src as PackedVector2Array)[i]
			var p1: Vector2 = (src as PackedVector2Array)[(i + 1) % n]
			var e := p1 - p0
			if e.length_squared() < 0.000001:
				continue
			var ax := e.orthogonal().normalized()
			var a0 := INF
			var a1 := -INF
			for q in a:
				a0 = minf(a0, q.dot(ax))
				a1 = maxf(a1, q.dot(ax))
			var b0 := INF
			var b1 := -INF
			for q in b:
				b0 = minf(b0, (q + off).dot(ax))
				b1 = maxf(b1, (q + off).dot(ax))
			var ov := minf(a1, b1) - maxf(a0, b0)
			if ov <= 0.0:
				return Vector2.ZERO
			if ov < best:
				best = ov
				axis_best = ax * (1.0 if (b0 + b1) * 0.5 >= (a0 + a1) * 0.5 else -1.0)
	return axis_best * best


static func _sat_depth(a: PackedVector2Array, b: PackedVector2Array, off: Vector2) -> float:
	var best := INF
	for src in [a, b]:
		var n: int = src.size()
		for i in n:
			var e: Vector2 = src[(i + 1) % n] - src[i]
			if e.length_squared() < 0.000001:
				continue
			var ax := e.orthogonal().normalized()
			var a0 := INF
			var a1 := -INF
			for q in a:
				a0 = minf(a0, q.dot(ax))
				a1 = maxf(a1, q.dot(ax))
			var b0 := INF
			var b1 := -INF
			for q in b:
				b0 = minf(b0, (q + off).dot(ax))
				b1 = maxf(b1, (q + off).dot(ax))
			best = minf(best, minf(a1, b1) - maxf(a0, b0))
			if best <= 0.0:
				return 0.0
	return best


static func has_collider(d: Dictionary) -> bool:
	return String(d.get("shape", "")) in ["circle", "badge", "rect", "poly", "arc", "rotor"]
