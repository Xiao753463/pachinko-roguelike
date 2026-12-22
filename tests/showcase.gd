extends Node2D

# 零件型錄截圖：把每一類零件都擺上去，用來檢查比例、形狀、分類與分層
#   godot --path <proj> res://tests/showcase.tscn

const OUT := "res://shots/"
const SHOT_NAME := "v4_48_showcase"
const DB = preload("res://scripts/v4/part_db.gd")
const G = preload("res://scripts/v4/geom.gd")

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

	# v4.39：每隻動物依自己的區域（空／陸／海）自動排進第一個放得下的格子
	for id in DB.card_ids():
		var fp: Vector2i = game.board.foot(String(id), 0)
		var rows: Vector2i = DB.region_rows(String(id))
		var done := false
		for cy in range(rows.x, rows.y - fp.y + 1):
			for cx in range(0, G.COLS - fp.x + 1):
				if game.board.can_place(String(id), cx, cy, fp.x, fp.y):
					game.board.place(String(id), cx, cy, 0, -1)
					done = true
					break
			if done:
				break
		if not done:
			print("SHOWCASE no room for ", id)

	await _frames(6)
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
