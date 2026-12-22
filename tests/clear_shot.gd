extends Node2D

# v4.36 全破畫面截圖（不可 --headless）：確認移除機台倍率後全破面板版面正常
#   godot --path . res://tests/clear_shot.tscn

const OUT := "res://shots/"

var vp: SubViewport
var game: Node2D


func _ready() -> void:
	vp = SubViewport.new()
	vp.size = Vector2i(720, 1430)
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(vp)
	game = load("res://Game.tscn").instantiate()
	vp.add_child(game)
	await _frames(4)
	game.start_run("nail")
	await _frames(4)
	game.level = game.LEVELS
	game.level_scores = [687, 761, 980, 1210, 1388, 1702, 2015, 2290, 3104]
	game.score.combo_best = 42
	game.state = "clear"
	await _frames(4)
	await RenderingServer.frame_post_draw
	var img := vp.get_texture().get_image()
	img.save_png(ProjectSettings.globalize_path(OUT + "v4_36_allclear.png"))
	print("saved v4_36_allclear")
	get_tree().quit()


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame
