extends RefCounted

# =====================================================================
# HazardArt：園方設施的程序化繪圖（v4.59）
#
# 園方紅 #e8273a＋黃黑警示斜紋＋粗墨框、硬邊陰影；方正、機械感、沒有臉，一眼和動物分開。
# 不用冷光青（青色只給可以操作的東西）。依資料的 eff 選畫法，尺寸一律讀 DB.def／PartGeom，跟碰撞同一個來源。
# =====================================================================

const COMIC = preload("res://scripts/v4/comic.gd")
const PG = preload("res://scripts/v4/part_geom.gd")
const G = preload("res://scripts/v4/geom.gd")

const RED := Color("#e8273a")
const RED_DK := Color("#a3182b")
const YEL := Color("#ffd23f")
const INK := Color("#17142b")
const CREAM := Color("#fff4dc")
const STEEL := Color("#4d4a5c")
const SHADOW := Color(0.06, 0.05, 0.08, 0.42)


# 盤面上的一個設施（board 零件）
static func draw(ci: CanvasItem, board, p: Dictionary, d: Dictionary, t: float, font: Font) -> void:
	match String(d["eff"]):
		"drain":
			_fence(ci, board, p, d)
		"damp":
			_pad(ci, board, p, d)
		"watch":
			_camera(ci, board, p, d, t)
		"glue":
			_glue(ci, board, p, d, font)
		"fan":
			_fan(ci, board, p, d, t)


# 軸對齊矩形 r 裡鋪黃黑斜紋（呼叫端先 set_transform 就能畫在旋轉的本體上）
static func stripes(ci: CanvasItem, r: Rect2, w: float = 7.0, a: Color = YEL, b: Color = INK) -> void:
	ci.draw_rect(r, a, true)
	var rp := PackedVector2Array([r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)])
	var h := r.size.y
	var x := r.position.x - h
	while x < r.end.x:
		var band := PackedVector2Array([Vector2(x, r.end.y), Vector2(x + w, r.end.y),
			Vector2(x + w + h, r.position.y), Vector2(x + h, r.position.y)])
		for poly in Geometry2D.intersect_polygons(band, rp):
			if (poly as PackedVector2Array).size() >= 3:
				ci.draw_colored_polygon(poly, b)
		x += w * 2.0


# 耐久：本體下方一排小方塊（方的，跟鐵樁的圓點分開）
static func hp_pips(ci: CanvasItem, at: Vector2, p: Dictionary) -> void:
	if not p.has("hp"):
		return
	var hmax := maxi(1, int(p.get("hp_max", 1)))
	var hp := int(p["hp"])
	for k in hmax:
		var c := at + Vector2((float(k) - float(hmax - 1) * 0.5) * 8.0, 0.0)
		ci.draw_rect(Rect2(c - Vector2(3.2, 3.2), Vector2(6.4, 6.4)), INK, true)
		if k < hp:
			ci.draw_rect(Rect2(c - Vector2(2.0, 2.0), Vector2(4.0, 4.0)), YEL, true)


# 方頭螺絲
static func _bolt(ci: CanvasItem, c: Vector2, s: float) -> void:
	ci.draw_rect(Rect2(c - Vector2(s, s), Vector2(s, s) * 2.0), INK, true)
	ci.draw_rect(Rect2(c - Vector2(s, s) * 0.5, Vector2(s, s)), CREAM, true)


# ---------- 電擊柵欄：兩根紅色方柱＋中間黃黑警示帶＋閃電 ----------
static func _fence(ci: CanvasItem, board, p: Dictionary, d: Dictionary) -> void:
	var ctr: Vector2 = board.center_of(p)
	var a := PG.rot_rad(int(p["rot"]))
	var half := PG.bar_half(d)
	var rad := PG.bar_radius(d)
	var body := Rect2(-half - rad, -rad, 2.0 * (half + rad), 2.0 * rad)
	ci.draw_set_transform(ctr + Vector2(6, 6), a)
	ci.draw_rect(body.grow(3.0), SHADOW, true)
	ci.draw_set_transform(ctr, a)
	ci.draw_rect(body.grow(3.5), INK, true)
	# 中段：上下兩條電線夾著警示斜紋
	var mid := Rect2(-half + rad * 0.6, -rad * 0.62, 2.0 * half - rad * 1.2, rad * 1.24)
	stripes(ci, mid, 6.0)
	ci.draw_line(Vector2(mid.position.x, -rad * 0.80), Vector2(mid.end.x, -rad * 0.80), STEEL, 2.0)
	ci.draw_line(Vector2(mid.position.x, rad * 0.80), Vector2(mid.end.x, rad * 0.80), STEEL, 2.0)
	# 兩端方柱
	for sx in [-1.0, 1.0]:
		var post := Rect2(Vector2(sx * (half + rad) - (rad * 1.5 if sx > 0 else 0.0), -rad - 2.0), Vector2(rad * 1.5, 2.0 * rad + 4.0))
		ci.draw_rect(post.grow(1.5), INK, true)
		ci.draw_rect(post, RED, true)
		_bolt(ci, post.get_center(), 2.6)
	# 中央閃電（奶油底墨框）
	var k := rad / 9.0
	var bolt := PackedVector2Array()
	for q in [Vector2(-1, -9), Vector2(5, -9), Vector2(1, -1), Vector2(5, -1), Vector2(-3, 9), Vector2(0, 1), Vector2(-4, 1)]:
		bolt.append((q as Vector2) * k)
	ci.draw_colored_polygon(bolt, CREAM)
	var ol := bolt.duplicate()
	ol.append(bolt[0])
	ci.draw_polyline(ol, INK, 2.0)
	ci.draw_set_transform(Vector2.ZERO)
	hp_pips(ci, ctr + Vector2(0, maxf(rad, absf(sin(a)) * half) + 9.0), p)


# ---------- 吸震墊：暗紅軟墊＋直條紋路，兩端一小段警示紋 ----------
static func _pad(ci: CanvasItem, board, p: Dictionary, d: Dictionary) -> void:
	var ctr: Vector2 = board.center_of(p)
	var a := PG.rot_rad(int(p["rot"]))
	var half := PG.bar_half(d)
	var rad := PG.bar_radius(d)
	var body := Rect2(-half - rad, -rad, 2.0 * (half + rad), 2.0 * rad)
	ci.draw_set_transform(ctr + Vector2(6, 6), a)
	ci.draw_rect(body.grow(3.0), SHADOW, true)
	ci.draw_set_transform(ctr, a)
	ci.draw_rect(body.grow(3.5), INK, true)
	ci.draw_rect(body, RED_DK, true)
	# 上緣一條軟墊（亮一點的紅），表示「這面會吸震」
	ci.draw_rect(Rect2(body.position + Vector2(rad * 0.9, 2.0), Vector2(body.size.x - rad * 1.8, rad * 0.75)), RED, true)
	# 縫線：等距直線
	var x := body.position.x + rad * 1.3
	while x < body.end.x - rad * 1.2:
		ci.draw_line(Vector2(x, body.position.y + 3.0), Vector2(x, body.end.y - 3.0), INK, 2.0)
		x += 8.0
	for sx in [-1.0, 1.0]:
		var cap := Rect2(Vector2(sx * (half + rad) - (rad * 0.9 if sx > 0 else 0.0), -rad), Vector2(rad * 0.9, 2.0 * rad))
		stripes(ci, cap, 4.0)
		ci.draw_rect(cap, INK, false, 2.0)
	ci.draw_set_transform(Vector2.ZERO)
	hp_pips(ci, ctr + Vector2(0, maxf(rad, absf(sin(a)) * half) + 9.0), p)


# ---------- 監視器：紅色監視範圍（平塗＋虛線框＋掃描扇形）＋方形機身＋鏡頭 ----------
static func _camera(ci: CanvasItem, board, p: Dictionary, d: Dictionary, t: float) -> void:
	var ctr: Vector2 = board.raw_center_of(p)
	var ar: float = board.aura_px(d)
	ci.draw_circle(ctr, ar, Color(0.91, 0.15, 0.23, 0.13))
	var segs := 20
	for k in segs:
		var a0 := TAU * float(k) / float(segs)
		ci.draw_arc(ctr, ar, a0, a0 + TAU / float(segs) * 0.55, 4, Color(0.91, 0.15, 0.23, 0.85), 2.5)
	# 掃描扇形：慢慢左右擺
	var look := PI * 0.5 + sin(t * 1.3) * 0.9
	var fan := PackedVector2Array([ctr])
	for k in 7:
		var aa := look - 0.42 + 0.84 * float(k) / 6.0
		fan.append(ctr + Vector2(cos(aa), sin(aa)) * ar * 0.96)
	ci.draw_colored_polygon(fan, Color(0.91, 0.15, 0.23, 0.16))
	# 機身（跟著擊退位移抖）
	var bc: Vector2 = board.center_of(p)
	var r := float(d.get("r", 15.0))
	var box := Rect2(bc - Vector2(r, r * 0.78), Vector2(r * 2.0, r * 1.56))
	ci.draw_rect(Rect2(box.position + Vector2(5, 5), box.size).grow(2.0), SHADOW, true)
	# 頂上的警示紋支架
	var mount := Rect2(bc + Vector2(-r * 0.55, -r * 1.25), Vector2(r * 1.1, r * 0.5))
	ci.draw_rect(mount.grow(2.0), INK, true)
	stripes(ci, mount, 3.5)
	ci.draw_rect(box.grow(3.0), INK, true)
	ci.draw_rect(box, RED, true)
	# 鏡頭朝掃描方向
	var lens := bc + Vector2(cos(look), sin(look)) * r * 0.25
	ci.draw_circle(lens, r * 0.52, INK)
	ci.draw_circle(lens, r * 0.30, STEEL)
	ci.draw_circle(lens + Vector2(-r * 0.10, -r * 0.10), r * 0.11, CREAM)
	# 錄影燈：一閃一閃
	if fmod(t, 1.0) < 0.6:
		ci.draw_rect(Rect2(box.position + Vector2(3, 3), Vector2(5, 5)), YEL, true)
	hp_pips(ci, bc + Vector2(0, r + 9.0), p)


# ---------- 黏鼠板：黃色黏板＋格線＋黏膠點，兩端紅色警示條 ----------
static func _glue(ci: CanvasItem, board, p: Dictionary, d: Dictionary, font: Font) -> void:
	var r: Rect2 = board.rect_of(p).grow(-3.0)
	ci.draw_rect(Rect2(r.position + Vector2(6, 6), r.size), SHADOW, true)
	ci.draw_rect(r.grow(3.0), INK, true)
	ci.draw_rect(r, Color(d["color"]), true)
	var step := 10.0
	var x := r.position.x + step
	while x < r.end.x:
		ci.draw_line(Vector2(x, r.position.y), Vector2(x, r.end.y), Color(0.09, 0.08, 0.17, 0.22), 1.5)
		x += step
	var y := r.position.y + step
	while y < r.end.y:
		ci.draw_line(Vector2(r.position.x, y), Vector2(r.end.x, y), Color(0.09, 0.08, 0.17, 0.22), 1.5)
		y += step
	# 黏膠點（固定位置，不隨機）
	var blobs := [Vector2(0.22, 0.35), Vector2(0.40, 0.70), Vector2(0.62, 0.30), Vector2(0.80, 0.68)]
	for q in blobs:
		var c := r.position + Vector2(r.size.x * (q as Vector2).x, r.size.y * (q as Vector2).y)
		ci.draw_circle(c, 4.0, Color("#b0782a"))
		ci.draw_circle(c + Vector2(-1.2, -1.2), 1.4, CREAM)
	var cap := minf(16.0, r.size.x * 0.16)
	for sx in [0.0, 1.0]:
		var cr := Rect2(Vector2(r.position.x + sx * (r.size.x - cap), r.position.y), Vector2(cap, r.size.y))
		stripes(ci, cr, 4.0, RED, INK)
		ci.draw_rect(cr, INK, false, 2.0)
	COMIC.ctext(ci, font, r.get_center().x, r.get_center().y + 6.0, "黏", 16, INK, 0.0)


# ---------- 逆風扇：紅色方框＋圓形護網＋旋轉扇葉，上方兩個往上的箭頭 ----------
static func _fan(ci: CanvasItem, board, p: Dictionary, d: Dictionary, t: float) -> void:
	var r: Rect2 = board.rect_of(p).grow(-4.0)
	var c := r.get_center()
	ci.draw_rect(Rect2(r.position + Vector2(6, 6), r.size), SHADOW, true)
	ci.draw_rect(r.grow(3.5), INK, true)
	ci.draw_rect(r, RED, true)
	# 下緣警示紋
	var strip := Rect2(r.position.x, r.end.y - 9.0, r.size.x, 9.0)
	stripes(ci, strip, 5.0)
	ci.draw_line(Vector2(r.position.x, strip.position.y), Vector2(r.end.x, strip.position.y), INK, 2.0)
	var gr := minf(r.size.x, r.size.y - 9.0) * 0.40
	var gc := Vector2(c.x, c.y - 3.0)
	ci.draw_circle(gc, gr + 3.0, INK)
	ci.draw_circle(gc, gr, STEEL)
	var spin := t * 9.0
	for k in 3:
		var a := spin + TAU * float(k) / 3.0
		var dv := Vector2(cos(a), sin(a))
		var nv := Vector2(-dv.y, dv.x)
		var blade := PackedVector2Array([gc + nv * 2.0, gc + dv * gr * 0.92 + nv * gr * 0.30,
			gc + dv * gr * 0.92 - nv * gr * 0.05, gc - nv * 2.0])
		ci.draw_colored_polygon(blade, Color("#c9cede"))
	ci.draw_circle(gc, gr * 0.22, INK)
	ci.draw_circle(gc, gr * 0.10, YEL)
	# 護網兩條十字線
	ci.draw_line(gc - Vector2(gr, 0), gc + Vector2(gr, 0), Color(0.09, 0.08, 0.17, 0.55), 1.5)
	ci.draw_line(gc - Vector2(0, gr), gc + Vector2(0, gr), Color(0.09, 0.08, 0.17, 0.55), 1.5)
	# 往上吹的箭頭（左上、右上角）
	for sx in [-1.0, 1.0]:
		var ac := Vector2(c.x + sx * (r.size.x * 0.5 - 8.0), r.position.y + 10.0)
		var bob := sin(t * 6.0) * 1.5
		var tri := PackedVector2Array([ac + Vector2(0, -6 + bob), ac + Vector2(6, 3 + bob), ac + Vector2(-6, 3 + bob)])
		ci.draw_colored_polygon(COMIC.inflated(tri, 2.0), INK)
		ci.draw_colored_polygon(tri, YEL)


# ---------- 終點站封條：底部格子整格黃黑斜紋，中間紅牌「封」 ----------
static func seal_slot(ci: CanvasItem, r: Rect2, font: Font) -> void:
	stripes(ci, r, 6.0)
	ci.draw_rect(r, INK, false, 3.0)
	var tag := Rect2(r.get_center() - Vector2(14, 11), Vector2(28, 22))
	ci.draw_rect(tag.grow(2.5), INK, true)
	ci.draw_rect(tag, RED, true)
	COMIC.ctext(ci, font, tag.get_center().x, tag.get_center().y + 6.0, "封", 16, CREAM, 0.0)
