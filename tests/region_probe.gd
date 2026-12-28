extends SceneTree

# 區域盤面佔用統計：每區有幾隻動物、佔掉幾格（設計格 w×h）、最大的幾隻
#   godot --headless --path . -s res://tests/region_probe.gd

const DB = preload("res://scripts/v4/part_db.gd")
const G = preload("res://scripts/v4/geom.gd")


func _init() -> void:
	print("GRID cols=%d rows=%d GS=%d design_rows=%.1f" % [G.COLS, G.ROWS, G.GS, float(G.ROWS) / float(G.GS)])
	for rg in ["sky", "land", "sea"]:
		var rr: Vector2i = DB.region_rows_of(rg)
		var rows := rr.y - rr.x
		var cells := rows * G.COLS
		print("AREA %s rows=%d..%d n=%d cells=%d pct=%.1f%%" % [rg, rr.x, rr.y - 1, rows, cells,
			100.0 * float(cells) / float(G.COLS * G.ROWS)])
		var list: Array = []
		for id in DB.PARTS.keys():
			var d: Dictionary = DB.def(String(id))
			if not DB.regions_of(String(id)).has(rg):
				continue
			if bool(d.get("hazard", false)):
				continue
			list.append([String(id), int(d.get("w", 1)), int(d.get("h", 1)),
				String(d.get("shape", "")), String(d.get("eff", ""))])
		var total := 0
		var area := 0
		var big: Array = []
		var only := 0
		for e in list:
			var a := int(e[1]) * int(e[2])
			if String(e[3]) == "zone" or String(e[4]) == "pocket":
				continue
			total += 1
			area += a
			if DB.regions_of(String(e[0])).size() == 1:
				only += 1
			if a >= 16:
				big.append("%s%dx%d" % [e[0], e[1], e[2]])
		print("OCC %s candidates=%d (pure=%d) cells=%d (%.0f%% of region, avg %.2f) big=%s" % [rg, total,
			only, area, 100.0 * float(area) / float(cells), float(area) / maxf(1.0, float(total)), str(big)])
	quit()