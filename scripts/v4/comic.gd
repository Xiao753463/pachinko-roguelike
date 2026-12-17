extends RefCounted

# =====================================================================
# 美式卡通（comic）繪圖工具
# 規則：粗黑外輪廓 3～5px、高飽和撞色、硬邊色塊（不用漸層）、
#       對話框／速度線／爆炸星形／漫畫音效字。
# 所有函式第一個參數都是 CanvasItem（game 本体或 overlay）。
# =====================================================================

# 提案色票：墨紫黑 / 桃紅 / 冷光青 / 丹寧藍 / 鋼珠銀 / 霧白
const INK := Color("#17142b")
const CREAM := Color("#f6f4fb")
const PAPER := Color("#e9e6f4")
const YEL := Color("#ffd23f")
const RED := Color("#d81b70")
const BLUE := Color("#3f5a7d")
const SKY := Color("#5fe3e8")
const PINK := Color("#d81b70")
const TEAL := Color("#5fe3e8")
const VIOLET := Color("#7b4bd8")
const ORANGE := Color("#ff8a3d")
const GRASS := Color("#4ecb9a")
const SILVER := Color("#c9cede")
const DEEP := Color("#241d44")
const ROSE := Color("#ff5c9b")


# 圓：黑底盤＋填色，黑邊就是那層沒有被蓋到的部分
static func disc(ci: CanvasItem, c: Vector2, r: float, fill: Color, w: float = 4.0) -> void:
	ci.draw_circle(c, r + w, INK)
	ci.draw_circle(c, r, fill)


static func disc_shadow(ci: CanvasItem, c: Vector2, r: float, fill: Color, w: float = 4.0,
		off: Vector2 = Vector2(6, 6)) -> void:
	ci.draw_circle(c + off, r + w, Color(0.04, 0.03, 0.06, 0.45))
	disc(ci, c, r, fill, w)


# 方塊：硬邊色塊＋可選黑色陰影位移
static func box(ci: CanvasItem, r: Rect2, fill: Color, w: float = 4.0, shadow: float = 0.0) -> void:
	if shadow > 0.0:
		ci.draw_rect(Rect2(r.position + Vector2(shadow, shadow), r.size),
			Color(0.04, 0.03, 0.06, 0.42), true)
	ci.draw_rect(r, fill, true)
	ci.draw_rect(r, INK, false, w)


# 對話框／漫畫面板：奶油底＋粗黑邊＋位移陰影
static func panel(ci: CanvasItem, r: Rect2, fill: Color = CREAM, w: float = 5.0,
		shadow: float = 9.0) -> void:
	box(ci, r, fill, w, shadow)


# 多邊形：填色後描黑邊（線寬 w）
static func poly(ci: CanvasItem, pts: PackedVector2Array, fill: Color, w: float = 4.0) -> void:
	if pts.size() < 3:
		return
	ci.draw_colored_polygon(pts, fill)
	var loop := pts.duplicate()
	loop.append(pts[0])
	ci.draw_polyline(loop, INK, w)


static func inflated(pts: PackedVector2Array, pad: float) -> PackedVector2Array:
	var c := Vector2.ZERO
	for p in pts:
		c += p
	c /= float(maxi(1, pts.size()))
	var out := PackedVector2Array()
	for p in pts:
		var d: Vector2 = p - c
		var l := d.length()
		var k := (l + pad) / maxf(l, 0.001)
		out.append(c + d * k)
	return out


# 圓角矩形（平塗粗框）：內部先鋪十字矩形，再補四角圓
static func rrect(ci: CanvasItem, r: Rect2, rad: float, fill: Color) -> void:
	var rr := minf(rad, minf(r.size.x, r.size.y) * 0.5)
	ci.draw_rect(Rect2(r.position + Vector2(rr, 0), Vector2(r.size.x - rr * 2.0, r.size.y)), fill, true)
	ci.draw_rect(Rect2(r.position + Vector2(0, rr), Vector2(r.size.x, r.size.y - rr * 2.0)), fill, true)
	for c in [r.position + Vector2(rr, rr), Vector2(r.end.x - rr, r.position.y + rr),
			Vector2(r.position.x + rr, r.end.y - rr), r.end - Vector2(rr, rr)]:
		ci.draw_circle(c, rr, fill)


# 圓角矩形的輪廓線（用折線逼近，draw_polyline 才能吃粗線）
static func rrect_loop(r: Rect2, rad: float, seg: int = 5) -> PackedVector2Array:
	var rr := minf(rad, minf(r.size.x, r.size.y) * 0.5)
	var out := PackedVector2Array()
	var centers: Array = [Vector2(r.end.x - rr, r.position.y + rr), Vector2(r.end.x - rr, r.end.y - rr),
		Vector2(r.position.x + rr, r.end.y - rr), Vector2(r.position.x + rr, r.position.y + rr)]
	var starts: Array = [-PI * 0.5, 0.0, PI * 0.5, PI]
	for k in 4:
		var c: Vector2 = centers[k]
		var a0: float = starts[k]
		for i in seg + 1:
			var a := a0 + (PI * 0.5) * float(i) / float(seg)
			out.append(c + Vector2(cos(a), sin(a)) * rr)
	return out


static func rrect_outline(ci: CanvasItem, r: Rect2, rad: float, col: Color, w: float) -> void:
	var loop := rrect_loop(r, rad)
	var closed := loop.duplicate()
	closed.append(loop[0])
	ci.draw_polyline(closed, col, w, true)


# 放射線（柏青哥盤面的光束底紋）：每個扇形都裁到矩形邊界，不會溢出盤面
static func rays(ci: CanvasItem, clip: Rect2, c: Vector2, n: int, col: Color) -> void:
	for i in n:
		if i % 2 == 1:
			continue
		var a0 := TAU * float(i) / float(n)
		var a1 := TAU * float(i + 1) / float(n)
		var p0 := c + Vector2(cos(a0), sin(a0)) * _rect_hit(clip, c, a0)
		var p2 := c + Vector2(cos(a1), sin(a1)) * _rect_hit(clip, c, a1)
		var h0 := _rect_hit(clip, c, a0)
		var h2 := _rect_hit(clip, c, a1)
		if h0 > 3999.0 or h2 > 3999.0:
			continue
		var pts := PackedVector2Array([c, p0, p2])
		var area := absf((p0 - c).cross(p2 - c)) * 0.5
		if area < 60.0:
			continue
		ci.draw_colored_polygon(pts, col)


static func _rect_hit(r: Rect2, c: Vector2, a: float) -> float:
	var d := Vector2(cos(a), sin(a))
	var best := 4000.0
	if absf(d.x) > 0.0001:
		var tx := (r.end.x - c.x) / d.x if d.x > 0.0 else (r.position.x - c.x) / d.x
		if tx > 0.0:
			best = minf(best, tx)
	if absf(d.y) > 0.0001:
		var ty := (r.end.y - c.y) / d.y if d.y > 0.0 else (r.position.y - c.y) / d.y
		if ty > 0.0:
			best = minf(best, ty)
	return best + 2.0


# 星形／爆炸形狀（漫畫 burst）
static func burst(c: Vector2, r: float, spikes: int = 10, inner_k: float = 0.55,
		jitter: float = 0.0) -> PackedVector2Array:
	var pts := PackedVector2Array()
	var n := spikes * 2
	for i in n:
		var a := float(i) * PI / float(spikes) - PI * 0.5
		var rr := r * (1.0 + jitter * sin(float(i) * 5.7))
		if i % 2 == 1:
			rr = r * inner_k
		pts.append(c + Vector2(cos(a), sin(a)) * rr)
	return pts


static func star(c: Vector2, r_out: float, r_in: float, n: int = 5) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in n * 2:
		var a := float(i) * PI / float(n) - PI * 0.5
		var rr := r_out if i % 2 == 0 else r_in
		pts.append(c + Vector2(cos(a), sin(a)) * rr)
	return pts


# 文字：粗黑外描邊＋彩色字面（漫畫標題字）
static func text(ci: CanvasItem, font: Font, pos: Vector2, s: String, size: int, col: Color,
		ink_w: float = 3.0) -> void:
	if ink_w > 0.0:
		var offs: Array = [Vector2(-1, 0), Vector2(1, 0), Vector2(0, -1), Vector2(0, 1),
			Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]
		for o in offs:
			ci.draw_string(font, pos + (o as Vector2) * ink_w, s, HORIZONTAL_ALIGNMENT_LEFT, -1, size, INK)
	ci.draw_string(font, pos, s, HORIZONTAL_ALIGNMENT_LEFT, -1, size, col)


static func ctext(ci: CanvasItem, font: Font, cx: float, y: float, s: String, size: int,
		col: Color, ink_w: float = 3.0) -> void:
	var w := font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	if ink_w > 0.0:
		var offs: Array = [Vector2(-1, 0), Vector2(1, 0), Vector2(0, -1), Vector2(0, 1),
			Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]
		for o in offs:
			ci.draw_string(font, Vector2(cx - w * 0.5, y) + (o as Vector2) * ink_w, s,
				HORIZONTAL_ALIGNMENT_LEFT, -1, size, INK)
	ci.draw_string(font, Vector2(cx - w * 0.5, y), s, HORIZONTAL_ALIGNMENT_LEFT, -1, size, col)


# 半色調網點（紙張／漫畫底紋）
static func halftone(ci: CanvasItem, r: Rect2, col: Color, spacing: float = 18.0,
		rad: float = 1.7) -> void:
	var y := r.position.y
	var row := 0
	while y < r.end.y:
		var x := r.position.x + (spacing * 0.5 if row % 2 == 1 else 0.0)
		while x < r.end.x:
			ci.draw_circle(Vector2(x, y), rad, col)
			x += spacing
		y += spacing
		row += 1


# 對話框尾巴（三角形）
static func tail(ci: CanvasItem, at: Vector2, size: float, dir: Vector2, fill: Color = CREAM) -> void:
	var p0 := at - Vector2(size * 0.6, 0)
	var p1 := at + Vector2(size * 0.6, 0)
	var p2 := at + dir * size * 1.1
	poly(ci, PackedVector2Array([p0, p1, p2]), fill, 3.0)


# 音效字（BIFF／POW）
static func sfx(ci: CanvasItem, font: Font, c: Vector2, word: String, size: int, col: Color,
		rot: float = 0.0) -> void:
	ci.draw_set_transform(c, rot, Vector2.ONE)
	var w := font.get_string_size(word, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	var box := Rect2(-w * 0.5 - 8.0, -float(size) * 0.9, w + 16.0, float(size) * 1.25)
	if col != CREAM:
		ci.draw_rect(box, Color(col.r, col.g, col.b, 0.0), true)
	ctext(ci, font, 0.0, 0.0, word, size, col, maxf(2.0, float(size) * 0.13))
	ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
