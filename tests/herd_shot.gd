extends Node2D

# v4.63 犰狳地盤截圖：陸地夥伴 3 隻（沒有小牌）→ 4 隻（犰狳左上角洋紅「接+2」）
#   godot --path <proj> res://tests/herd_shot.tscn

const DB = preload("res://scripts/v4/part_db.gd")
var OUT := ProjectSettings.globalize_path("res://shots/")

var vp: SubViewport
var game: Node2D


func _ready() -> void:
	vp = SubViewport.new()
	vp.size = Vector2i(720, 1280)
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(vp)
	game = load("res://Game.tscn").instantiate()
	vp.add_child(game)
	await _frames(6)
	game.start_run("nail")
	await _frames(4)
	game.level = 1
	game._start_level()
	game.intro_t = 0.0
	game.message_t = 0.0
	var b = game.board
	b.reset()
	game.coins.clear()
	game._seed_slots()
	var land: Vector2i = DB.region_rows_of("land")
	b.place("armadillo", 4, land.x + 3, 0)
	b.place("armadillo", 20, land.x + 9, 0)
	b.place("hedgehog", 10, land.x + 3, 0)
	await _frames(6)
	await _save("v4_63_herd_off")
	b.place("elephant", 14, land.x + 9, 0)
	await _frames(6)
	await _save("v4_63_herd_on")
	get_tree().quit()


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _save(name: String) -> void:
	await RenderingServer.frame_post_draw
	var img := vp.get_texture().get_image()
	img.save_png(OUT + name + ".png")
	print("saved ", name)
