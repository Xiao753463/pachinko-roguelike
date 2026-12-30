extends RefCounted

# =====================================================================
# ZooArt：動物園展示用的「肖像」繪製（v6.8）
#
# 只負責畫、不建立任何碰撞體。尺寸全部沿用盤面的像素單位（G.CELL），
# 由呼叫端的 Node2D.scale 統一縮放，所以同一份資料在盤面與園區看起來是同一隻動物：
#   circle / badge ── 圓身＋動物特徵
#   rect          ── 膠囊長條（烏龜、長頸鹿、鱷魚…）
#   poly / arc    ── 用 part_geom 的輪廓直接畫
#   rotor         ── 轉盤底座
#   field         ── 半透明場地牌（雁群、沙丁魚群在牌上飛）
#   zone          ── 深色洞口台（蛤蜊、海星、鯨魚）
# 貼圖型動物（大象、麻雀）直接叫 animal_art.sprite。
# =====================================================================

const G = preload("res://scripts/v4/geom.gd")
const PG = preload("res://scripts/v4/part_geom.gd")
const ART = preload("res://scripts/v4/animal_art.gd")
const COMIC = preload("res://scripts/v4/comic.gd")

const SHADOW := Color(0.05, 0.04, 0.08, 0.30)


static func foot_px(d: Dictionary) -> Vector2:
	return Vector2(float(int(d.get("w", 1))) * G.CELL, float(int(d.get("h", 1))) * G.CELL)


static func hit_r(d: Dictionary) -> float:
	var f := foot_px(d)
	return maxf(f.x, f.y) * 0.5 + 2.0


static func feature_r(d: Dictionary) -> float:
	var f := foot_px(d)
	if String(d.get("shape", "")) == "circle" or String(d.get("shape", "")) == "badge":
		return maxf(8.0, float(d.get("r", 20.0)))
	return maxf(8.0, minf(f.x, f.y) * 0.42)


# 園區用：長條型（8×2 的長頸鹿、鱷魚…）把長邊壓到「特徵大小的 3.2 倍」，
# 臉才讀得出來；圓身動物維持 1:1，跟盤面上看到的是同一隻。
static func squash_of(d: Dictionary) -> Vector2:
	var f := foot_px(d)
	var lim := feature_r(d) * 3.2
	return Vector2(minf(1.0, lim / maxf(f.x, 1.0)), minf(1.0, lim / maxf(f.y, 1.0)))


static func zoo_size(d: Dictionary) -> Vector2:
	return foot_px(d) * squash_of(d)


static func zoo_hit_r(d: Dictionary) -> float:
	var s := zoo_size(d)
	return maxf(s.x, s.y) * 0.5 + 2.0


# 展示節奏：從 part_db 既有欄位推導（hold＝會抓／丟的動物、w×h＝體型、flock＝群居）
# v6.9：從 zoo_ui 搬到這裡，讓園區與「擺放中的候選動物」共用同一套個性來源。
static func tempo_of(id: String, d: Dictionary) -> Dictionary:
	var eff := String(d.get("eff", ""))
	var look: Dictionary = d.get("look", {})
	var area := int(d.get("w", 1)) * int(d.get("h", 1))
	var speed := 40.0
	var lo := 0.8
	var hi := 1.8
	if d.has("hold"):
		var h := clampf(float(d["hold"]), 0.1, 1.0)
		speed = lerpf(74.0, 24.0, h)          # hold 越短＝越急
		lo = 0.30 + h * 0.5
		hi = 0.75 + h * 1.1
	elif area <= 1:
		speed = 54.0
		lo = 0.45
		hi = 1.1
	else:
		speed = clampf(56.0 / float(area) * 1.6, 14.0, 52.0)
		lo = 0.6 + float(area) * 0.28
		hi = 1.4 + float(area) * 0.5
	var jumpy := String(d.get("region", "")) == "sky" or eff == "hop" or id in ["crab", "kangaroo", "rabbit", "frog"]
	var flock := eff == "flock" or int(look.get("flock", 0)) > 0
	return {
		"speed": speed, "rest_lo": lo, "rest_hi": hi,
		"hop_freq": (8.5 + float(area) * 0.6) if jumpy else 0.0,
		"hop_amp": (5.0 + float(area) * 1.5) if jumpy else 0.0,
		"flock": flock,
	}


# 畫一隻動物（中心在原點）。dim＝被選取時的其他動物壓暗由呼叫端的 modulate 負責，這裡不動顏色。
static func draw_portrait(ci: CanvasItem, d: Dictionary, t: float) -> void:
	var look: Dictionary = d.get("look", {})
	var col: Color = d.get("color", Color("#c9cede"))
	var shape := String(d.get("shape", "circle"))
	var sk := ART.sprite_kind(d)
	var f := foot_px(d)
	var fr := feature_r(d)

	# 貼圖型：影子＋手繪圖（待機圖）
	if sk != "":
		var w := ART.sprite_width(sk, f.x)
		ci.draw_circle(Vector2(w * 0.06, f.y * 0.42), w * 0.30, SHADOW)
		ART.sprite(ci, sk, "idle", w)
		return

	match shape:
		"rect":
			var pts := PG.bar_points(d, Vector2.ZERO, 0)
			var off := PackedVector2Array()
			for p in pts:
				off.append((p as Vector2) + Vector2(4, 4))
			ci.draw_colored_polygon(off, SHADOW)
			ART.back(ci, look, Vector2.ZERO, fr, col, t)
			COMIC.poly(ci, pts, col, 4.0)
			ci.draw_circle(Vector2(-fr * 0.42, -fr * 0.46), fr * 0.16, COMIC.CREAM)
			_capsule_fade(ci, pts, col)
			ART.front(ci, look, Vector2.ZERO, fr, col)
		"poly":
			var pp := PG.poly_points(d, Vector2.ZERO, 0)
			var off2 := PackedVector2Array()
			for p in pp:
				off2.append((p as Vector2) + Vector2(4, 4))
			ci.draw_colored_polygon(off2, SHADOW)
			ART.back(ci, look, Vector2.ZERO, fr, col, t)
			COMIC.poly(ci, pp, col, 4.0)
			ART.front(ci, look, Vector2.ZERO, fr, col)
		"arc":
			var g := PG.arc_points(d, Vector2.ZERO, 0, 14)
			var loop: PackedVector2Array = g["loop"]
			ART.back(ci, look, Vector2.ZERO, fr, col, t)
			COMIC.poly(ci, loop, col, 4.0)
			ART.front(ci, look, Vector2.ZERO, fr, col)
		"rotor":
			_rotor(ci, d, col, look, fr, t)
		"field":
			_plate(ci, f, Color(col.r, col.g, col.b, 0.26), col)
			if int(look.get("flock", 0)) > 0:
				ART.flock(ci, look, Vector2(-f.x * 0.30, 0), Vector2(f.x * 0.30, 0),
					String(d.get("region", "sky")), t, minf(f.x, f.y) * 0.16)
			ART.back(ci, look, Vector2.ZERO, fr, col, t)
			ART.front(ci, look, Vector2.ZERO, fr, col)
		"zone":
			_plate(ci, f, Color(col.r, col.g, col.b, 0.55), col)
			ci.draw_circle(Vector2(0, f.y * 0.18), minf(f.x, f.y) * 0.26, Color(0.05, 0.04, 0.10, 0.55))
			ART.back(ci, look, Vector2.ZERO, fr, col, t)
			ART.front(ci, look, Vector2(0, -f.y * 0.10), fr, col)
		_:
			var r := maxf(8.0, float(d.get("r", 20.0)))
			ci.draw_circle(Vector2(4, 5), r + 4.0, SHADOW)
			ART.back(ci, look, Vector2.ZERO, r, col, t)
			COMIC.disc(ci, Vector2.ZERO, r, col, 4.0)
			ci.draw_circle(Vector2(-r * 0.42, -r * 0.46), r * 0.18, COMIC.CREAM)
			ART.front(ci, look, Vector2.ZERO, r, col)


# 長條型：靠兩端加一點內縮陰影，膠囊看起來有厚度
static func _capsule_fade(ci: CanvasItem, pts: PackedVector2Array, col: Color) -> void:
	var xs := 9999.0
	var xe := -9999.0
	for p in pts:
		xs = minf(xs, (p as Vector2).x)
		xe = maxf(xe, (p as Vector2).x)
	if xe - xs < 12.0:
		return
	ci.draw_line(Vector2(xe - 8.0, -3.0), Vector2(xe - 8.0, 3.0), col.darkened(0.22), 3.0)
	ci.draw_line(Vector2(xs + 8.0, -3.0), Vector2(xs + 8.0, 3.0), col.darkened(0.22), 3.0)


static func _plate(ci: CanvasItem, f: Vector2, fill: Color, edge: Color) -> void:
	var r := Rect2(-f * 0.5, f)
	COMIC.rrect(ci, r, 9.0, fill)
	COMIC.rrect_outline(ci, r, 9.0, edge.darkened(0.25), 3.0)
	# 四角的短斜線，像場地牌的邊界記號
	for sx in [-1.0, 1.0]:
		for sy in [-1.0, 1.0]:
			var c := Vector2(sx * (f.x * 0.5 - 7.0), sy * (f.y * 0.5 - 7.0))
			ci.draw_line(c, c + Vector2(-sx * 5.0, 0), COMIC.INK, 2.0)
			ci.draw_line(c, c + Vector2(0, -sy * 5.0), COMIC.INK, 2.0)


static func _rotor(ci: CanvasItem, d: Dictionary, col: Color, look: Dictionary, fr: float, t: float) -> void:
	var rr := maxf(10.0, PG.rotor_radius(d))
	var hh := maxf(6.0, PG.rotor_height(d))
	ci.draw_circle(Vector2(4, 5), rr + 3.0, SHADOW)
	COMIC.disc(ci, Vector2.ZERO, rr, col.lightened(0.10), 4.0)
	# 轉盤輻條（慢慢轉，讓觀眾看得出這是一顆會轉的零件）
	for k in 6:
		var a := t * 0.5 + TAU * float(k) / 6.0
		ci.draw_line(Vector2.ZERO, Vector2(cos(a), sin(a)) * rr * 0.92, Color(1, 1, 1, 0.35), 2.0)
	COMIC.disc(ci, Vector2.ZERO, rr * 0.30, COMIC.INK, 0.0)
	ci.draw_circle(Vector2(0, -hh * 0.1), maxf(6.0, fr * 0.7), col)
	ART.back(ci, look, Vector2(0, -hh * 0.1), fr * 0.9, col, t)
	ART.front(ci, look, Vector2(0, -hh * 0.1), fr * 0.9, col)
