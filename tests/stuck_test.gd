extends Node2D

# 卡球規則驗證（v4.37）：推 2 次還不動 → 倒數 5 秒 → 0 分結算
#   godot --headless --path . res://tests/stuck_test.tscn   （純數值，不截圖）
#   godot --path . res://tests/stuck_test.tscn               （會截 shots/v4_37_stuck_ring.png）

const OUT := "C:/Users/User/Doubao/chats/2026-12-14/new-chat/pachinko-roguelike/shots/"

var vp: SubViewport
var game: Node2D
var b: RigidBody2D = null
var t := 0.0
var shot_done := false


func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(OUT)
	vp = SubViewport.new()
	vp.size = Vector2i(720, 1280)
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(vp)
	game = load("res://Game.tscn").instantiate()
	vp.add_child(game)
	await _frames(6)
	game.start_run("nail")
	await _frames(8)
	game.state = "roll"
	b = game.balls.spawn(Vector2(360, 640), Vector2.ZERO)
	if b == null:
		print("SPAWN_FAIL")
		get_tree().quit()
		return
	b.freeze = true
	b.gravity_scale = 0.0
	print("SPAWN ok")


func _process(delta: float) -> void:
	t += delta
	if t > 9.0:
		var alive := 0
		var settled := true
		if b != null and is_instance_valid(b):
			alive = 1
			settled = bool(b.get_meta("settled"))
		print("RESULT alive_ball=%d settled=%s shot_score=%d" % [alive, str(settled),
			int(game.score.shot_total)])
		get_tree().quit()
		return
	if b == null or not is_instance_valid(b):
		return
	# 固定不動（模擬卡死在零件上）：每幀把速度歸零
	b.linear_velocity = Vector2.ZERO
	if not shot_done and t > 3.2:
		shot_done = true
		_shot()
	if int(t * 1000) % 1000 < 20:
		print("t=%.2f nudge=%d stuck=%.2f settled=%s" % [t, int(b.get_meta("nudge")),
			float(b.get_meta("stuck")), str(b.get_meta("settled"))])


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _shot() -> void:
	if DisplayServer.get_name() == "headless":
		return
	await _save("v4_37_stuck_ring")


func _save(name: String) -> void:
	await RenderingServer.frame_post_draw
	var img := vp.get_texture().get_image()
	img.save_png(OUT + name + ".png")
	print("saved ", name)
