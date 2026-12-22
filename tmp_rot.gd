extends SceneTree

# 臨時：斜擺佔格改成「實際輪廓」後，大象每個角度的佔格數與可放位置
const DB = preload("res://scripts/v4/part_db.gd")
const G = preload("res://scripts/v4/geom.gd")
const PG = preload("res://scripts/v4/part_geom.gd")

func _init() -> void:
	var game = load("res://Game.tscn").instantiate()
	get_root().add_child(game)
	await process_frame
	await process_frame
	game.start_run("nail")
	game.state = "build"
	game.intro_t = 0.0
	var board = game.board
	var land: Vector2i = DB.region_rows_of("land")
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var ids := ["hedgehog", "turtle", "kangaroo", "lion", "rhino", "giraffe", "duck", "croc"]
	for k in 10:
		var id: String = ids[k % ids.size()]
		for attempt in 40:
			var fp0: Vector2i = board.foot(id, 0)
			var cx0 := rng.randi_range(0, G.COLS - fp0.x)
			var cy0 := rng.randi_range(land.x, land.y - fp0.y)
			if board.can_place(id, cx0, cy0, fp0.x, fp0.y, -1, 0) and DB.region_fits(id, cy0, fp0.y):
				board.place(id, cx0, cy0, 0)
				break
	print("parts=", board.parts.size())
	var d: Dictionary = DB.def("elephant")
	for r in [0, 15, 30, 45, 60, 75, 90]:
		var fp: Vector2i = board.foot("elephant", r)
		var mask := PG.cell_mask(d, r)
		var cells := mask.size() if not mask.is_empty() else fp.x * fp.y
		var cnt := 0
		for cy in range(0, G.ROWS - fp.y + 1):
			for cx in range(0, G.COLS - fp.x + 1):
				if board.can_place("elephant", cx, cy, fp.x, fp.y, -1, r) and DB.region_fits("elephant", cy, fp.y):
					cnt += 1
		print("rot=%3d foot=%s cells=%d spots=%d" % [r, fp, cells, cnt])
	quit()