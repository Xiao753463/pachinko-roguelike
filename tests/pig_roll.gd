extends Node2D

# v4.90 驗收：基本珠貼圖會隨球體旋轉（滾動）＋撞擊時擠壓
#   godot --path <proj> --fixed-fps 60 res://tests/pig_roll.tscn   （不可加 headless）

const OUT := "C:/Users/User/Doubao/chats/2026-12-14/new-chat/pachinko-roguelike/shots/_pigroll/"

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
	# 斜向丟球，撞釘子後會真的滾起來，看得到豬頭轉
	var ball = game.balls.spawn(Vector2(300, 300), Vector2(430, 120))
	game.queue_redraw()
	for k in 80:
		await get_tree().process_frame
		await _shot()
		if is_instance_valid(ball):
			print("POS ", n, " ", int(ball.global_position.x), " ", int(ball.global_position.y),
				" ", int(rad_to_deg(ball.rotation)), " ", int(ball.linear_velocity.x), " ",
				int(ball.linear_velocity.y))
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