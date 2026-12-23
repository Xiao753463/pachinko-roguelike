extends Node2D

# 基本豬貼圖＋擠壓變形驗收：丟一顆基本珠進盤面，逐幀存 PNG
#   godot --path <proj> --fixed-fps 60 res://tests/pig_gif.tscn   （不可加 headless）

const OUT := "C:/Users/User/Doubao/chats/2026-12-14/new-chat/pachinko-roguelike/shots/_pig/"

var vp: SubViewport
var game: Node2D
var n := 0


func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(OUT)
	for f in DirAccess.get_files_at(OUT):
		if f.ends_with(".png"):
			DirAccess.remove_absolute(OUT + f)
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
	await _frames(6)
	# 正中央丟一顆基本珠，讓它砸在刺蝟上（看得到拉長／壓扁＋撞擊擠壓）
	game.board.place("hedgehog", 16, 22, 0)
	var ball = game.balls.spawn(Vector2(390, 470), Vector2(0, 300))
	game.queue_redraw()
	for k in 70:
		await get_tree().process_frame
		await _shot()
		if is_instance_valid(ball):
			print("POS ", n, " ", int(ball.global_position.x), " ", int(ball.global_position.y),
				" ", int(ball.linear_velocity.x), " ", int(ball.linear_velocity.y))
	print("frames=", n)
	get_tree().quit()


func _shot() -> void:
	await RenderingServer.frame_post_draw
	var img := vp.get_texture().get_image()
	img.save_png("%sframe_%03d.png" % [OUT, n])
	n += 1


func _frames(k: int) -> void:
	for i in k:
		await get_tree().process_frame