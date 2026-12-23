extends Node2D

# 麻雀被球砸到的 GIF 素材：逐幀存 PNG（720×1430），再用 Pillow 合成 GIF
#   godot --path <proj> --fixed-fps 60 res://tests/sparrow_gif.tscn   （不可加 headless）

const OUT := "C:/Users/User/Doubao/chats/2026-12-14/new-chat/pachinko-roguelike/shots/_gif/"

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
	game.start_run("flock")
	game.state = "build"
	game.intro_t = 0.0
	await _frames(6)
	var b = game.board
	var i1: int = b.place("sparrow", 17, 5, 0)
	var i2: int = b.place("sparrow", 21, 5, 0)
	var p: Dictionary = b.parts[i1]
	var ctr: Vector2 = b.raw_center_of(p)
	game.queue_redraw()
	await _frames(6)
	# 球從正上方落下，約 0.2 秒砸在麻雀頭上（旁邊那隻會一起拍翅）
	game.balls.spawn(ctr + Vector2(0, -110), Vector2(0, 520))
	game.queue_redraw()
	# 抓 60 幀（1.0 秒）
	for k in 62:
		await get_tree().process_frame
		await _shot()
	print("frames=", n, " ctr=", ctr)
	get_tree().quit()


func _shot() -> void:
	await RenderingServer.frame_post_draw
	var img := vp.get_texture().get_image()
	img.save_png("%sframe_%03d.png" % [OUT, n])
	n += 1


func _frames(k: int) -> void:
	for i in k:
		await get_tree().process_frame