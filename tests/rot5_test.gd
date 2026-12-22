extends Node2D

# v4.78：所有會「轉向」的動物都能 360 度自由轉，而且一次 5 度
#   godot --headless --fixed-fps 120 --path . res://tests/rot5_test.tscn

const DB = preload("res://scripts/v4/part_db.gd")
const G = preload("res://scripts/v4/geom.gd")
const PG = preload("res://scripts/v4/part_geom.gd")

var game: Node2D
var fails := 0


func _ready() -> void:
	game = load("res://Game.tscn").instantiate()
	add_child(game)
	await _frames(2)
	game.start_run("nail")
	game.state = "build"
	game.intro_t = 0.0
	await _frames(4)

	# ---- 1) Q／E（手牌抓著）一次 5 度 ----
	game.drag_idx = 0
	game.drag_rot = 0
	game._rotate_step(1)
	_check("hand_step_cw_5", game.drag_rot == 5)
	game._rotate_step(-1)
	_check("hand_step_ccw_5", game.drag_rot == 0)

	# ---- 2) 連續 72 次剛好繞一圈（360 度全向、沒有被夾在 90 度） ----
	game.drag_idx = 0
	game.drag_rot = 0
	var ok_full := true
	for i in 72:
		game._rotate_step(1)
		if game.drag_rot != (i + 1) * 5 % 360:
			ok_full = false
	_check("full_turn_72_steps", ok_full and game.drag_rot == 0)
	game.drag_rot = 355
	game._rotate_step(1)
	_check("wrap_355_to_0", game.drag_rot == 0)
	game.drag_idx = -1

	# ---- 3) 盤面上已放好的零件（move 路徑）也一樣 5 度 ----
	var b = game.board
	var land: Vector2i = DB.region_rows_of("land")
	var idx: int = b.place("hedgehog", 4, land.x + 2, 0)
	game.move_idx = idx
	game.move_rot = 0
	game.move_origin = Vector2i(4, land.x + 2)
	game._rotate_step(1)
	_check("board_step_cw_5", game.move_rot == 5)
	game._rotate_step(-1)
	_check("board_step_ccw_5", game.move_rot == 0)
	game.move_idx = -1

	# ---- 4) 所有「有轉向」的動物：360 度都能轉、面向跟著轉、佔格算得出來 ----
	var dir_eff := ["catch", "charge", "leap", "disp", "burst"]
	var checked := 0
	var bad_face: Array = []
	var bad_foot: Array = []
	for id in DB.PARTS.keys():
		var d: Dictionary = DB.def(String(id))
		var directional := false
		if String(d.get("eff", "")) in dir_eff:
			directional = true
		if d.has("aim") or d.has("face_deg") or d.has("hop_cells"):
			directional = true
		if not directional:
			continue
		checked += 1
		for rot in range(0, 360, 5):
			var f: Vector2i = PG.foot(d, rot)
			if f.x < 1 or f.y < 1 or f.x > G.COLS or f.y > G.ROWS:
				bad_foot.append("%s@%d=%s" % [id, rot, f])
				break
			# 面向必須連續跟著 rot 走（face_deg 是資料上的固定偏移）
			var want := deg_to_rad(float(rot) + float(d.get("face_deg", 0.0)))
			var want_v := Vector2(0.0, -1.0).rotated(want)
			var got: Vector2 = game.balls.face_vec({"rot": rot}, d)
			if got.distance_to(want_v) > 0.0001:
				bad_face.append("%s@%d" % [id, rot])
				break
	_check("directional_animals_found", checked >= 12)
	_check("face_follows_rot", bad_face.is_empty())
	_check("foot_ok_all_angles", bad_foot.is_empty())

	# ---- 5) 大象 355 度：象鼻幾乎朝上、偏左 5 度 ----
	var ed: Dictionary = DB.def("elephant")
	var ev: Vector2 = game.balls.face_vec({"rot": 355}, ed)
	_check("elephant_355_near_up", ev.distance_to(Vector2(-0.0872, -0.9962)) < 0.01)

	# ---- 6) 斜擺佔格在 5 度刻度上也成立（大象 5 度就有 mask） ----
	var em := PG.cell_mask(DB.def("elephant"), 5)
	_check("elephant_mask_at_5deg", em.size() > 0 and em.size() < 64)

	print("checked directional animals = ", checked)
	print("RESULT ", "OK" if fails == 0 else "FAIL(%d)" % fails)
	get_tree().quit()


func _check(name: String, ok: bool) -> void:
	if ok:
		print("CHECK ", name, " OK")
	else:
		fails += 1
		print("CHECK ", name, " FAIL")


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame