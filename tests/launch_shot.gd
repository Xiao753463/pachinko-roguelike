extends Node2D

# v6.1 發射軌跡驗收：連續截圖，確認球是「往左上先升後降」
#   godot --path . res://tests/launch_shot.tscn   → shots/launch_seq/*.png

const OUT := "res://shots/launch_seq/"
const SHOT_W := 720
const SHOT_H := 1430         # 整張 720x1430，事後再裁上方軌跡區

var vp: SubViewport
var game: Node2D


func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(OUT)
	for f in DirAccess.get_files_at(OUT):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(OUT + f))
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
	game.state = "build"
	game.score.begin_shot()
	# 讓鏡頭往下移到軌道頭部
	if game.cam:
		game.cam.position = Vector2(360, 715)
	game._launch(1.0)
	var n := 0
	for i in 240:
		await get_tree().physics_frame
		if i % 2 == 0 and n < 120:
			await RenderingServer.frame_post_draw
			var img := vp.get_texture().get_image()
			img.save_png(OUT + "f%03d.png" % n)
			n += 1
	print("SHOT DONE n=", n)
	get_tree().quit()
