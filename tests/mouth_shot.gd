extends Node2D

# v4.71 發射口截圖：球剛離開洞口、洞口禁放區看得見
#   godot --path . res://tests/mouth_shot.tscn   → shots/v4_71_mouth.png

const OUT := "res://shots/"
const SHOT_NAME := "v4_71_mouth"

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
	for i in 4:
		await get_tree().process_frame
	game.start_run("nail")
	game.board.reset()
	game.coins.clear()
	if "intro_t" in game:
		game.intro_t = 0.0
	game.state = "build"
	# 洞口外最近的合法位置擺一隻，看得出球是從禁放區外面才碰到東西
	game.board.place("kingfisher", 17, 4, 0, -1)
	game.board.place("sparrow", 8, 1, 0, -1)
	game.board.place("snake", 10, 14, 0, -1)
	game.score.begin_shot()
	game._launch(1.0)
	for i in 400:
		await get_tree().physics_frame
		if game.balls.balls.size() > 0:
			var b: RigidBody2D = game.balls.balls[0]
			if is_instance_valid(b) and b.position.x < 600.0:
				break
	if "floaters" in game:
		game.floaters.clear()
	await RenderingServer.frame_post_draw
	var img := vp.get_texture().get_image()
	img.save_png(ProjectSettings.globalize_path(OUT + SHOT_NAME + ".png"))
	print("saved " + SHOT_NAME)
	get_tree().quit()