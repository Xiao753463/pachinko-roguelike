extends Node2D

# v4.45 接住再丟截圖：袋鼠、猴子、螃蟹各接住一顆小豬的瞬間（需要顯示器）
#   godot --path . res://tests/catch_shot.tscn   → shots/v4_45_catch.png

const OUT := "res://shots/"
const DB = preload("res://scripts/v4/part_db.gd")
const BDB = preload("res://scripts/v4/ball_db.gd")

var vp: SubViewport
var game: Node2D


func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(OUT)
	vp = SubViewport.new()
	vp.size = Vector2i(720, 1280)
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(vp)
	game = load("res://Game.tscn").instantiate()
	vp.add_child(game)
	await _frames(4)
	game.start_run("nail")
	game.board.reset()
	game.coins.clear()
	var land: Vector2i = DB.region_rows_of("land")
	var sea: Vector2i = DB.region_rows_of("sea")
	var spots := [["kangaroo", 4, land.x + 10], ["monkey", 15, land.x + 6], ["crab", 10, sea.x + 3]]
	var bm = game.balls
	for s in spots:
		var idx: int = game.board.place(String(s[0]), int(s[1]), int(s[2]), 0)
		var d: Dictionary = DB.def(String(s[0]))
		var long_d: Dictionary = d.duplicate()
		long_d["hold"] = 30.0   # 截圖用：接住久一點
		var b = bm.spawn(game.board.center_of(game.board.parts[idx]) + Vector2(0, -40), Vector2.ZERO,
			BDB.tint("basic"), 0, {}, "basic")
		bm._catch_late(b, idx, long_d)
	await _frames(30)
	await _save("v4_45_catch")
	get_tree().quit()


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _save(name: String) -> void:
	await RenderingServer.frame_post_draw
	var img := vp.get_texture().get_image()
	img.save_png(ProjectSettings.globalize_path(OUT + name + ".png"))
	print("saved " + name)
