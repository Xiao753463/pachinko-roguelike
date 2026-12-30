extends Node

# 放置規則回歸測試（headless）：
#   godot --headless --fixed-fps 120 --path . "res://tests/place_rule_test.tscn"
#   box_*       外框：每隻動物、每 15 度，外框包住碰撞體，每一側的空白都不到一格；中心就是碰撞體的中心
#   rhino_*     犀牛 225 度可以貼著陸區上緣放（玩家回報），再往上一格就不行
#   spin_*      點一下轉 45 度，連點 8 下回到原位，形狀中心最多差半格
#   solid       所有會碰撞的動物兩兩、各種角度：放得下的位置，碰撞體都沒有插在一起
#   l5_*        第 5 關真實盤面：斜柵欄左上可以放（玩家用 2×2 的犰狳回報「看起來有空位卻放不進去」；犰狳改 4×4 後的對應見 _test_level5）
#   armadillo_* 犰狳佔 4×4、碰撞半徑不變、緊鄰不重疊；round_same 其他圓形動物佔格不變
#   adjacent_*  只是相鄰、沒有共用格子，不能被當成重疊（舊版因浮點誤差，換個座標結果就不同）
#   overlap_*   真的重疊還是要擋
#   reason_*    place_check 回報的原因、擋路索引、格子
#   agree       can_place 跟 place_check 每一格答案都一樣
#   pierce_*    斜放長條（動物與設施）每 15 度：放得下的位置，兩邊碰撞體都沒有插在一起
#   ban_*       封鎖線（禁放區）：只看真正佔用的格子，空角碰到可以放；點一下旋轉、轉向後放回原位也不能轉進去
#   pocket_*    終點站動物（落點固定貼底列）拖到手牌區放開＝不放，正常放到底列照舊
#   occ_*       斜放長條放置／搬動／旋轉／收回手牌後，佔格表沒有殘留

const G = preload("res://scripts/v4/geom.gd")
const DB = preload("res://scripts/v4/part_db.gd")
const PG = preload("res://scripts/v4/part_geom.gd")

var game: Node2D = null
var board = null
var fails := 0
var total := 0


func _check(name: String, ok: bool, info: String = "") -> void:
	total += 1
	if not ok:
		fails += 1
	print("CHECK %s %s %s" % [name, "OK" if ok else "FAIL", info])


func _why(id: String, cx: int, cy: int, rot: int = 0, bans: Array = []) -> Dictionary:
	var fp: Vector2i = board.foot(id, rot)
	return board.place_check(id, cx, cy, fp.x, fp.y, -1, rot, bans)


func _ready() -> void:
	game = load("res://Game.tscn").instantiate()
	add_child(game)
	await get_tree().process_frame
	game.start_run("nail")
	await get_tree().process_frame
	board = game.board
	_test_box()
	_test_rhino()
	_test_spin_in_place()
	_test_solid()
	_test_armadillo()
	_test_level5()
	_test_adjacent()
	_test_overlap()
	_test_reasons()
	_test_agree()
	_test_pierce()
	_test_occ()
	_test_ban_cells()
	_test_ban_rotate()
	_test_pocket_to_hand()
	print("RESULT %s (%d/%d)" % ["OK" if fails == 0 else "FAIL", total - fails, total])
	get_tree().quit()


# 碰撞體相對中心的範圍（像素）：直接量 collider_polys 的頂點，不用 PG.box 自己的結果
func _extent(id: String, rot: int) -> Rect2:
	var d: Dictionary = DB.def(id)
	var r := Rect2()
	var first := true
	for q in PG.collider_polys(d, int(d["w"]), int(d["h"]), rot):
		for v in q:
			r = Rect2(v, Vector2.ZERO) if first else r.expand(v)
			first = false
	return r


func _test_box() -> void:
	for id in DB.PARTS.keys():
		var sid := String(id)
		var d: Dictionary = DB.def(sid)
		if not PG.has_collider(d):
			continue
		var out := 0.0     # 形狀伸出外框最多幾像素
		var gap := 0.0     # 單側空白最多幾格
		var off := 0.0
		for rot in range(0, 360, 15):
			board.reset()
			var p: Dictionary = board.parts[board.place(sid, 9, 20, rot)]
			var r: Rect2 = board.raw_rect_of(p)
			var e := _extent(sid, rot)
			e.position += (board.bodies[int(p["idx"])] as Node2D).position   # 真正掛上去的碰撞體在哪
			off = maxf(off, board.raw_center_of(p).distance_to((board.bodies[int(p["idx"])] as Node2D).position))
			for s in [e.position.x - r.position.x, e.position.y - r.position.y, r.end.x - e.end.x, r.end.y - e.end.y]:
				out = maxf(out, -float(s))
				gap = maxf(gap, float(s) / G.CELL)
		_check("box_%s" % sid, out <= PG.BOX_TOL + 0.01 and gap < 1.0 and off < 0.01, "out=%.2fpx gap=%.2f格" % [out, gap])


func _test_rhino() -> void:
	board.reset()
	var top: int = DB.region_rows_of("land").x
	var fp: Vector2i = board.foot("rhino", 225)
	_check("rhino_foot", fp == Vector2i(6, 3), str(fp))
	_check("rhino_edge_ok", bool(_why("rhino", 9, top, 225)["ok"]))
	var r: Dictionary = _why("rhino", 9, top - 1, 225)
	_check("rhino_over", r["reason"] == "region" and r["cells"].size() == 6, str(r))
	# 走玩家的流程：指標放在界線上（三角形平邊貼著界線）就放得下
	_fresh_input([])
	game.hand[0] = {"id": "rhino", "placed": false, "part": -1, "rot": 225, "spent": 0}
	game.drag_idx = 0
	game.drag_rot = 225
	game._drag_update(Vector2(G.FX0 + 12.0 * G.CELL, G.FY0 + float(top) * G.CELL + 2.0))
	_check("rhino_drag", game.drag_valid and game.drag_region_ok and game.drag_cell == Vector2i(9, top), str(game.drag_cell))
	var placed: bool = game._place_held()
	var i := int(game.hand[0]["part"])
	# v6.6：不再吸回格子線，形狀中心就落在指標位置（界線 + 2px 讓三角形平邊貼界線）
	_check("rhino_place", placed and absf(board.raw_center_of(board.parts[i]).y - (G.FY0 + float(top) * G.CELL + 2.0)) < 0.01)
	_fresh_input([])


func _test_spin_in_place() -> void:
	for id in ["rhino", "bat", "snake", "turtle", "giraffe", "elephant", "hippo", "hamster", "crab", "armadillo"]:
		_fresh_input([])
		var row: int = {"sky": 6, "land": 22, "sea": 36}[DB.region_of(id)]
		var i: int = board.place(id, 10, row, 0)
		var p: Dictionary = board.parts[i]
		var from: Vector2 = board.raw_center_of(p)
		var far := 0.0
		for k in 8:
			# 點在身體上（形狀中心可能剛好在邊上）
			var cells: Array = board.cells_of(p)
			var c: Vector2i = cells[cells.size() / 2]
			_tap_twice(G.cell_center(float(c.x), float(c.y), 1.0, 1.0))
			var dv: Vector2 = (board.raw_center_of(p) - from) / G.CELL
			far = maxf(far, maxf(absf(dv.x), absf(dv.y)))
		_check("spin_%s" % id, int(p["rot"]) == 0 and far <= 0.51 and board.raw_center_of(p).distance_to(from) < 0.01,
			"rot=%d far=%.2f格 end=%.2f" % [int(p["rot"]), far, board.raw_center_of(p).distance_to(from)])
	_fresh_input([])


func _test_solid() -> void:
	var worst := 0.0
	var who := ""
	var n := 0
	var ids := ["rhino", "bat", "snake", "elephant", "hippo", "turtle", "crab", "hamster", "lion", "armadillo"]
	for a in ids:
		for ra in [0, 30, 45, 135, 225]:
			board.reset()
			var pa: Dictionary = board.parts[board.place(a, 10, 20, ra)]
			var mine := PG.collider_polys(DB.def(a), int(pa["cw"]), int(pa["ch"]), ra)
			for b in ids:
				for rb in [0, 45, 150, 225]:
					var fp: Vector2i = board.foot(b, rb)
					var other := PG.collider_polys(DB.def(b), fp.x, fp.y, rb)
					var ctr := PG.pivot(DB.def(b), rb)
					for cy in range(20 - fp.y, 20 + int(pa["ch"]) + 1):
						for cx in range(10 - fp.x, 10 + int(pa["cw"]) + 1):
							# 區域不是這項要測的，直接查重疊
							var cells: Array = board.cells_at(cx, cy, fp.x, fp.y, PG.cell_mask(DB.def(b), rb))
							var hits: Dictionary = board._blockers(DB.L_MID, cells, -1, true)
							if hits.is_empty():
								board._shape_blockers(hits, b, cx, cy, fp.x, fp.y, rb, -1, true)
							if not hits.is_empty():
								continue
							n += 1
							var dep := PG.overlap_depth(mine, other, board.center_at(b, cx, cy, rb) - board.raw_center_of(pa))
							if dep > worst:
								worst = dep
								who = "%s%d+%s%d" % [a, ra, b, rb]
	_check("solid", worst <= PG.OVERLAP_TOL, "allowed=%d worst=%.1fpx %s" % [n, worst, who])


func _test_level5() -> void:
	# 犰狳佔格從 2×2 放大成 4×4（使用者決定：圓心留在格線交點，不跟左牆夾出窄縫）後的對應：
	#   舊 (0,17) 圓心 (1,18)、舊 (0,18) 圓心 (1,19)：圓心 x 最小變成 2，這兩個位置沒有了
	#   最接近的 (0,20) 圓心 (2,22)：右下角那格碰到柵欄佔的 (3,23)，擋下（畫面上還有約 10 px，是放大佔格的代價）
	#   柵欄旁最近的可放位置：(5,17) 在右上、(8,22) 在右下
	# v5.4：三區改成各 14 列（陸地 14–27），柵欄整組往上跳 4 列（19 → 23），左下角已無 4×4 空間
	for at in [Vector2i(5, 17), Vector2i(8, 22)]:
		game.level = 5
		game._start_level()
		var fence := {}
		for p in board.parts:
			if String(p["id"]) == "fence":
				fence = p
		_check("l5_fence", not fence.is_empty() and int(fence["cx"]) == 1 and int(fence["cy"]) == 23 and int(fence["rot"]) == 150)
		# 走玩家的流程：抓著手牌裡的犰狳 → 移到那一格 → 放下
		game.hand[0] = {"id": "armadillo", "placed": false, "part": -1, "rot": 0, "spent": 0}
		game.place_left = 5
		game.drag_idx = 0
		game.drag_rot = 0
		game._drag_update(board.center_at("armadillo", at.x, at.y, 0))
		var cell_ok: bool = game.drag_cell == at
		var valid: bool = game.drag_valid
		var n: int = board.part_count()
		var placed: bool = game._place_held()
		_check("l5_armadillo_%d_%d" % [at.x, at.y], cell_ok and valid and placed and board.part_count() == n + 1)
		game.drag_idx = -1
	game.level = 5
	game._start_level()
	var near: Dictionary = _why("armadillo", 0, 20)
	_check("l5_armadillo_0_20_blocked", String(near["reason"]) == "hazard" and near["cells"] == [Vector2i(3, 23)], str(near))
	# 2×2 的刺蝟：玩家當初回報的兩個位置，座標不變
	for y in [17, 18]:
		_check("l5_hedgehog_0_%d" % y, bool(_why("hedgehog", 0, y)["ok"]))
	# 擋下的位置離柵欄多遠：4×4 的四個角是空的，碰撞縫最多一格多一點（實測 23 px）
	var fc := {}
	for p in board.parts:
		if String(p["id"]) == "fence":
			fc = p
	var bar := PG.bar_points(DB.def("fence"), board.raw_center_of(fc), int(fc["rot"]))
	var far := 0.0
	for cy in range(16, 26):
		for cx in range(0, 8):
			var w: Dictionary = _why("armadillo", cx, cy)
			if String(w["reason"]) != "hazard" or w["blockers"] != [int(fc["idx"])]:
				continue
			var c: Vector2 = board.center_at("armadillo", cx, cy, 0)
			var gap := INF
			for i in bar.size():
				gap = minf(gap, Geometry2D.get_closest_point_to_segment(c, bar[i], bar[(i + 1) % bar.size()]).distance_to(c))
			far = maxf(far, gap - PG.radius_of(DB.def("armadillo")))
	_check("l5_blocked_near", far < G.CELL * 1.25, "最遠的擋下位置碰撞縫=%.1fpx" % far)


# 犰狳：佔格 4×4、圓心在正中間、碰撞半徑沒變；緊鄰擺不重疊，再近一格就擋
func _test_armadillo() -> void:
	var d: Dictionary = DB.def("armadillo")
	var same := true
	for rot in range(0, 360, 15):
		same = same and board.foot("armadillo", rot) == Vector2i(4, 4) and PG.pivot(d, rot) == Vector2(2, 2) \
			and PG.cell_mask(d, rot).is_empty()
	_check("armadillo_foot", same)
	board.reset()
	var a: int = board.place("armadillo", 10, 20, 0)
	var pa: Dictionary = board.parts[a]
	_check("armadillo_occ", board.cells_of(pa).size() == 16 and _occ_clean())
	var r: float = ((board.bodies[a].get_child(0) as CollisionShape2D).shape as CircleShape2D).radius
	_check("armadillo_radius", absf(r - (G.CELL + 4.0)) < 0.01, "r=%.2f" % r)
	var ok := true
	var near := INF
	for c in [Vector2i(6, 20), Vector2i(14, 20), Vector2i(10, 16), Vector2i(10, 24), Vector2i(14, 24)]:
		ok = ok and bool(_why("armadillo", c.x, c.y)["ok"])
		near = minf(near, board.center_at("armadillo", c.x, c.y, 0).distance_to(board.raw_center_of(pa)))
	for c in [Vector2i(7, 20), Vector2i(13, 20), Vector2i(10, 17), Vector2i(10, 23), Vector2i(13, 23)]:
		ok = ok and String(_why("armadillo", c.x, c.y)["reason"]) == "animal"
	_check("armadillo_pair", ok and near >= 2.0 * r and near >= 2.0 * float(d["r"]),
		"碰撞縫=%.1fpx 畫面圓縫=%.1fpx" % [near - 2.0 * r, near - 2.0 * float(d["r"])])
	var land: Vector2i = DB.region_rows_of("land")
	_check("armadillo_region", bool(_why("armadillo", 2, land.x)["ok"]) and bool(_why("armadillo", 2, land.y - 4)["ok"])
		and String(_why("armadillo", 2, land.x - 1)["reason"]) == "region" and String(_why("armadillo", 2, land.y - 3)["reason"]) == "region")
	_check("armadillo_move", board.move_to(a, 15, 23, 45) and _occ_clean() and board.cells_of(pa).size() == 16
		and board.raw_center_of(pa).is_equal_approx(board.raw_rect_of(pa).get_center()))
	var others := true
	for id in DB.PARTS.keys():
		var od: Dictionary = DB.def(String(id))
		if String(id) != "armadillo" and String(od["shape"]) in ["circle", "badge"]:
			others = others and board.foot(String(id), 0) == Vector2i(int(od["w"]), int(od["h"]))
	_check("round_same", others)


func _test_adjacent() -> void:
	for kind in ["stone", "fence", "pad"]:
		var bad := 0
		var n := 0
		for py in range(18, 30):
			for px in range(2, 20):
				board.reset()
				var i: int = board.place_seed("stone", px, py) if kind == "stone" else board.place_hazard(kind, px, py, 150)
				var p: Dictionary = board.parts[i]
				for id in ["hedgehog", "armadillo"]:
					var fp: Vector2i = board.foot(id, 0)
					for c in [Vector2i(px - fp.x, py), Vector2i(px + int(p["cw"]), py), Vector2i(px, py - fp.y), Vector2i(px, py + int(p["ch"]))]:
						if c.x < 0 or c.y < DB.region_rows_of("land").x or c.y + fp.y > DB.region_rows_of("land").y:
							continue
						n += 1
						if not bool(_why(id, c.x, c.y)["ok"]):
							bad += 1
		_check("adjacent_%s" % kind, bad == 0, "bad=%d/%d" % [bad, n])
	# 貓頭鷹聚光燈：只是邊貼邊的夥伴不該吃到加成
	var lit := 0
	for y in range(2, 9):
		board.reset()
		var o: int = board.place("owl", 4, y, 0)
		var s: int = board.place("sparrow", 4 + int(board.parts[o]["cw"]), y, 0)
		if float(board.parts[s]["boost"]) != 1.0:
			lit += 1
	_check("adjacent_owl_boost", lit == 0, "lit=%d" % lit)


func _test_overlap() -> void:
	board.reset()
	var f: int = board.place_hazard("fence", 8, 20, 150)
	var n := 0
	var blocked := 0
	for c in board.cells_of(board.parts[f]):
		for o in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1)]:
			n += 1
			if not bool(_why("hedgehog", c.x - o.x, c.y - o.y)["ok"]):
				blocked += 1
	_check("overlap_fence", blocked == n, "%d/%d" % [blocked, n])
	board.reset()
	board.place_seed("stone", 8, 20)
	var hit := true
	for dy in [-1, 0, 1]:
		for dx in [-1, 0, 1]:
			hit = hit and not bool(_why("hedgehog", 8 + dx, 20 + dy)["ok"])
	_check("overlap_stone", hit)
	_check("overlap_stone_top_layer_ok", bool(_why("snail", 8, 20)["ok"]))


func _test_reasons() -> void:
	board.reset()
	var f: int = board.place_hazard("fence", 8, 20, 150)
	var s: int = board.place_seed("stone", 16, 20)
	var a: int = board.place("lion", 20, 20, 0)
	var r: Dictionary = _why("hedgehog", 8, 21)
	_check("reason_hazard", not r["ok"] and r["reason"] == "hazard" and r["idx"] == f and r["blockers"] == [f] \
		and r["cells"].size() > 0, str(r))
	r = _why("hedgehog", 15, 19)
	_check("reason_peg", r["reason"] == "peg" and r["idx"] == s and r["cells"] == [Vector2i(16, 20)], str(r))
	r = _why("hedgehog", 23, 23)
	_check("reason_animal", r["reason"] == "animal" and r["idx"] == a and r["cells"] == [Vector2i(23, 23)], str(r))
	r = _why("hedgehog", 4, 13)
	_check("reason_region", r["reason"] == "region" and r["idx"] == -1 and r["cells"] == [Vector2i(4, 13), Vector2i(5, 13)], str(r))
	r = _why("hedgehog", -1, 20)
	_check("reason_bounds", r["reason"] == "bounds" and r["cells"] == [Vector2i(-1, 20), Vector2i(-1, 21)], str(r))
	r = _why("hedgehog", 3, 26, 0, [Rect2(4, 27, 8, 4)])
	_check("reason_ban", r["reason"] == "ban" and r["cells"] == [Vector2i(4, 27)], str(r))
	r = _why("hedgehog", 3, 26)
	_check("reason_ok", r["ok"] and r["reason"] == "" and r["idx"] == -1 and r["blockers"] == [] and r["cells"] == [], str(r))
	# 一次壓到兩個：主因是蓋到比較多格的那個，兩個都要列出來
	board.reset()
	var s1: int = board.place_seed("stone", 9, 20)
	var a1: int = board.place("lion", 11, 20, 0)
	r = _why("hedgehog", 10, 20)
	_check("reason_multi", r["blockers"].size() == 2 and r["blockers"].has(s1) and r["blockers"].has(a1) and r["cells"].size() == 4, str(r))


func _test_agree() -> void:
	game.level = 5
	game._start_level()
	board.place("turtle", 10, 20, 30)
	board.place("rhino", 18, 24, 45)
	var bad := 0
	var n := 0
	for id in ["armadillo", "giraffe", "elephant", "otter", "duck", "snail", "owl"]:
		for rot in [0, 30, 45, 90, 165]:
			var fp: Vector2i = board.foot(id, rot)
			for cy in range(-1, G.ROWS + 1):
				for cx in range(-1, G.COLS + 1):
					var r: Dictionary = board.place_check(id, cx, cy, fp.x, fp.y, -1, rot)
					n += 1
					# 放不下就一定說得出原因和格子
					if bool(r["ok"]) != board.can_place(id, cx, cy, fp.x, fp.y, -1, rot) \
							or bool(r["ok"]) == (String(r["reason"]) != "") or bool(r["ok"]) == (r["cells"].size() > 0):
						bad += 1
	_check("agree", bad == 0, "bad=%d/%d" % [bad, n])


# 用 Geometry2D 另外量一次重疊面積（不用規則自己的分離軸計算），順便抽驗規則本身
func _area(a: Array, ca: Vector2, b: Array, cb: Vector2) -> float:
	var s := 0.0
	for pa in a:
		for pb in b:
			for q in Geometry2D.intersect_polygons(Transform2D(0.0, ca) * (pa as PackedVector2Array),
					Transform2D(0.0, cb) * (pb as PackedVector2Array)):
				var one := 0.0
				for i in q.size():
					one += (q[i] - q[0]).cross(q[(i + 1) % q.size()] - q[0])
				s = maxf(s, absf(one) * 0.5)
	return s


func _test_pierce() -> void:
	for id in DB.PARTS.keys():
		var d: Dictionary = DB.def(String(id))
		if String(d["shape"]) != "rect":
			continue
		var worst := 0.0
		var ok_n := 0
		for rot in range(0, 180, 15):
			if rot % 90 == 0:
				continue
			board.reset()
			var bi: int = board.place(String(id), 10, 20, rot)
			var bp: Dictionary = board.parts[bi]
			var mine := PG.collider_polys(d, int(bp["cw"]), int(bp["ch"]), rot)
			for e in [["armadillo", 0], ["hedgehog", 0], ["lion", 0], ["rhino", 45], ["turtle", 0], ["kangaroo", 30], ["snake", 60]]:
				var od: Dictionary = DB.def(String(e[0]))
				var fp: Vector2i = board.foot(String(e[0]), int(e[1]))
				var other := PG.collider_polys(od, fp.x, fp.y, int(e[1]))
				for cy in range(maxi(16, 20 - fp.y), 20 + int(bp["ch"]) + 1):
					for cx in range(10 - fp.x, 10 + int(bp["cw"]) + 1):
						if not board.can_place(String(e[0]), cx, cy, fp.x, fp.y, -1, int(e[1])):
							continue
						ok_n += 1
						worst = maxf(worst, _area(mine, board.raw_center_of(bp), other,
							board.center_at(String(e[0]), cx, cy, int(e[1]))))
		# 深度容差 1 px；桿子側面平貼時面積最多約「桿長 × 1 px」
		_check("pierce_%s" % id, ok_n > 0 and worst <= 2.0 * (PG.bar_half(d) + PG.bar_radius(d)) * PG.OVERLAP_TOL,
			"allowed=%d worst_area=%.1f px2" % [ok_n, worst])


func _occ_clean() -> bool:
	var want: Dictionary = {}
	for p in board.parts:
		if board.alive(p) and not board._is_peg(p):
			for c in board.cells_of(p):
				want[c] = int(p["idx"])
	return want == board.occ[DB.L_MID]


func _test_occ() -> void:
	for id in ["turtle", "kangaroo", "giraffe", "crab", "croc", "otter"]:
		var rr: Vector2i = DB.region_rows_of(DB.region_of(id))
		var y := rr.y - 6
		var ok := true
		for rot in range(0, 360, 15):
			board.reset()
			var i: int = board.place(id, 8, y - 3 if id == "crab" else y, rot)
			ok = ok and _occ_clean() and not board.cells_of(board.parts[i]).is_empty()
			var nr: int = (rot + 45) % 360
			var fp: Vector2i = board.foot(id, nr)
			ok = ok and board.move_to(i, 10, mini(rr.y, y + fp.y) - fp.y, nr) and _occ_clean()
			# 拖曳中先放開格子，再放回去
			board.place_unoccupy(i)
			ok = ok and board.occ[DB.L_MID].is_empty()
			board.remove_idx(i)
			ok = ok and board.occ[DB.L_MID].is_empty()
		_check("occ_%s" % id, ok)
	# 收回手牌：格子還回去，同一個位置可以再放
	board.reset()
	game.state = "build"
	game.hand[0] = {"id": "turtle", "placed": false, "part": -1, "rot": 30, "spent": 0}
	game.place_left = 5
	var ti: int = board.place("turtle", 8, 22, 30)
	game._mark_placed(0, ti)
	var back: bool = game.return_to_hand(ti)
	_check("occ_return_to_hand", back and board.occ[DB.L_MID].is_empty() and bool(_why("turtle", 8, 22, 30)["ok"]))
	# 斜放零件的空角站著別的夥伴：點誰就抓到誰，不看誰的邊界框小
	board.reset()
	var big: int = board.place("giraffe", 8, 20, 30)
	var small: int = board.place("turtle", 8, 26, 30)
	var wrong := 0
	for p in [board.parts[big], board.parts[small]]:
		for c in board.cells_of(p):
			if game._part_at(G.cell_center(float(c.x), float(c.y), 1.0, 1.0)) != int(p["idx"]):
				wrong += 1
	_check("pick_exact", wrong == 0, "wrong=%d" % wrong)


# ---------------------------------------------------------------- 封鎖線
func _test_ban_cells() -> void:
	board.reset()
	var ban := Rect2i(0, 24, G.COLS, 4)
	var bans: Array = [Rect2(ban)]
	var lr: Vector2i = DB.region_rows_of("land")
	var bad := 0
	var corner := 0   # 邊界框碰到、但佔用的格子沒碰到 → 要可以放
	var hit := 0
	for id in ["turtle", "kangaroo", "giraffe", "elephant", "rhino", "armadillo", "snake", "hamster"]:
		for rot in range(0, 180, 15):
			var fp: Vector2i = board.foot(id, rot)
			for cy in range(lr.x, lr.y - fp.y + 1):
				var cells: Array = board.cells_at(10, cy, fp.x, fp.y, PG.cell_mask(DB.def(id), rot))
				var want := cells.filter(func(c): return ban.has_point(c))
				var r: Dictionary = _why(id, 10, cy, rot, bans)
				if bool(r["ok"]) != want.is_empty() or (not want.is_empty() and (r["reason"] != "ban" or r["cells"] != want)):
					bad += 1
				hit += 0 if want.is_empty() else 1
				if want.is_empty() and ban.intersects(Rect2i(10, cy, fp.x, fp.y)):
					corner += 1
	_check("ban_cells", bad == 0 and corner > 0 and hit > 0, "bad=%d corner_ok=%d blocked=%d" % [bad, corner, hit])


# 清空盤面，擺好禁放區與派遣點，回到可以操作的狀態
func _fresh_input(bans: Array) -> void:
	game._cancel_stale_drag()
	board.reset()
	game.coins.clear()
	game.state = "build"
	game.intro_t = 0.0
	game.ban_rects = bans
	game.place_left = 5
	for h in game.hand:
		h["placed"] = false
		h["part"] = -1
		h["rot"] = 0
	game.message = ""
	game.message_t = 0.0


# 點一下抓起、原地再點一下 → 轉 45°
func _tap_twice(pos: Vector2) -> void:
	game._on_press(pos)
	game._on_release(pos)
	game._on_press(pos)
	game._on_release(pos)


func _test_ban_rotate() -> void:
	var bans: Array = [Rect2(0, 26, G.COLS, 6)]
	# 對照：沒有禁放區時轉得動
	_fresh_input([])
	var i: int = board.place("giraffe", 10, 24, 0)
	_tap_twice(board.raw_center_of(board.parts[i]))
	_check("ban_tap_free", int(board.parts[i]["rot"]) == 45)
	# 有禁放區：轉 45° 會伸進去 → 留在原角度，並說明原因
	_fresh_input(bans)
	i = board.place("giraffe", 10, 24, 0)
	_tap_twice(board.raw_center_of(board.parts[i]))
	var p: Dictionary = board.parts[i]
	_check("ban_tap", int(p["rot"]) == 0 and int(p["cx"]) == 10 and int(p["cy"]) == 24 and _occ_clean() \
		and String(game.message).contains("封鎖線"), "rot=%d at=(%d,%d) msg=%s" % [int(p["rot"]), int(p["cx"]), int(p["cy"]), game.message])
	# 拖曳中轉 90°，放到不合法的位置 → 放回原位時新角度會伸進禁放區，要用原角度放回
	_fresh_input(bans)
	i = board.place("giraffe", 10, 24, 0)
	game._on_press(board.raw_center_of(board.parts[i]))
	game._rotate()
	var sky := Vector2(G.FX0 + 200.0, G.FY0 + 100.0)
	game._drag_update(sky)
	game._on_release(sky)
	p = board.parts[i]
	_check("ban_drop_back", int(p["rot"]) == 0 and int(p["cx"]) == 10 and int(p["cy"]) == 24 and _occ_clean(),
		"rot=%d at=(%d,%d)" % [int(p["rot"]), int(p["cx"]), int(p["cy"])])
	game.ban_rects = []


# ---------------------------------------------------------------- 終點站動物拖回手牌
func _drag_path(pts: Array) -> void:
	game._on_press(pts[0])
	for k in range(1, pts.size()):
		game._drag_update(pts[k])
	game._on_release(pts[pts.size() - 1])


func _fresh_hand() -> void:
	game.hand.clear()
	for i in 4:
		game.hand.append({"id": "sparrow", "placed": false, "part": -1, "rot": 0, "spent": 0})
	game._hand_roam_reset()


func _test_pocket_to_hand() -> void:
	for id in DB.card_ids():
		if String(DB.def(String(id))["shape"]) != "zone":
			continue
		var bottom := Vector2(G.FX0 + 240.0, G.LAND_Y - 20.0)
		# 從手牌拖出去、又拖回手牌區放開 → 還在手上，不扣點
		_fresh_input([])
		_fresh_hand()
		game.hand[0]["id"] = String(id)
		var from: Vector2 = game._hand_rect(0).get_center()
		_drag_path([from, bottom, from + Vector2(120, 0)])
		_check("pocket_hand_%s" % id, board.part_count() == 0 and game.hand.size() == 4 and game.place_left == 5,
			"parts=%d hand=%d left=%d" % [board.part_count(), game.hand.size(), game.place_left])
		# 正常放到底列、以及直接放在終點站那一條上，都要成功
		for y in [bottom.y, G.LAND_Y + G.LAND_H - 4.0]:
			_fresh_input([])
			_fresh_hand()
			game.hand[0]["id"] = String(id)
			_drag_path([game._hand_rect(0).get_center(), Vector2(bottom.x, y)])
			# v6.9.5：擺上機台就從手牌台收走（4 → 3），點數照扣，但手牌上不留「已放」佔位
			_check("pocket_place_%s_%d" % [id, int(y)], board.part_count() == 1
				and game.hand.size() == 3 and game.place_left == 5 - DB.dp(String(id)),
				"parts=%d hand=%d left=%d" % [board.part_count(), game.hand.size(), game.place_left])
			# v6.9.5：不能收回——把剛擺的拖回手牌區，會放回原位、不退點、手牌也不會多一張
			var pi2: int = board.part_count() - 1
			_drag_path([board.raw_center_of(board.parts[pi2]), from + Vector2(120, 0)])
			_check("pocket_no_takeback_%s_%d" % [id, int(y)], board.part_count() == 1
				and game.hand.size() == 3 and game.place_left == 5 - DB.dp(String(id)),
				"parts=%d hand=%d left=%d" % [board.part_count(), game.hand.size(), game.place_left])
		# 之前就擺好的拖到手牌區 → 跟其他動物一樣放回原位
		_fresh_input([])
		var fp: Vector2i = board.foot(String(id), 0)
		var pi = board.place(String(id), 4, G.ROWS - fp.y, 0)
		_drag_path([board.raw_center_of(board.parts[pi]), Vector2(500, game.HAND_Y + 60.0)])
		_check("pocket_old_%s" % id, board.part_count() == 1 and int(board.parts[pi]["cx"]) == 4, "cx=%d" % int(board.parts[pi]["cx"]))
