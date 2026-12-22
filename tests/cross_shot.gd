extends Node2D

# v4.70 跨區動物外觀截圖（每個區域各擺一隻，看得到兩種模式的不同造型與擺位）
#   godot --path . res://tests/cross_shot.tscn   → shots/v4_70_cross.png

const OUT := "res://shots/"
const SHOT_NAME := "v4_70_cross"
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
	# 關掉開場字幕與浮字，讓動物本人清楚露臉
	if "intro_t" in game:
		game.intro_t = 0.0
	game.state = "build"
	var list := [
		# 天空
		["kingfisher", 2, 2, 0], ["duck", 10, 2, 0], ["kingfisher", 16, 2, 0],
		# 陸地
		["croc", 2, 12, 0], ["frog", 14, 12, 0], ["hermit", 2, 17, 0],
		["otter", 14, 17, 0], ["duck", 2, 22, 0], ["croc", 14, 22, 0],
		# 海洋
		["frog", 2, 29, 90], ["kingfisher", 12, 29, 0], ["croc", 20, 29, 0],
		["otter", 2, 33, 0], ["hermit", 12, 33, 0], ["duck", 20, 33, 0],
	]
	for e in list:
		if not DB.PARTS.has(String(e[0])):
			continue
		var id := String(e[0])
		var fp: Vector2i = game.board.foot(id, int(e[3]))
		if game.board.can_place(id, int(e[1]), int(e[2]), fp.x, fp.y):
			game.board.place(id, int(e[1]), int(e[2]), int(e[3]), -1)
		else:
			print("SHOT no room for ", e)
	if "floaters" in game:
		game.floaters.clear()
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