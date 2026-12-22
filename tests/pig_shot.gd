extends Node2D

# 小豬彈珠截圖（v4.42）：12 種小豬並排，大尺寸＋盤面尺寸＋圖示尺寸＋旋轉，存到 shots/pig_shot.png
const PIG = preload("res://scripts/v4/pig_art.gd")
const BDB = preload("res://scripts/v4/ball_db.gd")
const COMIC = preload("res://scripts/v4/comic.gd")

var font: Font


func _ready() -> void:
	font = load("res://assets/ui_font.otf")
	get_window().size = Vector2i(720, 1430)
	queue_redraw()
	for i in 6:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	img.save_png(ProjectSettings.globalize_path("res://shots/pig_shot.png"))
	print("saved pig_shot")
	get_tree().quit()


func _draw() -> void:
	draw_rect(Rect2(0, 0, 720, 1430), Color("#2a2350"), true)
	var ids: Array = [BDB.BASIC] + BDB.SPECIALS
	for i in ids.size():
		var id := String(ids[i])
		var col := i % 3
		var row := i / 3
		var cx := 120.0 + float(col) * 240.0
		var cy := 110.0 + float(row) * 290.0
		COMIC.rrect(self, Rect2(cx - 112, cy - 92, 224, 276), 16.0, Color("#3b3270"))
		# 大圖（r=46）
		PIG.draw_pig(self, Vector2(cx, cy + 10), 46.0, id)
		# 盤面尺寸（r=球種半徑）、托盤尺寸（13）、旋轉 60° 的盤面尺寸
		PIG.draw_pig(self, Vector2(cx - 68, cy + 118), BDB.radius(id), id)
		PIG.draw_pig(self, Vector2(cx, cy + 118), 13.0, id)
		PIG.draw_pig(self, Vector2(cx + 66, cy + 118), BDB.radius(id), id, deg_to_rad(60.0))
		COMIC.ctext(self, font, cx, cy + 172, "%s・%s" % [BDB.pig_name(id), String(BDB.def(id)["name"])],
			15, COMIC.CREAM, 0.0)
