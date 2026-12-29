extends Node2D

# v6.4 驗收截圖：自由落體的球撞到屋頂圓弧會沿著外框滑，不會穿出去
#   跑法：godot --fixed-fps 120 --path . res://tests/roof_shot.tscn
#   產出 shots/roof_seq/f###.png（每 4 物理幀 1 張＝30fps）

const SHOT_W := 720
const SHOT_H := 1430
const DIR := "res://shots/roof_seq/"
const BDB = preload("res://scripts/v4/ball_db.gd")
const G = preload("res://scripts/v4/geom.gd")

var vp: SubViewport
var game: Node2D


func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(DIR)
	for f in DirAccess.get_files_at(DIR):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(DIR + f))
	vp = SubViewport.new()
	vp.size = Vector2i(SHOT_W, SHOT_H)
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
	if game.cam:
		game.cam.position = Vector2(360, 715)
	game.state = "build"
	for i in 3:
		await get_tree().process_frame
	# 三顆球同時往上丟，分別撞左肩、弧頂、右肩
	var plan := [
		[Vector2(230, 760), Vector2(-900, -2150)],
		[Vector2(378, 700), Vector2(0, -2200)],
		[Vector2(540, 760), Vector2(900, -2150)],
	]
	game.balls.clear_all()
	for p in plan:
		var b: RigidBody2D = game.balls.spawn(p[0], p[1], BDB.tint("basic"), 0, {}, "basic")
		for c in b.body_entered.get_connections():
			b.body_entered.disconnect(c["callable"])
	var n := 0
	for i in 300:
		await get_tree().physics_frame
		if i % 4 == 0 and n < 110:
			await RenderingServer.frame_post_draw
			vp.get_texture().get_image().save_png("%sf%03d.png" % [DIR, n])
			n += 1
	print("ROOF SHOT %d 張" % n)
	get_tree().quit()
