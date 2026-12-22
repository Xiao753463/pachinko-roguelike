extends Node2D

# v4.76 大象貼圖截圖（需要顯示器）：待機／噴射各一張，順便放大看細節
#   godot --path . res://tests/elephant_shot.tscn

const OUT := "res://shots/"
const DB = preload("res://scripts/v4/part_db.gd")

var vp: SubViewport
var game: Node2D


func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(OUT)
	vp = SubViewport.new()
	vp.size = Vector2i(720, 1430)
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(vp)
	game = load("res://Game.tscn").instantiate()
	vp.add_child(game)
	await _frames(4)
	game.start_run("nail")
	game.state = "build"
	game.intro_t = 0.0
	game.board.reset()
	game.coins.clear()
	var land: Vector2i = DB.region_rows_of("land")
	var ei: int = game.board.place("elephant", 8, land.x + 2, 0)
	var ei2: int = game.board.place("elephant", 18, land.x + 10, 90)
	await _frames(6)
	var ctr: Vector2 = game.board.rect_of(game.board.parts[ei]).get_center()
	await _save_crop("v4_76_elephant_idle", ctr)
	# 噴射狀態
	game.board.parts[ei]["fire_ms"] = Time.get_ticks_msec()
	game.board.parts[ei2]["fire_ms"] = Time.get_ticks_msec()
	await _frames(2)
	await _save_crop("v4_76_elephant_fire", ctr)
	await _save_full("v4_76_elephant_board")
	get_tree().quit()


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _save_crop(name: String, ctr: Vector2) -> void:
	await RenderingServer.frame_post_draw
	var img := vp.get_texture().get_image()
	var r := Rect2i(int(ctr.x) - 130, int(ctr.y) - 110, 260, 220)
	r = r.intersection(Rect2i(0, 0, 720, 1430))
	var sub := img.get_region(r)
	sub.resize(int(sub.get_width() * 2.2), int(sub.get_height() * 2.2), Image.INTERPOLATE_LANCZOS)
	sub.save_png(ProjectSettings.globalize_path(OUT + name + ".png"))
	print("saved " + name)


func _save_full(name: String) -> void:
	await RenderingServer.frame_post_draw
	var img := vp.get_texture().get_image()
	img.save_png(ProjectSettings.globalize_path(OUT + name + ".png"))
	print("saved " + name)