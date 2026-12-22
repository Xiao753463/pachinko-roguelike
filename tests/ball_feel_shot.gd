extends Node2D

# v4.69 圓仔手感：圖鑑球種頁截圖（hover 第一張＝圓仔）
#   godot --path <proj> res://tests/ball_feel_shot.tscn

var OUT := ProjectSettings.globalize_path("res://shots/")

var vp: SubViewport
var game: Node2D


func _ready() -> void:
	vp = SubViewport.new()
	vp.size = Vector2i(720, 1430)
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(vp)
	game = load("res://Game.tscn").instantiate()
	vp.add_child(game)
	await _frames(6)
	game.start_run("nail")
	await _frames(4)
	game.codex_back = "select"
	game.codex_tab = 1
	game.state = "codex"
	game.hover_codex = 0
	game.queue_redraw()
	await _frames(8)
	await _save("v4_69_ball_feel")
	get_tree().quit()


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _save(name: String) -> void:
	await RenderingServer.frame_post_draw
	var img := vp.get_texture().get_image()
	img.save_png(OUT + name + ".png")
	print("saved ", name)
