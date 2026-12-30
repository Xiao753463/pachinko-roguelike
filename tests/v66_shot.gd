extends Node2D

# v6.6 驗收截圖：零件放置改成「無縫連續座標＋零間距貼邊」
#   godot --path <proj> res://tests/v66_shot.tscn -- [out=資料夾]
# 兩張圖：
#   v66_flush   一排夥伴用「貼著不重疊」的連續座標排開（含跨區、貼外牆），旁邊放下一個會滑開的預覽位置
#   v66_gap     同一批夥伴退回舊的格子間距當對照（看得出新舊密度差）

const G = preload("res://scripts/v4/geom.gd")
const DB = preload("res://scripts/v4/part_db.gd")
const PG = preload("res://scripts/v4/part_geom.gd")

var out := ProjectSettings.globalize_path("res://shots/")
var vp: SubViewport
var game: Node2D


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("out="):
			out = a.substr(4).trim_suffix("/") + "/"
	vp = SubViewport.new()
	vp.size = Vector2i(720, 1430)
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(vp)
	game = load("res://Game.tscn").instantiate()
	vp.add_child(game)
	await _frames(6)
	game.start_run("nail")
	game.level = 2
	game._start_level()
	game.intro_t = 0.0
	game.message_t = 0.0
	await _frames(20)
	await _flush_row()
	await _save("v66_flush")
	await _grid_row()
	await _save("v66_grid")
	get_tree().quit()


# 沿著陸地中間一列，把 5 隻夥伴「貼著」排開：每隻都用圓半徑相加 + 0.5px 的連續座標
func _flush_row() -> void:
	var b = game.board
	b.reset()
	game.hand.clear()
	game.message = ""
	var ids := ["armadillo", "armadillo", "armadillo", "armadillo", "armadillo"]
	var y: float = G.FY0 + 20.0 * G.CELL
	var x: float = G.FX0 + 3.0 * G.CELL
	var r := PG.radius_of(DB.def("armadillo"))
	for id in ids:
		b.place_free(String(id), Vector2(x, y), 0)
		x += r * 2.0 + 0.5        # 貼邊：只留 0.5px 的 PUSH_EPS
	# 一隻轉 45 度貼在旁邊，證明形狀輪廓也能貼
	b.place_free("hippo", Vector2(G.FX0 + 4.0 * G.CELL, y + 5.0 * G.CELL), 0)
	b.place_free("turtle", Vector2(G.FX0 + 9.0 * G.CELL, y + 5.0 * G.CELL), 45)
	# 貼著左外牆與底線（夾回邊界後就黏在牆上）
	b.place_free("lion", Vector2(G.FX0 + 40.0, G.FY0 + 30.0 * G.CELL), 0)
	await _frames(20)


# 對照：同樣五隻，但用舊的格子中心排開（間距一格）
func _grid_row() -> void:
	var b = game.board
	b.reset()
	game.hand.clear()
	game.message = ""
	var y: float = G.FY0 + 20.0 * G.CELL
	for k in 5:
		b.place_free("armadillo", Vector2(G.FX0 + float(3 + k * 3) * G.CELL, y), 0)
	b.place_free("hippo", Vector2(G.FX0 + 4.0 * G.CELL, y + 5.0 * G.CELL), 0)
	b.place_free("turtle", Vector2(G.FX0 + 9.0 * G.CELL, y + 5.0 * G.CELL), 45)
	b.place_free("lion", Vector2(G.FX0 + 40.0, G.FY0 + 30.0 * G.CELL), 0)
	await _frames(20)


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _save(name: String) -> void:
	game.queue_redraw()
	game.overlay.queue_redraw()
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	vp.get_texture().get_image().save_png(out + name + ".png")
	print("saved " + name)
