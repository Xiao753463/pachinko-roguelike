extends Node2D

# v4.90 驗收：三種情境的小豬彈跳（普通／燃燒／碰撞）
#   godot --path <proj> --fixed-fps 60 res://tests/pig_gifs.tscn   （不可加 headless）

const ROOT := "C:/Users/User/Doubao/chats/2026-12-14/new-chat/pachinko-roguelike/shots/"
const BDB = preload("res://scripts/v4/ball_db.gd")

var vp: SubViewport
var game: Node2D
var n := 0
var tag := ""


func _ready() -> void:
	await _pass("plain", "basic", Vector2(300, 320), Vector2(420, 30), "")
	await _pass("fire", "ember", Vector2(300, 320), Vector2(420, 30), "")
	await _pass("hit", "basic", Vector2(390, 300), Vector2(0, 520), "hedgehog")
	print("done")
	get_tree().quit()


func _pass(name: String, btype: String, pos: Vector2, vel: Vector2, part: String) -> void:
	tag = name
	var out := ROOT + "_gif_" + name + "/"
	DirAccess.make_dir_recursive_absolute(out)
	for f in DirAccess.get_files_at(out):
		if f.ends_with(".png"):
			DirAccess.remove_absolute(out + f)
	n = 0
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
	if part != "":
		game.board.place(part, 16, 22, 0)
	# 先讓火焰珠有引信／留下痕跡的條件都成立，直接丟
	var ball = game.balls.spawn(pos, vel, BDB.tint(btype), 0, {}, btype)
	game.queue_redraw()
	var last := pos
	for k in 110:
		await get_tree().process_frame
		await _shot(out)
		if is_instance_valid(ball):
			last = ball.global_position
			print("POS %s %d %d %d %d %d %d" % [name, n,
				int(last.x), int(last.y),
				int(rad_to_deg(ball.rotation)),
				int(ball.linear_velocity.x), int(ball.linear_velocity.y)])
		else:
			print("POS %s %d %d %d 0 0 0" % [name, n, int(last.x), int(last.y)])
	await _frames(2)
	vp.queue_free()
	await _frames(3)


func _shot(out: String) -> void:
	await RenderingServer.frame_post_draw
	var img := vp.get_texture().get_image()
	img.save_png("%sframe_%03d.png" % [out, n])
	n += 1


func _frames(k: int) -> void:
	for i in k:
		await get_tree().process_frame