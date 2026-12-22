extends Node

# v4.70 跨區動物的實戰檢查：把 6 隻動物直接擺上盤面，打幾顆球看能力有沒有真的觸發
# godot --headless --fixed-fps 120 --path . "res://tests/cross_play.tscn"

const DB = preload("res://scripts/v4/part_db.gd")
const G = preload("res://scripts/v4/geom.gd")

const IDS := ["croc", "frog", "hermit", "kingfisher", "otter", "duck"]

# 每一種「區域 × 動物」都要擺一隻，兩種模式才都跑到：[id, 區域, 旋轉]
const SPOTS := [
	["croc", "land", 0], ["croc", "sea", 0],
	["frog", "land", 180], ["frog", "sea", 90],
	["hermit", "land", 0],
	["kingfisher", "sky", 0], ["kingfisher", "sea", 0],
	["otter", "land", 0], ["otter", "sea", 0],
	["duck", "sky", 0], ["duck", "land", 0], ["duck", "sea", 0],
]

var game: Node2D = null
var t := 0.0
const DT := 1.0 / 120.0
var balls_run := 0
const BALLS_WANT := 4
var seen := []


func _ready() -> void:
	game = load("res://Game.tscn").instantiate()
	add_child(game)
	await get_tree().process_frame
	game.debug = true
	game.start_run("nail")
	game.target = 1e9          # 不要中途被判過關／失敗，專心看能力
	_place_all()
	_run()


func _place_all() -> void:
	# 每種區域組合各擺一隻，位置挑「離盤面中央、離該區下緣最近」的空格（球一定會經過）
	for spot in SPOTS:
		var id := String(spot[0])
		var rg := String(spot[1])
		var rot := int(spot[2])
		var rr: Vector2i = DB.region_rows_of(rg)
		var fp: Vector2i = game.board.foot(id, rot)
		var cands: Array = []
		for cy in range(rr.x, rr.y - fp.y + 1):
			for cx in range(0, G.COLS - fp.x + 1, G.GS):
				if _in_launcher(cx, cy, fp):
					continue
				if not game.board.can_place(id, cx, cy, fp.x, fp.y):
					continue
				var d := absf(float(cx) - float(G.COLS) * 0.45) + absf(float(cy) - float(rr.y) * 0.70) * 0.6
				cands.append({"cx": cx, "cy": cy, "d": d})
		cands.sort_custom(func(a, b): return float(a["d"]) < float(b["d"]))
		if cands.size() > 0:
			var c: Dictionary = cands[0]
			var idx: int = game.board.place(id, int(c["cx"]), int(c["cy"]), rot)
			print("PLACE %s %s rot=%d at (%d,%d) idx=%d" % [id, rg, rot, int(c["cx"]), int(c["cy"]), idx])
		else:
			print("!! 放不下 %s %s" % [id, rg])


# 避開發射通道與弧線（右上角那一塊）
func _in_launcher(cx: int, cy: int, fp: Vector2i) -> bool:
	if cy < 6 * G.GS and cx + fp.x > G.COLS - 8 * G.GS:
		return true
	return false


func _run() -> void:
	var last_state := ""
	var stuck_t := 0.0
	var shots := 0
	while t < 900.0:
		if game.state == "build":
			game.fire()
			shots += 1
			print("FIRE %d ball=%d parts=%d" % [shots, game.ball_index + 1, game.board.part_count()])
		elif game.state == "shop" or game.state == "over" or game.state == "clear":
			print("DONE state=%s level_score=%d" % [game.state, int(game.level_score)])
			break
		if game.state == last_state:
			stuck_t += DT
		else:
			last_state = game.state
			stuck_t = 0.0
		if stuck_t > 60.0:
			print("!! STUCK state=%s" % game.state)
			break
		await get_tree().physics_frame
		t += DT
	_report()
	print("SEEN %s" % str(seen))
	print("END t=%.0f state=%s level_score=%d" % [t, game.state, int(game.level_score)])
	get_tree().quit()


func _report() -> void:
	for p in game.board.parts:
		if not game.board.alive(p):
			continue
		var id := String(p["id"])
		if not IDS.has(id):
			continue
		var note := ""
		match id:
			"frog":
				note = "hops=%d" % int(p.get("hops", 0))
			"hermit":
				note = "shelled=%s" % str(p.get("shelled", false))
			"otter":
				note = "coins=%d" % int(game.part_coin.get(int(p["idx"]), 0))
		if note != "":
			print("  %s %s" % [id, note])
			if not seen.has(id + ":" + note.split("=")[0]):
				seen.append(id + ":" + note.split("=")[0])
	print("  COINS total=%d taken=%d" % [game.coin_total, game.coin_taken])