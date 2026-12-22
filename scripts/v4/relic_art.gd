extends RefCounted

# =====================================================================
# RelicArt：抗爭道具徽章的程序化繪圖（v4.65）
#
# 方形圓角徽章：平塗底色＋粗墨框＋單層硬陰影，頂邊一條稀有度色條（和商店卡片一致）。
# 被動物品不用冷光青（青色只給能互動的東西）。圖案依資料的 icon 選畫法，不看 id。
# 座標都以徽章中心 c、邊長 s 為準，呼叫端可以先 set_transform 縮放。
# =====================================================================

const COMIC = preload("res://scripts/v4/comic.gd")
const RDB = preload("res://scripts/v4/relic_db.gd")

const INK := Color("#17142b")
const CREAM := Color("#f6f4fb")
const SHADOW := Color(0.03, 0.02, 0.06, 0.55)


# 一枚徽章：k = 縮放（觸發時彈一下），dim = 變暗（例如等著被賣掉）
static func badge(ci: CanvasItem, c: Vector2, s: float, id: String, k: float = 1.0, dim: bool = false) -> void:
	var d: Dictionary = RDB.def(id)
	if d.is_empty():
		return
	var ss := s * k
	var r := Rect2(c - Vector2(ss, ss) * 0.5, Vector2(ss, ss))
	var rad := ss * 0.22
	ci.draw_colored_polygon(COMIC.rrect_loop(Rect2(r.position + Vector2(0, ss * 0.10), r.size), rad), SHADOW)
	COMIC.rrect(ci, r, rad, CREAM)
	# 稀有度色條（頂邊）
	var rc: Color = RDB.RAR_COLOR.get(String(d.get("rar", "common")), COMIC.SILVER)
	ci.draw_colored_polygon(COMIC.rrect_loop(Rect2(r.position + Vector2(ss * 0.10, ss * 0.06), Vector2(ss * 0.80, ss * 0.12)), ss * 0.05), rc)
	icon(ci, c + Vector2(0, ss * 0.07), ss * 0.40, String(d.get("icon", "")), d.get("color", COMIC.SILVER))
	COMIC.rrect_outline(ci, r, rad, INK, maxf(2.0, ss * 0.075))
	if dim:
		ci.draw_colored_polygon(COMIC.rrect_loop(r, rad), Color(0.09, 0.07, 0.17, 0.5))


# 空的架子格（虛線外框）
static func empty_slot(ci: CanvasItem, c: Vector2, s: float) -> void:
	var r := Rect2(c - Vector2(s, s) * 0.5, Vector2(s, s))
	COMIC.rrect(ci, r, s * 0.22, Color(0.06, 0.04, 0.12, 0.55))
	var pts := COMIC.rrect_loop(r.grow(-2.0), s * 0.2)
	for i in range(0, pts.size() - 1, 2):
		ci.draw_line(pts[i], pts[i + 1], Color(1, 1, 1, 0.45), 2.0)


# 圖案：r ＝ 半徑（約徽章邊長 0.4）
static func icon(ci: CanvasItem, c: Vector2, r: float, kind: String, col: Color) -> void:
	var w := maxf(1.6, r * 0.14)
	match kind:
		"bucket":
			var body := PackedVector2Array([c + Vector2(-r * 0.78, -r * 0.45), c + Vector2(r * 0.78, -r * 0.45),
				c + Vector2(r * 0.58, r * 0.85), c + Vector2(-r * 0.58, r * 0.85)])
			COMIC.poly(ci, body, col, w)
			ci.draw_arc(c + Vector2(0, -r * 0.45), r * 0.62, PI, TAU, 12, INK, w)
			# 飼料顆粒
			for k in 3:
				ci.draw_circle(c + Vector2((float(k) - 1.0) * r * 0.36, -r * 0.55), r * 0.16, Color("#ffe08a"))
			ci.draw_line(c + Vector2(-r * 0.66, r * 0.05), c + Vector2(r * 0.66, r * 0.05), INK, w * 0.8)
		"awning":
			# 條紋遮陽棚：上方三角＋扇形波浪邊
			var top := PackedVector2Array([c + Vector2(-r, r * 0.15), c + Vector2(0, -r * 0.85), c + Vector2(r, r * 0.15)])
			COMIC.poly(ci, top, CREAM, w)
			for k in 4:
				var x0 := -r + float(k) * r * 0.5
				var band := PackedVector2Array([c + Vector2(x0, r * 0.15), c + Vector2(x0 + r * 0.5, r * 0.15),
					c + Vector2(x0 + r * 0.25, r * 0.55)])
				COMIC.poly(ci, band, col if k % 2 == 0 else CREAM, w * 0.7)
			ci.draw_line(c + Vector2(0, -r * 0.85), c + Vector2(0, r * 0.9), INK, w)
		"net":
			ci.draw_line(c + Vector2(r * 0.35, r * 0.15), c + Vector2(r * 0.95, r * 0.95), Color("#a0643a"), w * 1.6)
			COMIC.disc(ci, c + Vector2(-r * 0.15, -r * 0.25), r * 0.62, col, w)
			for k in 3:
				var off := (float(k) - 1.0) * r * 0.34
				ci.draw_line(c + Vector2(-r * 0.15 + off, -r * 0.8), c + Vector2(-r * 0.15 + off, r * 0.3), Color(1, 1, 1, 0.75), w * 0.6)
				ci.draw_line(c + Vector2(-r * 0.7, -r * 0.25 + off), c + Vector2(r * 0.4, -r * 0.25 + off), Color(1, 1, 1, 0.75), w * 0.6)
			ci.draw_arc(c + Vector2(-r * 0.15, -r * 0.25), r * 0.62, 0.0, TAU, 20, INK, w)
		"ribbon":
			# 剪綵蝴蝶結
			for sx in [-1.0, 1.0]:
				var loop := PackedVector2Array([c, c + Vector2(sx * r * 0.95, -r * 0.6), c + Vector2(sx * r * 0.95, r * 0.3)])
				COMIC.poly(ci, loop, col, w)
				var tail := PackedVector2Array([c, c + Vector2(sx * r * 0.25, r * 0.95), c + Vector2(sx * r * 0.62, r * 0.82)])
				COMIC.poly(ci, tail, col.darkened(0.15), w)
			COMIC.disc(ci, c, r * 0.24, COMIC.YEL, w)
		"piggy":
			COMIC.disc(ci, c + Vector2(0, r * 0.1), r * 0.78, col, w)
			ci.draw_rect(Rect2(c + Vector2(-r * 0.28, -r * 0.72), Vector2(r * 0.56, r * 0.16)), INK, true)
			COMIC.disc(ci, c + Vector2(r * 0.52, r * 0.18), r * 0.26, Color("#ffc2d4"), w * 0.7)
			ci.draw_circle(c + Vector2(-r * 0.12, -r * 0.08), r * 0.09, INK)
			# 園長的臉：一個小金幣
			COMIC.disc(ci, c + Vector2(-r * 0.30, r * 0.42), r * 0.20, COMIC.YEL, w * 0.6)
		"glove":
			var palm := Rect2(c + Vector2(-r * 0.55, -r * 0.2), Vector2(r * 1.1, r * 0.95))
			COMIC.rrect(ci, palm, r * 0.3, col)
			COMIC.rrect_outline(ci, palm, r * 0.3, INK, w)
			for k in 3:
				var f := Rect2(c + Vector2(-r * 0.55 + float(k) * r * 0.38, -r * 0.85), Vector2(r * 0.32, r * 0.75))
				COMIC.rrect(ci, f, r * 0.16, col)
				COMIC.rrect_outline(ci, f, r * 0.16, INK, w * 0.8)
			# 閃電被擋住
			var bolt := PackedVector2Array([c + Vector2(r * 0.15, -r * 0.05), c + Vector2(-r * 0.12, r * 0.35),
				c + Vector2(r * 0.08, r * 0.35), c + Vector2(-r * 0.15, r * 0.72)])
			ci.draw_polyline(bolt, INK, w * 0.9)
		"whistle":
			COMIC.disc(ci, c + Vector2(-r * 0.2, r * 0.18), r * 0.6, col, w)
			var mouth := Rect2(c + Vector2(r * 0.1, -r * 0.42), Vector2(r * 0.85, r * 0.4))
			COMIC.rrect(ci, mouth, r * 0.1, col)
			COMIC.rrect_outline(ci, mouth, r * 0.1, INK, w)
			ci.draw_circle(c + Vector2(-r * 0.2, r * 0.18), r * 0.18, INK)
			ci.draw_arc(c + Vector2(-r * 0.75, -r * 0.55), r * 0.35, 0.0, PI * 1.5, 10, COMIC.RED, w * 0.8)
		"lamp":
			var shade := PackedVector2Array([c + Vector2(-r * 0.75, r * 0.1), c + Vector2(-r * 0.35, -r * 0.8),
				c + Vector2(r * 0.35, -r * 0.8), c + Vector2(r * 0.75, r * 0.1)])
			COMIC.poly(ci, shade, col, w)
			COMIC.disc(ci, c + Vector2(0, r * 0.28), r * 0.3, COMIC.YEL, w * 0.8)
			for k in 3:
				var a := PI * 0.25 + float(k) * PI * 0.25
				ci.draw_line(c + Vector2(cos(a), sin(a)) * r * 0.62, c + Vector2(cos(a), sin(a)) * r * 0.95, COMIC.ORANGE, w * 0.8)
		"crown":
			var cr := PackedVector2Array([c + Vector2(-r * 0.85, r * 0.6), c + Vector2(-r * 0.85, -r * 0.45),
				c + Vector2(-r * 0.42, r * 0.0), c + Vector2(0, -r * 0.75), c + Vector2(r * 0.42, r * 0.0),
				c + Vector2(r * 0.85, -r * 0.45), c + Vector2(r * 0.85, r * 0.6)])
			COMIC.poly(ci, cr, col, w)
			for k in 3:
				ci.draw_circle(c + Vector2((float(k) - 1.0) * r * 0.45, r * 0.32), r * 0.11, COMIC.RED)
			# 紙糊的摺痕
			ci.draw_line(c + Vector2(-r * 0.2, r * 0.6), c + Vector2(-r * 0.05, -r * 0.2), Color(0, 0, 0, 0.25), w * 0.6)
		"paint":
			var can := Rect2(c + Vector2(-r * 0.62, -r * 0.35), Vector2(r * 1.24, r * 1.15))
			COMIC.rrect(ci, can, r * 0.12, COMIC.SILVER)
			COMIC.rrect_outline(ci, can, r * 0.12, INK, w)
			var drip := PackedVector2Array([c + Vector2(-r * 0.62, -r * 0.35), c + Vector2(r * 0.62, -r * 0.35),
				c + Vector2(r * 0.62, r * 0.05), c + Vector2(r * 0.3, r * 0.05), c + Vector2(r * 0.22, r * 0.35),
				c + Vector2(r * 0.12, r * 0.05), c + Vector2(-r * 0.62, r * 0.05)])
			ci.draw_colored_polygon(drip, col)
			ci.draw_arc(c + Vector2(0, -r * 0.35), r * 0.62, PI, TAU, 12, INK, w)
		"horn":
			var cone := PackedVector2Array([c + Vector2(-r * 0.55, -r * 0.2), c + Vector2(r * 0.85, -r * 0.8),
				c + Vector2(r * 0.85, r * 0.8), c + Vector2(-r * 0.55, r * 0.2)])
			COMIC.poly(ci, cone, col, w)
			var handle := Rect2(c + Vector2(-r * 0.95, -r * 0.24), Vector2(r * 0.45, r * 0.48))
			COMIC.rrect(ci, handle, r * 0.08, COMIC.SILVER)
			COMIC.rrect_outline(ci, handle, r * 0.08, INK, w * 0.8)
			ci.draw_line(c + Vector2(r * 0.85, -r * 0.8), c + Vector2(r * 0.85, r * 0.8), INK, w * 1.4)
		"key":
			COMIC.disc(ci, c + Vector2(-r * 0.45, -r * 0.35), r * 0.42, col, w)
			ci.draw_circle(c + Vector2(-r * 0.45, -r * 0.35), r * 0.15, INK)
			var shaft := PackedVector2Array([c + Vector2(-r * 0.2, -r * 0.1), c + Vector2(r * 0.85, r * 0.75),
				c + Vector2(r * 0.7, r * 0.92), c + Vector2(-r * 0.35, r * 0.05)])
			COMIC.poly(ci, shaft, col, w * 0.9)
			ci.draw_line(c + Vector2(r * 0.42, r * 0.42), c + Vector2(r * 0.2, r * 0.66), INK, w * 1.2)
			ci.draw_line(c + Vector2(r * 0.66, r * 0.62), c + Vector2(r * 0.46, r * 0.84), INK, w * 1.2)
		# ---------- v4.67 第二批 ----------
		"box":
			var bx := Rect2(c + Vector2(-r * 0.8, -r * 0.35), Vector2(r * 1.6, r * 1.15))
			COMIC.rrect(ci, bx, r * 0.08, col)
			COMIC.rrect_outline(ci, bx, r * 0.08, INK, w)
			var lid := PackedVector2Array([c + Vector2(-r * 0.9, -r * 0.35), c + Vector2(-r * 0.6, -r * 0.8),
				c + Vector2(r * 0.6, -r * 0.8), c + Vector2(r * 0.9, -r * 0.35)])
			COMIC.poly(ci, lid, col.lightened(0.2), w * 0.9)
			COMIC.disc(ci, c + Vector2(-r * 0.2, r * 0.25), r * 0.22, COMIC.YEL, w * 0.6)
			COMIC.disc(ci, c + Vector2(r * 0.3, r * 0.35), r * 0.18, COMIC.YEL, w * 0.6)
		"sock":
			var sk := PackedVector2Array([c + Vector2(-r * 0.35, -r * 0.9), c + Vector2(r * 0.25, -r * 0.9),
				c + Vector2(r * 0.25, r * 0.25), c + Vector2(r * 0.85, r * 0.45), c + Vector2(r * 0.8, r * 0.9),
				c + Vector2(-r * 0.2, r * 0.9), c + Vector2(-r * 0.35, r * 0.5)])
			COMIC.poly(ci, sk, col, w)
			for k in 3:
				ci.draw_circle(c + Vector2(-r * 0.05 + float(k) * r * 0.28, r * 0.72), r * 0.07, INK)
			ci.draw_line(c + Vector2(-r * 0.35, -r * 0.6), c + Vector2(r * 0.25, -r * 0.6), INK, w * 0.7)
		"cage":
			var cg := Rect2(c + Vector2(-r * 0.75, -r * 0.6), Vector2(r * 1.5, r * 1.45))
			ci.draw_arc(c + Vector2(0, -r * 0.6), r * 0.75, PI, TAU, 14, INK, w)
			for k in 5:
				var x := -r * 0.75 + float(k) * r * 0.375
				ci.draw_line(c + Vector2(x, -r * 0.6), c + Vector2(x, r * 0.85), col.darkened(0.3), w)
			ci.draw_line(c + Vector2(-r * 0.85, r * 0.85), c + Vector2(r * 0.85, r * 0.85), INK, w * 1.3)
			# 被拆開的一根
			ci.draw_line(c + Vector2(r * 0.2, -r * 0.2), c + Vector2(r * 0.95, -r * 0.55), COMIC.RED, w)
		"ticket":
			var tk := Rect2(c + Vector2(-r * 0.9, -r * 0.5), Vector2(r * 1.8, r * 1.0))
			COMIC.rrect(ci, tk, r * 0.1, col)
			COMIC.rrect_outline(ci, tk, r * 0.1, INK, w)
			for k in 4:
				ci.draw_circle(c + Vector2(r * 0.35, -r * 0.35 + float(k) * r * 0.23), r * 0.05, INK)
			ci.draw_rect(Rect2(c + Vector2(-r * 0.65, -r * 0.2), Vector2(r * 0.75, r * 0.15)), INK, true)
			ci.draw_rect(Rect2(c + Vector2(-r * 0.65, r * 0.1), Vector2(r * 0.5, r * 0.12)), INK, true)
		"tag":
			var tg := Rect2(c + Vector2(-r * 0.8, -r * 0.45), Vector2(r * 1.6, r * 1.1))
			COMIC.rrect(ci, tg, r * 0.12, CREAM)
			COMIC.rrect_outline(ci, tg, r * 0.12, INK, w)
			ci.draw_rect(Rect2(tg.position + Vector2(w * 0.5, w * 0.5), Vector2(tg.size.x - w, r * 0.3)), col, true)
			ci.draw_line(c + Vector2(0, -r * 0.95), c + Vector2(0, -r * 0.45), INK, w)
			COMIC.disc(ci, c + Vector2(-r * 0.35, r * 0.25), r * 0.22, Color("#ffc2d4"), w * 0.6)
			ci.draw_line(c + Vector2(r * 0.05, r * 0.2), c + Vector2(r * 0.6, r * 0.2), INK, w * 0.7)
			ci.draw_line(c + Vector2(r * 0.05, r * 0.42), c + Vector2(r * 0.45, r * 0.42), INK, w * 0.7)
		"scar":
			COMIC.disc(ci, c, r * 0.85, col, w)
			ci.draw_line(c + Vector2(-r * 0.5, -r * 0.45), c + Vector2(r * 0.45, r * 0.5), INK, w * 1.2)
			for k in 3:
				var t := -0.3 + float(k) * 0.3
				var m := c + Vector2(t * r, t * r)
				ci.draw_line(m + Vector2(-r * 0.18, r * 0.18), m + Vector2(r * 0.18, -r * 0.18), INK, w * 0.8)
		"baton":
			var bt := PackedVector2Array([c + Vector2(-r * 0.85, r * 0.5), c + Vector2(r * 0.55, -r * 0.85),
				c + Vector2(r * 0.85, -r * 0.55), c + Vector2(-r * 0.55, r * 0.85)])
			COMIC.poly(ci, bt, col, w)
			ci.draw_line(c + Vector2(-r * 0.25, -r * 0.05), c + Vector2(r * 0.05, r * 0.25), CREAM, w)
			ci.draw_line(c + Vector2(r * 0.1, -r * 0.4), c + Vector2(r * 0.4, -r * 0.1), CREAM, w)
		"flag":
			ci.draw_line(c + Vector2(-r * 0.6, -r * 0.9), c + Vector2(-r * 0.6, r * 0.95), Color("#a0643a"), w * 1.3)
			var fl := PackedVector2Array([c + Vector2(-r * 0.6, -r * 0.85), c + Vector2(r * 0.9, -r * 0.55),
				c + Vector2(r * 0.6, -r * 0.2), c + Vector2(r * 0.9, r * 0.15), c + Vector2(-r * 0.6, r * 0.1)])
			COMIC.poly(ci, fl, col, w)
			COMIC.disc(ci, c + Vector2(r * 0.05, -r * 0.35), r * 0.16, CREAM, w * 0.6)
		"stamp":
			var hd := Rect2(c + Vector2(-r * 0.25, -r * 0.9), Vector2(r * 0.5, r * 0.75))
			COMIC.rrect(ci, hd, r * 0.15, Color("#a0643a"))
			COMIC.rrect_outline(ci, hd, r * 0.15, INK, w * 0.8)
			var bs := Rect2(c + Vector2(-r * 0.8, -r * 0.2), Vector2(r * 1.6, r * 0.45))
			COMIC.rrect(ci, bs, r * 0.08, col)
			COMIC.rrect_outline(ci, bs, r * 0.08, INK, w)
			# 印出來的腳印
			COMIC.disc(ci, c + Vector2(0, r * 0.65), r * 0.26, COMIC.RED, w * 0.5)
			for k in 3:
				ci.draw_circle(c + Vector2((float(k) - 1.0) * r * 0.2, r * 0.36), r * 0.07, COMIC.RED)
		"cutter":
			var bl := PackedVector2Array([c + Vector2(-r * 0.9, r * 0.35), c + Vector2(r * 0.2, -r * 0.75),
				c + Vector2(r * 0.55, -r * 0.4), c + Vector2(-r * 0.55, r * 0.7)])
			COMIC.poly(ci, bl, col, w)
			var tip := PackedVector2Array([c + Vector2(r * 0.2, -r * 0.75), c + Vector2(r * 0.9, -r * 0.95),
				c + Vector2(r * 0.55, -r * 0.4)])
			COMIC.poly(ci, tip, COMIC.SILVER, w * 0.8)
			for k in 3:
				var m := c + Vector2(-r * 0.45 + float(k) * r * 0.25, r * 0.3 - float(k) * r * 0.25)
				ci.draw_line(m, m + Vector2(r * 0.12, r * 0.12), INK, w * 0.6)
		"pliers":
			for sx in [-1.0, 1.0]:
				ci.draw_line(c + Vector2(sx * r * 0.15, -r * 0.1), c + Vector2(sx * r * 0.65, r * 0.9), col, w * 2.2)
				ci.draw_line(c + Vector2(sx * r * 0.15, -r * 0.1), c + Vector2(-sx * r * 0.2, -r * 0.9), COMIC.SILVER, w * 1.8)
			COMIC.disc(ci, c + Vector2(0, -r * 0.1), r * 0.16, COMIC.SILVER, w * 0.7)
		"card":
			var cd := Rect2(c + Vector2(-r * 0.9, -r * 0.6), Vector2(r * 1.8, r * 1.2))
			COMIC.rrect(ci, cd, r * 0.15, col)
			COMIC.rrect_outline(ci, cd, r * 0.15, INK, w)
			ci.draw_rect(Rect2(c + Vector2(-r * 0.9 + w, -r * 0.3), Vector2(r * 1.8 - w * 2.0, r * 0.22)), INK, true)
			COMIC.disc(ci, c + Vector2(r * 0.45, r * 0.25), r * 0.2, COMIC.YEL, w * 0.6)
			# 浣熊尾巴條紋
			ci.draw_line(c + Vector2(-r * 0.65, r * 0.25), c + Vector2(-r * 0.1, r * 0.25), INK, w * 0.7)
		"bowl":
			var bw := PackedVector2Array([c + Vector2(-r * 0.95, -r * 0.1), c + Vector2(r * 0.95, -r * 0.1),
				c + Vector2(r * 0.6, r * 0.7), c + Vector2(-r * 0.6, r * 0.7)])
			COMIC.poly(ci, bw, col, w)
			ci.draw_line(c + Vector2(-r * 0.7, r * 0.2), c + Vector2(r * 0.7, r * 0.2), COMIC.RED, w)
			for k in 3:
				ci.draw_circle(c + Vector2((float(k) - 1.0) * r * 0.4, -r * 0.3), r * 0.2, Color("#ffe08a"))
		"chair":
			var back := Rect2(c + Vector2(-r * 0.55, -r * 0.95), Vector2(r * 1.1, r * 0.9))
			COMIC.rrect(ci, back, r * 0.25, col)
			COMIC.rrect_outline(ci, back, r * 0.25, INK, w)
			var seat := Rect2(c + Vector2(-r * 0.7, -r * 0.1), Vector2(r * 1.4, r * 0.35))
			COMIC.rrect(ci, seat, r * 0.12, col.darkened(0.15))
			COMIC.rrect_outline(ci, seat, r * 0.12, INK, w)
			ci.draw_line(c + Vector2(0, r * 0.25), c + Vector2(0, r * 0.7), INK, w * 1.2)
			ci.draw_line(c + Vector2(-r * 0.6, r * 0.85), c + Vector2(r * 0.6, r * 0.85), INK, w * 1.2)
		"photo":
			var fr := Rect2(c + Vector2(-r * 0.9, -r * 0.7), Vector2(r * 1.8, r * 1.4))
			COMIC.rrect(ci, fr, r * 0.06, CREAM)
			COMIC.rrect_outline(ci, fr, r * 0.06, INK, w)
			ci.draw_rect(Rect2(c + Vector2(-r * 0.7, -r * 0.5), Vector2(r * 1.4, r * 1.0)), col, true)
			for k in 4:
				COMIC.disc(ci, c + Vector2(-r * 0.5 + float(k) * r * 0.33, r * 0.15), r * 0.17, Color("#ffb3c8"), w * 0.5)
		"ring":
			ci.draw_arc(c, r * 0.65, 0.0, TAU, 24, INK, r * 0.55)
			ci.draw_arc(c, r * 0.65, 0.0, TAU, 24, col, r * 0.42)
			for k in 4:
				var a := float(k) * PI * 0.5 + PI * 0.25
				ci.draw_line(c + Vector2(cos(a), sin(a)) * r * 0.45, c + Vector2(cos(a), sin(a)) * r * 0.85, CREAM, r * 0.22)
		"coin":
			COMIC.disc(ci, c, r * 0.8, col, w)
			ci.draw_arc(c, r * 0.55, 0.0, TAU, 20, INK, w * 0.6)
			# 許願的星星
			var st := PackedVector2Array()
			for k in 10:
				var rr := r * (0.38 if k % 2 == 0 else 0.16)
				var a := -PI * 0.5 + float(k) * PI / 5.0
				st.append(c + Vector2(cos(a), sin(a)) * rr)
			ci.draw_colored_polygon(st, INK)
		"scroll":
			var sh := Rect2(c + Vector2(-r * 0.65, -r * 0.8), Vector2(r * 1.3, r * 1.6))
			COMIC.rrect(ci, sh, r * 0.06, col)
			COMIC.rrect_outline(ci, sh, r * 0.06, INK, w)
			for k in 4:
				ci.draw_line(c + Vector2(-r * 0.45, -r * 0.5 + float(k) * r * 0.3), c + Vector2(r * 0.45, -r * 0.5 + float(k) * r * 0.3), INK, w * 0.6)
			ci.draw_line(c + Vector2(r * 0.0, r * 0.6), c + Vector2(r * 0.45, r * 0.5), COMIC.RED, w)
		"trough":
			var tr := PackedVector2Array([c + Vector2(-r * 0.95, -r * 0.15), c + Vector2(r * 0.95, -r * 0.15),
				c + Vector2(r * 0.7, r * 0.65), c + Vector2(-r * 0.7, r * 0.65)])
			COMIC.poly(ci, tr, col, w)
			for k in 4:
				ci.draw_circle(c + Vector2(-r * 0.55 + float(k) * r * 0.37, -r * 0.3), r * 0.17, Color("#ffe08a"))
			for k in 3:
				var a := -PI * 0.75 + float(k) * PI * 0.25
				ci.draw_line(c + Vector2(0, -r * 0.3) + Vector2(cos(a), sin(a)) * r * 0.55, c + Vector2(0, -r * 0.3) + Vector2(cos(a), sin(a)) * r * 0.85, COMIC.YEL, w * 0.8)
		"safe":
			var sf := Rect2(c + Vector2(-r * 0.8, -r * 0.8), Vector2(r * 1.6, r * 1.6))
			COMIC.rrect(ci, sf, r * 0.12, col)
			COMIC.rrect_outline(ci, sf, r * 0.12, INK, w)
			COMIC.disc(ci, c, r * 0.42, COMIC.SILVER.darkened(0.1), w * 0.8)
			for k in 4:
				var a := float(k) * PI * 0.5
				ci.draw_line(c, c + Vector2(cos(a), sin(a)) * r * 0.42, INK, w * 0.7)
			ci.draw_circle(c, r * 0.1, COMIC.YEL)
		_:
			COMIC.disc(ci, c, r * 0.7, col, w)
