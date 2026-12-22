extends Node2D

# v4.72 進場截圖：盤面（含上方軌道頭部）→ 球在鳥園裡飛 → 落地後
#   godot --path . res://tests/entry_shot.tscn   → shots/v4_72_board.png / _flight.png / _landed.png

const OUT := "res://shots/"

var vp: SubViewport
var game: Node2D


func _snap(name: String) -> void:
	await RenderingServer.frame_post_draw
	var img := vp.get_texture().get_image()
	img.save_png(ProjectSettings.globalize_path(OUT + name + ".png"))
	print("saved " + name)


func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(OUT)
	vp = SubViewport.new()
	vp.size = Vector2i(720, 1430)
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(vp)
	game = load("res://Game.tscn").instantiate()
	vp.add_child(game)
	for i in 4:
		await get_tree().process_frame
	game.start_run("nail")
	game.board.reset()
	game.coins.clear()
	if "intro_t" in game:
		game.intro_t = 0.0
	game.state = "build"
	# 天空區整排、含最上面兩列（以前是禁放區的位置）都擺滿，證明真的能放
	game.board.place("sparrow", 3, 0, 0, -1)
	game.board.place("sparrow", 20, 0, 0, -1)
	game.board.place("sparrow", 24, 1, 0, -1)
	game.board.place("kingfisher", 16, 3, 0, -1)
	game.board.place("snake", 10, 14, 0, -1)
	await _snap("v4_72_board")
	var pw := 1.0
	for a0 in OS.get_cmdline_user_args():
		if String(a0).begins_with("power="):
			pw = float(String(a0).substr(6))
	game.score.begin_shot()
	game._launch(pw)
	var waited := 0
	for i in 400:
		await get_tree().physics_frame
		waited += 1
		if game.balls.balls.size() > 0:
			var b: RigidBody2D = game.balls.balls[0]
			if is_instance_valid(b) and not b.freeze and b.position.y > 430.0:
				break
	if "floaters" in game:
		game.floaters.clear()
	await _snap("v4_72_flight_p%d" % int(pw * 100.0))
	for i in 900:
		await get_tree().physics_frame
		if game.state != "flying":
			break
	await _snap("v4_72_landed")
	# 拉把瞄準狀態：力道錶與待命小豬托盤一起看
	game.state = "aim"
	game.pull = 0.6
	game.message = ""
	if "message_t" in game:
		game.message_t = 0.0
	for i in 120:
		await get_tree().physics_frame
	await _snap("v4_72_aim")
	get_tree().quit()