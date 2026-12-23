extends RefCounted

# =====================================================================
# 小豬彈珠繪製（v4.42）：所有畫到球的地方都呼叫 draw_pig()
#
# 造型（STORY.md 4.1）：捲成一團的粉紅小豬，正面看——
#   粉紅圓身＋粗墨線外框、橢圓豬鼻（兩個鼻孔點）、頭頂兩片三角耳、右下一小圈捲尾巴。
#   平塗、硬陰影，不用漸層、不用柔光。辨識度靠鼻子和耳朵。
# 球種＝不同專長的小豬：身體一律粉紅，用球種 color 畫配件（頭巾、圍兜、背心、手上道具）區分。
# 只看球種的 eff（資料驅動，不看 id）；基本珠（圓仔）沒有配件。
#
# 座標：at 為球心、r 為球半徑（像素）、rot 為旋轉（鼻子跟著球一起轉）。
# shadow_off 為硬陰影位移，在呼叫端的座標系裡套用、不跟著 rot 轉（球的節點會自己旋轉，
# 所以 BallVisual 要傳反向旋轉後的位移，影子才會固定落在右下）。
# =====================================================================

const C = preload("res://scripts/v4/comic.gd")
const BDB = preload("res://scripts/v4/ball_db.gd")

const PIG := Color("#ff9bb8")        # 身體粉紅
const PIG_DARK := Color("#e8709a")   # 豬鼻、耳內、鼻孔周圍
const WOOD := Color("#c98a4a")       # 鼓棒、火把柄
const GOLD := Color("#ffd23f")
const SHADOW := Color(0.04, 0.03, 0.06, 0.45)

# v4.89：基本珠（圓仔）改用手繪貼圖 art/basic_pig.png（正面豬頭：耳朵、豬鼻、腮紅、奶油肚）
#   貼圖畫布 1600×1502、本體圓直徑 1454px（含墨線），所以畫布寬 = 本體直徑 × 1.10
const BASIC_TEX_PATH := "res://art/basic_pig.png"
const BASIC_TEX_W := 1600.0
const BASIC_TEX_H := 1502.0
const BASIC_BODY_RATIO := 1454.0 / 1600.0
static var _basic_tex: Texture2D = null


static func basic_tex() -> Texture2D:
	if _basic_tex == null and ResourceLoader.exists(BASIC_TEX_PATH):
		_basic_tex = load(BASIC_TEX_PATH)
	return _basic_tex


# 線寬隨半徑縮放：小圖示也保持粗框，但不會把五官吃掉
static func line_w(r: float) -> float:
	return clampf(r * 0.13, 2.0, 4.0)


static func draw_pig(ci: CanvasItem, at: Vector2, r: float, bid: String = "basic", rot: float = 0.0,
		shadow: bool = true, shadow_off: Vector2 = Vector2.INF,
		squash: Vector2 = Vector2.ONE) -> void:
	var w := line_w(r)
	if shadow:
		var so := shadow_off
		if so == Vector2.INF:
			so = Vector2.ONE * maxf(3.0, r * 0.24)
		# 影子跟著擠壓（跳動時用橢圓影比較有重量感）
		ci.draw_set_transform(at + so, 0.0, squash)
		ci.draw_circle(Vector2.ZERO, r + w, SHADOW)
	ci.draw_set_transform(at, rot, squash)
	var tex := basic_tex() if bid == "basic" else null
	if tex != null:
		# 手繪貼圖：整顆頭一個圖層，沒有程序配件
		var tw := r * 2.0 / BASIC_BODY_RATIO
		var th := tw * (BASIC_TEX_H / BASIC_TEX_W)
		ci.draw_texture_rect(tex, Rect2(-tw * 0.5, -th * 0.5, tw, th), false, Color(1, 1, 1, 1))
		ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		return
	var eff := BDB.eff(bid)
	var tint := BDB.tint(bid)
	_accessory_back(ci, eff, r, w, tint)
	_tail(ci, r, w)
	_ears(ci, r, w)
	C.disc(ci, Vector2.ZERO, r, PIG, w)
	_accessory_body(ci, eff, r, w, tint)
	_face(ci, r, w)
	_accessory_front(ci, eff, r, w, tint)
	ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


# 不帶配件、不帶影子的小豬（八胞胎的兄弟用）；呼叫端已設好 transform
static func _mini_pig(ci: CanvasItem, at: Vector2, r: float) -> void:
	var w := maxf(1.5, line_w(r) * 0.8)
	for s: float in [-1.0, 1.0]:
		var tri := _ear_tri(r, s, 1.0)
		for i in tri.size():
			tri[i] += at
		C.poly(ci, tri, PIG, w)
	C.disc(ci, at, r, PIG, w)
	C.poly(ci, _ell(at + Vector2(0, r * 0.15), r * 0.46, r * 0.32), PIG_DARK, w * 0.8)
	ci.draw_circle(at + Vector2(-r * 0.16, r * 0.15), maxf(1.0, r * 0.09), C.INK)
	ci.draw_circle(at + Vector2(r * 0.16, r * 0.15), maxf(1.0, r * 0.09), C.INK)


# ---------------------------------------------------------------------
# 本體
# ---------------------------------------------------------------------
static func _ear_tri(r: float, side: float, k: float) -> PackedVector2Array:
	# 以「正上方」為 0 的角度：耳朵在 ±38°，底邊埋在身體裡，尖端伸出圓外
	var a := deg_to_rad(38.0) * side
	var spread := deg_to_rad(24.0)
	return PackedVector2Array([
		_polar(a - spread, r * 0.78),
		_polar(a + spread * 0.35, r * 1.42 * k),
		_polar(a + spread, r * 0.78),
	])


static func _ears(ci: CanvasItem, r: float, w: float) -> void:
	for s: float in [-1.0, 1.0]:
		C.poly(ci, _ear_tri(r, s, 1.0), PIG, w)
		# 耳內：尖端一小塊深粉紅（只露出圓外那段）
		var a := deg_to_rad(38.0) * s
		var spread := deg_to_rad(24.0)
		var inner := PackedVector2Array([
			_polar(a - spread * 0.45, r * 1.0),
			_polar(a + spread * 0.32, r * 1.27),
			_polar(a + spread * 0.62, r * 1.0),
		])
		ci.draw_colored_polygon(inner, PIG_DARK)


static func _tail(ci: CanvasItem, r: float, w: float) -> void:
	# 右下伸出的一小圈捲尾巴（墨線粗、粉紅細，疊兩層）
	# 從身體邊緣伸出一小段，再捲一圈（螺旋往內收）
	var root := _polar(deg_to_rad(128.0), r * 0.9)
	var base := _polar(deg_to_rad(128.0), r * 1.22)
	var cr := r * 0.2
	var pts := PackedVector2Array([root])
	for i in 15:
		var t := float(i) / 14.0
		var a := deg_to_rad(128.0) + PI + t * TAU * 0.9
		pts.append(base + Vector2(sin(a), -cos(a)) * cr * (1.0 - t * 0.45))
	var tw := maxf(2.0, r * 0.1)
	ci.draw_polyline(pts, C.INK, tw + w * 1.5)
	ci.draw_polyline(pts, PIG, tw)


static func _face(ci: CanvasItem, r: float, w: float) -> void:
	# 眼睛：兩個小墨點
	var er := maxf(1.4, r * 0.075)
	ci.draw_circle(Vector2(-r * 0.36, -r * 0.2), er, C.INK)
	ci.draw_circle(Vector2(r * 0.36, -r * 0.2), er, C.INK)
	# 橢圓豬鼻＋兩個鼻孔
	var sc := Vector2(0, r * 0.18)
	C.poly(ci, _ell(sc, r * 0.42, r * 0.29), PIG_DARK, w)
	var nr := maxf(1.4, r * 0.085)
	ci.draw_circle(sc + Vector2(-r * 0.15, 0), nr, C.INK)
	ci.draw_circle(sc + Vector2(r * 0.15, 0), nr, C.INK)


# ---------------------------------------------------------------------
# 配件（依 eff 分派）：back＝畫在身體後面、body＝身上服裝（鼻子下層）、front＝最上層道具
# ---------------------------------------------------------------------
static func _accessory_back(ci: CanvasItem, eff: String, r: float, w: float, tint: Color) -> void:
	match eff:
		"spider":
			# 繩索小豬：右上甩出一圈繩套，連回身體
			var lc := _polar(deg_to_rad(52.0), r * 1.32)
			_stroke(ci, _polar(deg_to_rad(70.0), r * 0.8), lc + Vector2(-r * 0.12, r * 0.22), tint, r * 0.14, w)
			ci.draw_arc(lc, r * 0.33, 0.0, TAU, 20, C.INK, r * 0.14 + w * 2.0)
			ci.draw_arc(lc, r * 0.33, 0.0, TAU, 20, tint, r * 0.14)
		"ember":
			# 火把小豬：右手舉夜市火把（柄在身後，火焰在右上）
			_stroke(ci, Vector2(r * 0.7, r * 0.5), Vector2(r * 1.12, -r * 0.45), WOOD, r * 0.14, w)
			var fc := Vector2(r * 1.16, -r * 0.72)
			var flame := PackedVector2Array([
				fc + Vector2(0, -r * 0.5), fc + Vector2(r * 0.22, -r * 0.12), fc + Vector2(r * 0.26, r * 0.1),
				fc + Vector2(0, r * 0.26), fc + Vector2(-r * 0.26, r * 0.1), fc + Vector2(-r * 0.22, -r * 0.12),
			])
			C.poly(ci, flame, tint, w)
			var inner := PackedVector2Array([
				fc + Vector2(0, -r * 0.2), fc + Vector2(r * 0.11, r * 0.06), fc + Vector2(0, r * 0.16),
				fc + Vector2(-r * 0.11, r * 0.06),
			])
			ci.draw_colored_polygon(inner, GOLD)
		"hive":
			# 八胞胎：左下擠出一個小兄弟
			_mini_pig(ci, Vector2(-r * 0.98, r * 0.72), r * 0.42)
		"lucky":
			# 四葉草小豬：頭頂兩耳中間插一株四葉草
			var cc := Vector2(0, -r * 1.12)
			_stroke(ci, Vector2(0, -r * 0.8), cc, Color("#5fae3c"), r * 0.08, w * 0.7)
			for i in 4:
				var a := float(i) * TAU / 4.0 + PI * 0.25
				C.disc(ci, cc + Vector2(cos(a), sin(a)) * r * 0.2, r * 0.19, tint, w * 0.8)
			ci.draw_circle(cc, r * 0.07, Color("#5fae3c"))


static func _accessory_body(ci: CanvasItem, eff: String, r: float, w: float, tint: Color) -> void:
	match eff:
		"bag":
			# 撲滿小豬：額頭一道投幣孔＋紅色圍兜（中間一枚金幣）
			_bib(ci, r, w, tint, 0.5)
			C.disc(ci, Vector2(0, r * 0.74), r * 0.13, GOLD, w * 0.7)
			_stroke(ci, Vector2(-r * 0.22, -r * 0.58), Vector2(r * 0.22, -r * 0.58), C.INK, r * 0.1, 0.0)
		"blade":
			# 鉗子小豬：額頭綁淺藍頭巾，右側飄兩條巾尾
			var band := _band(r, -0.62, -0.38)
			C.poly(ci, band, tint, w)
			var k := _polar(deg_to_rad(68.0), r * 0.98)
			C.poly(ci, PackedVector2Array([k, k + Vector2(r * 0.5, -r * 0.18), k + Vector2(r * 0.42, r * 0.06)]), tint, w * 0.8)
			C.poly(ci, PackedVector2Array([k, k + Vector2(r * 0.42, r * 0.3), k + Vector2(r * 0.22, r * 0.36)]), tint, w * 0.8)
		"spider":
			# 繩索小豬：斜背一圈繩子
			_stroke(ci, _polar(deg_to_rad(-45.0), r * 0.96), _polar(deg_to_rad(135.0), r * 0.96), tint, r * 0.2, w)
		"hive":
			# 八胞胎：橘色圍兜，上面一個「8」（兩個墨圈）
			_bib(ci, r, w, tint, 0.46)
			var c8 := Vector2(0, r * 0.7)
			ci.draw_arc(c8 + Vector2(0, -r * 0.09), r * 0.09, 0.0, TAU, 12, C.INK, maxf(1.5, w * 0.7))
			ci.draw_arc(c8 + Vector2(0, r * 0.1), r * 0.11, 0.0, TAU, 12, C.INK, maxf(1.5, w * 0.7))
		"coin":
			# 口袋小豬：左右兩片黃背心，左邊口袋露出一枚代幣
			for s: float in [-1.0, 1.0]:
				C.poly(ci, _vest(r, s), tint, w)
			C.disc(ci, Vector2(-r * 0.62, r * 0.36), r * 0.17, GOLD, w * 0.7)
			ci.draw_rect(Rect2(Vector2(-r * 0.86, r * 0.42), Vector2(r * 0.48, r * 0.3)), tint.darkened(0.18))
			ci.draw_rect(Rect2(Vector2(-r * 0.86, r * 0.42), Vector2(r * 0.48, r * 0.3)), C.INK, false, w * 0.7)
		"fuse":
			# 鞭炮小豬：肚子綁一排三支紅鞭炮
			for i in 3:
				var x := (float(i) - 1.0) * r * 0.36
				var rc := Rect2(Vector2(x - r * 0.13, r * 0.48), Vector2(r * 0.26, r * 0.42))
				ci.draw_rect(rc, tint)
				ci.draw_rect(Rect2(rc.position + Vector2(0, rc.size.y * 0.4), Vector2(rc.size.x, rc.size.y * 0.18)), GOLD)
				ci.draw_rect(rc, C.INK, false, w * 0.75)
		"beat":
			# 鼓手小豬：肚子掛一面小鼓
			var dr := Rect2(Vector2(-r * 0.46, r * 0.5), Vector2(r * 0.92, r * 0.42))
			ci.draw_rect(dr, tint)
			var zz := PackedVector2Array()
			for i in 5:
				zz.append(Vector2(dr.position.x + dr.size.x * float(i) / 4.0,
					dr.position.y + (dr.size.y * 0.25 if i % 2 == 0 else dr.size.y * 0.8)))
			ci.draw_polyline(zz, C.INK, maxf(1.5, w * 0.6))
			ci.draw_rect(dr, C.INK, false, w * 0.8)
			C.poly(ci, _ell(Vector2(0, dr.position.y), r * 0.46, r * 0.11), C.CREAM, w * 0.8)


static func _accessory_front(ci: CanvasItem, eff: String, r: float, w: float, tint: Color) -> void:
	match eff:
		"confetti":
			# 啦啦隊小豬：兩手各一顆彩球（黃＋桃紅），爆炸星形
			C.poly(ci, C.burst(Vector2(-r * 0.95, r * 0.5), r * 0.42, 8, 0.62), GOLD, w * 0.8)
			C.poly(ci, C.burst(Vector2(r * 0.95, r * 0.5), r * 0.42, 8, 0.62), tint, w * 0.8)
		"blade":
			# 鉗子小豬：嘴邊叼一把銀色老虎鉗（往右伸出）
			var j := Vector2(r * 0.42, r * 0.22)
			_stroke(ci, j, Vector2(r * 1.32, r * 0.02), C.SILVER, r * 0.12, w * 0.8)
			_stroke(ci, j, Vector2(r * 1.32, r * 0.44), C.SILVER, r * 0.12, w * 0.8)
			ci.draw_circle(j, r * 0.1, C.INK)
		"mult":
			# 大聲公小豬：左邊舉一支擴音器（窄口朝豬鼻、喇叭口朝外）
			var mp := PackedVector2Array([
				Vector2(-r * 0.4, r * 0.08), Vector2(-r * 1.38, -r * 0.3),
				Vector2(-r * 1.38, r * 0.66), Vector2(-r * 0.4, r * 0.3),
			])
			C.poly(ci, mp, tint, w)
			_stroke(ci, Vector2(-r * 0.92, -r * 0.1), Vector2(-r * 0.92, r * 0.46), C.RED, r * 0.1, 0.0)
		"beat":
			# 鼓棒：兩支木棒從兩側斜向鼓面
			for s: float in [-1.0, 1.0]:
				_stroke(ci, Vector2(s * r * 1.3, r * 0.08), Vector2(s * r * 0.5, r * 0.5), WOOD, r * 0.1, w * 0.7)
				C.disc(ci, Vector2(s * r * 0.5, r * 0.5), r * 0.08, WOOD, w * 0.6)
		"fuse":
			# 引線＋火花：從中間那支往右上捲出去
			var f0 := Vector2(0, r * 0.48)
			ci.draw_polyline(PackedVector2Array([f0, Vector2(r * 0.4, r * 0.3), Vector2(r * 0.86, r * 0.42),
				Vector2(r * 1.16, r * 0.14)]), C.INK, maxf(1.5, w * 0.7))
			C.poly(ci, C.burst(Vector2(r * 1.2, r * 0.08), r * 0.26, 6, 0.45), GOLD, w * 0.6)


# ---------------------------------------------------------------------
# 形狀工具
# ---------------------------------------------------------------------
# 以「正上方＝0、順時針為正」的角度取圓上一點
static func _polar(a: float, rr: float) -> Vector2:
	return Vector2(sin(a), -cos(a)) * rr


static func _ell(c: Vector2, rx: float, ry: float, n: int = 18) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in n:
		var a := float(i) * TAU / float(n)
		pts.append(c + Vector2(cos(a) * rx, sin(a) * ry))
	return pts


# 帶墨線外框的粗線（兩端補圓頭）；w=0 就只畫一層顏色
static func _stroke(ci: CanvasItem, a: Vector2, b: Vector2, col: Color, width: float, w: float) -> void:
	if w > 0.0:
		ci.draw_line(a, b, C.INK, width + w * 2.0)
		ci.draw_circle(a, width * 0.5 + w, C.INK)
		ci.draw_circle(b, width * 0.5 + w, C.INK)
	ci.draw_line(a, b, col, width)
	ci.draw_circle(a, width * 0.5, col)
	ci.draw_circle(b, width * 0.5, col)


# 圓內的水平帶（y0～y1 以 r 為單位），左右貼齊圓周
static func _band(r: float, y0: float, y1: float) -> PackedVector2Array:
	var pts := PackedVector2Array()
	var n := 6
	for i in n + 1:
		var y := lerpf(y0, y1, float(i) / float(n)) * r
		pts.append(Vector2(-sqrt(maxf(0.0, r * r - y * y)) * 0.97, y))
	for i in n + 1:
		var y := lerpf(y1, y0, float(i) / float(n)) * r
		pts.append(Vector2(sqrt(maxf(0.0, r * r - y * y)) * 0.97, y))
	return pts


# 圍兜：圓的下緣（y ≥ top·r）切出的弓形
static func _bib(ci: CanvasItem, r: float, w: float, tint: Color, top: float) -> void:
	var pts := PackedVector2Array()
	var a0 := asin(clampf(top, -1.0, 1.0))
	var n := 12
	for i in n + 1:
		var a := lerpf(a0, PI - a0, float(i) / float(n))
		pts.append(Vector2(cos(a), sin(a)) * r * 0.97)
	C.poly(ci, pts, tint, w)


# 背心：左（s=-1）或右（s=1）一片，從肩到下緣沿著圓周，內緣斜切到肚子
static func _vest(r: float, s: float) -> PackedVector2Array:
	var pts := PackedVector2Array()
	var n := 8
	for i in n + 1:
		# 從側邊（-20°）沿圓周往下到靠近正下方（75°）
		var a := deg_to_rad(lerpf(-20.0, 75.0, float(i) / float(n)))
		pts.append(Vector2(cos(a) * s, sin(a)) * r * 0.97)
	pts.append(Vector2(s * r * 0.18, r * 0.55))
	pts.append(Vector2(s * r * 0.55, -r * 0.1))
	return pts
