extends Node2D

# v4.67 抗爭道具第二批截圖：圖鑑道具頁（32 件，滑過一張）、道具架放新道具
#   godot --path <proj> res://tests/relic_codex_shot.tscn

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
	game.codex_back = "select"
	game.codex_tab = 2
	game.state = "codex"
	game.hover_codex = 13
	game.queue_redraw()
	await _frames(6)
	await _save("v4_67_codex_relics")
	# 道具架：6 格放第二批
	game.state = "build"
	game.level = 4
	game._start_level()
	game.intro_t = 0.0
	game.message_t = 0.0
	game.relic_slots = 6
	for id in ["herd_flag", "hoof_stamp", "swivel_chair", "life_ring", "golden_trough", "coin_vault"]:
		game.add_relic(id)
	game.relic_fx.clear()
	await _frames(6)
	await _save("v4_67_hud_relics")
	get_tree().quit()


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _save(name: String) -> void:
	await RenderingServer.frame_post_draw
	var img := vp.get_texture().get_image()
	img.save_png(OUT + name + ".png")
	print("saved ", name)
