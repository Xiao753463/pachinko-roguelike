extends Node

# v4.51 盤面夥伴搬動／園方鐵樁回歸測試（headless，直接呼叫 _on_press／_pointer_move／_on_release）：
#   move_<id>_<rot>_q<n>   每隻動物 × 多個旋轉角，本輪可派數 n = 1／0 時都要搬得動
#                          （舊版 place_left = 0 時搬動一律彈回原位）
#   covered_mid            老鷹（上層 3×3 光環）整個蓋住的麻雀等小動物點得到、搬得動
#   covered_bottom         大象（中層 3×2）整個蓋住的穿越帶動物點得到、搬得動
#   stone_over_bottom      壓著鐵樁的下層穿越帶／洞口仍搬得動，鐵樁留在原地
#   stone_locked           點／拖鐵樁：不會進入搬動、位置不變、有「拔不動」提示
#   stone_rotate           按著鐵樁按 Q／E／R 也轉不動
#   stone_replace          v4.54 起實體動物不能蓋上鐵樁；鐵樁撞碎後那格就能放
#   tray_drag              球種托盤底下的海洋夥伴：按住拖走搬得動；輕點仍只看說明
#   rot_invalid_drop       搬動中轉角度、放到不合法位置 → 夥伴放回原位，不會消失
#   stale_release          放開事件遺失、直接按下一隻 → 上一隻放回原位

const G = preload("res://scripts/v4/geom.gd")
const DB = preload("res://scripts/v4/part_db.gd")
const PG = preload("res://scripts/v4/part_geom.gd")

var game: Node2D = null
var board = null
var fails := 0
var total := 0


func _check(name: String, ok: bool, info: String = "") -> void:
	total += 1
	if not ok:
		fails += 1
	print("CHECK %s %s %s" % [name, "OK" if ok else "FAIL", info])


func _ready() -> void:
	game = load("res://Game.tscn").instantiate()
	add_child(game)
	await get_tree().process_frame
	game.start_run("nail")
	await get_tree().process_frame
	board = game.board
	game.intro_t = 0.0
	game.ban_rects = []

	var rots := [0, 15, 45, 90, 135, 180, 270]
	for id in DB.card_ids():
		for rot in rots:
			for q in [1, 0]:
				_move_case(String(id), int(rot), int(q))
	_covered_mid()
	_covered_bottom()
	_stone_over_bottom()
	_stone_locked()
	_stone_replace()
	_tray_drag()
	_rot_invalid_drop()
	_stale_release()
	print("RESULT %s (%d/%d)" % ["OK" if fails == 0 else "FAIL", total - fails, total])
	get_tree().quit()


func _fresh() -> void:
	game.move_idx = -1
	game.drag_idx = -1
	board.reset()
	game.state = "build"
	game.place_left = 1
	game.message = ""
	game.message_t = 0.0


func _move(pos: Vector2) -> void:
	if game.has_method("_pointer_move"):
		game._pointer_move(pos)
	else:
		game._drag_update(pos)
		game._update_hover(pos)


# 模擬一次拖曳：按下 → 移動兩步 → 放開
func _drag(from: Vector2, to: Vector2) -> void:
	game._on_press(from)
	_move(from.lerp(to, 0.5))
	_move(to)
	game._on_release(to)


func _foot(id: String, rot: int) -> Vector2i:
	return board.foot(id, rot)


func _fits(id: String, cx: int, cy: int, rot: int, ignore := -1) -> bool:
	var fp := _foot(id, rot)
	if String(DB.def(id)["shape"]) == "zone" and cy != G.ROWS - fp.y:
		return false
	return board.can_place(id, cx, cy, fp.x, fp.y, ignore, rot)


# 找一個放得下的格子；avoid 內的矩形（格座標）要避開
func _spot(id: String, rot: int, ignore := -1, avoid := Rect2i(), prefer_x := 6) -> Vector2i:
	var fp := _foot(id, rot)
	var xs: Array = []
	for dx in G.COLS:
		for sgn in [1, -1]:
			var x: int = prefer_x + dx * sgn
			if x >= 0 and x <= G.COLS - fp.x and not xs.has(x):
				xs.append(x)
	for y in range(0, G.ROWS - fp.y + 1):
		for x in xs:
			if avoid.size != Vector2i.ZERO and avoid.intersects(Rect2i(x, y, fp.x, fp.y)):
				continue
			if _fits(id, x, y, rot, ignore):
				return Vector2i(x, y)
	return Vector2i(-1, -1)


func _center(idx: int) -> Vector2:
	return board.raw_center_of(board.parts[idx])


func _target_pos(id: String, cell: Vector2i, rot: int) -> Vector2:
	return board.center_at(id, cell.x, cell.y, rot)


func _at(idx: int, cell: Vector2i) -> bool:
	var p: Dictionary = board.parts[idx]
	if not board.alive(p) or int(p["cx"]) != cell.x or int(p["cy"]) != cell.y:
		return false
	# 斜擺時只佔實際輪廓蓋到的格子，邊界框左上角那格可能是空的（v4.77），所以整份佔格都要對上：
	# 該佔的格子每一格都登記成牠，而且沒有殘留在別的地方
	var cells: Array = board.cells_of(p)
	var grid: Dictionary = board.occ[int(p["layer"])]
	for c in cells:
		if int(grid.get(c, -1)) != idx:
			return false
	return not cells.is_empty() and grid.values().count(idx) == cells.size()


# 搬一隻已放好的夥伴到另一個合法位置
func _move_case(id: String, rot: int, q: int) -> void:
	_fresh()
	var c := _spot(id, rot)
	var name := "move_%s_%d_q%d" % [id, rot, q]
	if c.x < 0:
		print("  skip %s (no spot)" % name)
		return
	var idx: int = board.place(id, c.x, c.y, rot)
	var fp := _foot(id, rot)
	var dst := _spot(id, rot, idx, Rect2i(c.x - 1, c.y, fp.x + 2, fp.y), c.x + fp.x + 3)
	if dst.x < 0:
		print("  skip %s (no dest)" % name)
		return
	game.place_left = q
	var from := _center(idx)
	game._on_press(from)
	var grabbed: bool = game.move_idx == idx
	_move(from.lerp(_target_pos(id, dst, rot), 0.5))
	_move(_target_pos(id, dst, rot))
	game._on_release(_target_pos(id, dst, rot))
	_check(name, grabbed and _at(idx, dst) and int(board.parts[idx]["rot"]) == rot,
		"from=%s to=%s grabbed=%s now=(%d,%d)" % [str(c), str(dst), str(grabbed),
		int(board.parts[idx]["cx"]), int(board.parts[idx]["cy"])])


func _covered_mid() -> void:
	_fresh()
	game.place_left = 0
	var eagle: int = board.place("eagle", 4, 0, 0)
	var e: Dictionary = board.parts[eagle]
	# 找一隻空區中層 1×1 動物放在老鷹光環正中間
	var small := ""
	for id in DB.card_ids():
		var d: Dictionary = DB.def(String(id))
		if String(d.get("region", "")) == "sky" and int(d["layer"]) == DB.L_MID and _foot(String(id), 0) == Vector2i(2, 2):
			small = String(id)
			break
	var sc := Vector2i(int(e["cx"]) + int(e["cw"]) / 2 - 1, int(e["cy"]) + int(e["ch"]) / 2 - 1)
	var si: int = board.place(small, sc.x, sc.y, 0)
	var dst := Vector2i(sc.x + 10, sc.y)
	_drag(_center(si), _target_pos(small, dst, 0))
	_check("covered_mid", _at(si, dst) and _at(eagle, Vector2i(int(e["cx"]), int(e["cy"]))),
		"small=%s at=(%d,%d)" % [small, int(board.parts[si]["cx"]), int(board.parts[si]["cy"])])


func _covered_bottom() -> void:
	_fresh()
	game.place_left = 0
	var el: int = board.place("elephant", 8, 14, 0)
	var e: Dictionary = board.parts[el]
	# 蝸牛（陸地下層 3×1 穿越帶）完全塞在大象底下
	var sn := "snail"
	var fp := _foot(sn, 0)
	var sc := Vector2i(int(e["cx"]), int(e["cy"]))
	var si := -1
	if fp.x <= int(e["cw"]) and fp.y <= int(e["ch"]):
		si = board.place(sn, sc.x, sc.y, 0)
	var dst := Vector2i(sc.x, sc.y + 8)
	if si < 0:
		_check("covered_bottom", false, "snail bigger than elephant")
		return
	_drag(_center(si), _target_pos(sn, dst, 0))
	_check("covered_bottom", _at(si, dst), "at=(%d,%d)" % [int(board.parts[si]["cx"]), int(board.parts[si]["cy"])])


func _stone_over_bottom() -> void:
	for id in ["sardine", "clam"]:
		_fresh()
		game.place_left = 0
		var c := _spot(id, 0, -1, Rect2i(), 4)
		var bi: int = board.place(id, c.x, c.y, 0)
		var ctr := _center(bi)
		var scx := int((ctr.x - G.FX0) / G.CELL) - 1
		var scy := int((ctr.y - G.FY0) / G.CELL) - 1
		var st: int = board.place_seed("stone", scx, scy)
		var dst := _spot(id, 0, bi, Rect2i(c.x - 1, c.y, 8, 4), c.x + 8)
		_drag(ctr, _target_pos(id, dst, 0))
		_check("stone_over_bottom_%s" % id, _at(bi, dst) and board.alive(board.parts[st])
			and int(board.parts[st]["cx"]) == scx and int(board.parts[st]["cy"]) == scy,
			"at=(%d,%d) dst=%s" % [int(board.parts[bi]["cx"]), int(board.parts[bi]["cy"]), str(dst)])


func _stone_locked() -> void:
	_fresh()
	var st: int = board.place_seed("stone", 10, 16)
	var from := _center(st)
	var fl0: int = game.floaters.size()
	game._on_press(from)
	var no_grab: bool = game.move_idx < 0
	var msg_ok: bool = String(game.message).contains("鐵樁") and game.floaters.size() > fl0
	# 按著鐵樁按旋轉鍵：沒有在搬，旋轉函式不會動到它
	game._rotate_step(1)
	game._rotate()
	_move(from + Vector2(200, 0))
	game._on_release(from + Vector2(200, 0))
	var p: Dictionary = board.parts[st]
	var still: bool = board.alive(p) and int(p["cx"]) == 10 and int(p["cy"]) == 16 and int(p["rot"]) == 0
	_check("stone_locked", no_grab and msg_ok and still, "grab=%d msg=%s" % [game.move_idx, game.message])
	# 輕點（沒拖動）也不會觸發點一下轉 45°
	game._on_press(from)
	game._on_release(from)
	_check("stone_rotate", int(board.parts[st]["rot"]) == 0 and int(board.parts[st]["cx"]) == 10)
	# 游標：停在鐵樁上是「禁止」游標
	game._update_hover(from)
	_check("stone_cursor", game._cursor_shape == Input.CURSOR_FORBIDDEN, "cursor=%d" % game._cursor_shape)


func _stone_replace() -> void:
	_fresh()
	var st: int = board.place_seed("stone", 10, 16)
	var id := ""
	for k in DB.card_ids():
		var d: Dictionary = DB.def(String(k))
		if String(d.get("region", "")) == "land" and int(d["layer"]) == DB.L_MID:
			id = String(k)
			break
	var blocked: bool = not _fits(id, 10, 16, 0)
	board.damage_peg(st, 99)
	var ok_after: bool = _fits(id, 10, 16, 0)
	_check("stone_replace", blocked and ok_after and not board.alive(board.parts[st]), id)


func _tray_drag() -> void:
	_fresh()
	game.place_left = 0
	var dot: Vector2 = game._ball_dot_pos(game.ball_index + 1)
	var id := "sardine"
	var fp := _foot(id, 0)
	var cx := int((dot.x - G.FX0) / G.CELL) - fp.x / 2
	var cy := int((dot.y - G.FY0) / G.CELL) - fp.y / 2
	if not _fits(id, cx, cy, 0):
		_check("tray_drag", false, "cannot place under tray (%d,%d)" % [cx, cy])
		return
	var si: int = board.place(id, cx, cy, 0)
	# 輕點：只看說明，不拿起
	game._update_hover(dot)
	game._on_press(dot)
	var tap_ok: bool = game.hover_ball >= 0 and game.move_idx < 0
	game._on_release(dot)
	tap_ok = tap_ok and _at(si, Vector2i(cx, cy))
	_check("tray_tap_info", tap_ok)
	var dst := Vector2i(4, cy - 2)
	_drag(dot, _target_pos(id, dst, 0))
	_check("tray_drag", _at(si, dst), "at=(%d,%d)" % [int(board.parts[si]["cx"]), int(board.parts[si]["cy"])])


func _rot_invalid_drop() -> void:
	_fresh()
	game.place_left = 0
	# 長頸鹿（4×1）橫躺在陸地最下面兩列：搬動中轉 90° 變直的，原位會伸進海洋區 → 新角度放不回原位
	var id := "giraffe"
	var c := Vector2i(2, G.REGION_SEA_START * G.GS - 2)
	var gi: int = board.place(id, c.x, c.y, 0)
	var from := _center(gi)
	# v6.6：區域改用「形狀中心」判斷，直的長頸鹿中心還在陸地就合法；
	# 這裡用禁放區（海洋最上面幾列）讓「新角度放不回原位」，驗的是放回機制本身
	game.ban_rects = [Rect2(2, G.REGION_SEA_START * G.GS, 4, 3)]
	game._on_press(from)
	game._rotate()
	_move(Vector2(G.FX0 + 30, G.FY0 + 20))   # 天空區：陸地動物中心不在陸地 → 不合法
	game._on_release(Vector2(G.FX0 + 30, G.FY0 + 20))
	var p: Dictionary = board.parts[gi]
	_check("rot_invalid_drop", _at(gi, c) and int(p["rot"]) == 0,
		"now=(%d,%d) rot=%d" % [int(p["cx"]), int(p["cy"]), int(p["rot"])])
	game.ban_rects = []


func _stale_release() -> void:
	_fresh()
	game.place_left = 0
	var a: int = board.place("elephant", 2, 20, 0)
	var b: int = board.place("elephant", 14, 22, 0)
	game._on_press(_center(a))
	_move(_center(a) + Vector2(60, 40))
	# 沒有放開就按下一隻
	game._on_press(_center(b))
	var dst := _spot("elephant", 0, b, Rect2i(14, 22, 6, 4), 2)
	_move(_target_pos("elephant", dst, 0))
	game._on_release(_target_pos("elephant", dst, 0))
	_check("stale_release", _at(a, Vector2i(2, 20)) and _at(b, dst),
		"a=(%d,%d) b=(%d,%d)" % [int(board.parts[a]["cx"]), int(board.parts[a]["cy"]),
		int(board.parts[b]["cx"]), int(board.parts[b]["cy"])])

