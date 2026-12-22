extends Node2D

# 新動物／新動詞外觀截圖（需要顯示器）：每隻動物擺兩個角度，加 --debug-collisions 可以看碰撞體疊在畫面上
#   godot --path . --debug-collisions res://tests/animal_shot.tscn   → shots/<SHOT_NAME>.png

const OUT := "res://shots/"
const SHOT_NAME := "v4_48_animals"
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
	game.board.reset()
	game.coins.clear()
	var sky: Vector2i = DB.region_rows_of("sky")
	var land: Vector2i = DB.region_rows_of("land")
	var sea: Vector2i = DB.region_rows_of("sea")
	var list := [
		["bat", 1, sky.x + 2, 0], ["eagle", 6, sky.x + 1, 0], ["lion", 22, land.x + 13, 0], ["sparrow", 13, sky.x + 3, 0], ["sparrow", 16, sky.x + 3, 0],
		["elephant", 0, land.x + 1, 0], ["elephant", 8, land.x + 1, 90], ["rhino", 16, land.x + 1, 0], ["rhino", 21, land.x + 1, 90],
		["giraffe", 1, land.x + 8, 0], ["giraffe", 12, land.x + 7, 90], ["giraffe", 16, land.x + 8, 45],
		["turtle", 1, land.x + 13, 0], ["hedgehog", 22, land.x + 12, 0], ["kangaroo", 14, land.x + 15, 0],
		["penguin", 1, sea.x + 1, 0], ["penguin", 9, sea.x + 1, 180], ["urchin", 17, sea.x + 1, 0], ["urchin", 20, sea.x + 1, 0],
		["hippo", 1, sea.x + 4, 0], ["hippo", 9, sea.x + 4, 90],
	]
	for e in list:
		if not DB.PARTS.has(String(e[0])):
			continue
		var fp: Vector2i = game.board.foot(String(e[0]), int(e[3]))
		if game.board.can_place(String(e[0]), int(e[1]), int(e[2]), fp.x, fp.y):
			game.board.place(String(e[0]), int(e[1]), int(e[2]), int(e[3]), -1)
		else:
			print("SHOT no room for ", e)
	await _frames(8)
	await _save(SHOT_NAME)
	get_tree().quit()


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _save(name: String) -> void:
	await RenderingServer.frame_post_draw
	var img := vp.get_texture().get_image()
	img.save_png(ProjectSettings.globalize_path(OUT + name + ".png"))
	print("saved " + name)
