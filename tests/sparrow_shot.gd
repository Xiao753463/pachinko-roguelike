extends Node2D

# v4.86 麻雀貼圖驗收截圖：場上收翅／張翅／被打到＋手上抓著＋卡面圖示
#   godot --path <proj> res://tests/sparrow_shot.tscn   （不可加 headless）

const OUT := "C:/Users/User/Doubao/chats/2026-12-14/new-chat/pachinko-roguelike/shots/"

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
	await _frames(4)
	game.start_run("flock")
	game.state = "build"
	game.intro_t = 0.0
	await _frames(6)
	var b = game.board
	b.place("sparrow", 4, 4, 0)
	b.place("sparrow", 9, 4, 0)
	b.place("sparrow", 14, 4, 0)
	b.place("elephant", 4, 11, 0)
	b.place("hedgehog", 12, 11, 0)
	await _frames(8)
	# 手動指定三隻的狀態：第 1 隻永遠收翅、第 2 隻張翅、第 3 隻剛被打到
	var t := Time.get_ticks_msec()
	for p in b.parts:
		if String(p["id"]) != "sparrow":
			continue
		var ci := int(p["cell_x"]) if p.has("cell_x") else 0
		p["idx"] = ci
	for i in 3:
		var p: Dictionary = _nth_sparrow(i)
		if p.is_empty():
			continue
		p["hit_t"] = -999999
	_nth_sparrow(1)["idx"] = -100000          # 相位讓第 2 隻固定張翅
	_nth_sparrow(2)["hit_t"] = t              # 第 3 隻剛被打到
	game.queue_redraw()
	await _frames(3)
	await _save("v4_86_sparrow_board")
	# 手牌：抓一隻麻雀在手上（半透明 ghost）
	game.hand.append({"id": "sparrow", "placed": false, "part": -1})
	game.drag_idx = game.hand.size() - 1
	game.drag_rot = 0
	game.drag_cell = Vector2i(7, 19)
	game.drag_valid = true
	game.queue_redraw()
	await _frames(4)
	await _save("v4_86_sparrow_ghost")
	get_tree().quit()


func _nth_sparrow(n: int) -> Dictionary:
	var k := 0
	for p in game.board.parts:
		if String(p["id"]) == "sparrow":
			if k == n:
				return p
			k += 1
	return {}


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _save(name: String) -> void:
	await RenderingServer.frame_post_draw
	var img := vp.get_texture().get_image()
	img.save_png(OUT + name + ".png")
	print("saved ", name, " ", img.get_size())