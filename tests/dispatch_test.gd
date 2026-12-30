extends Node

# v4.53 派遣點回歸測試（走真正的滑鼠輸入路徑 _on_press／_drag_update／_on_release）：
#   CHECK1 三派上限照派系資料（群獸流最多），每關第 1 隻小豬 place_left = 開局點數（v4.56）
#   CHECK2 同一隻小豬可以擺多隻，每隻扣自己的耗費
#   CHECK3 耗費超過剩餘點數的卡不可擺（按下去不會開始拖曳）
#   CHECK4 把本球剛擺的夥伴拖回手牌：離開機台、回到手牌、退點
#   CHECK5 移動已擺的夥伴不花點，派遣點用完時也能移動
#   CHECK6 發射後：擺上去的卡離開循環，其餘進棄牌；下一隻小豬＝剩下的點數＋每隻補充（v4.56）
#   CHECK9 派遣點累積到下一隻，但不超過上限
#   CHECK7 換關後每種夥伴的總張數不變（收回過的卡不會被重複算）
#   CHECK8 測試 AI（auto_build）在預算內擺多隻

const DB = preload("res://scripts/v4/part_db.gd")
const G = preload("res://scripts/v4/geom.gd")

var game: Node2D
var fails := 0


func _ready() -> void:
	game = load("res://Game.tscn").instantiate()
	add_child(game)
	await get_tree().process_frame

	# CHECK1：三派預算
	var buds: Array = []
	for sid in ["nail", "split", "mult"]:
		game.start_run(sid)
		await get_tree().process_frame
		buds.append([game.place_cap(), game.place_left])
	print("BUDGETS nail/split/mult = %s" % str(buds))
	_check(1, int(buds[0][0]) == DB.dispatch_of("nail") and int(buds[1][0]) == DB.dispatch_of("split")
		and int(buds[2][0]) == DB.dispatch_of("mult") and int(buds[0][0]) > int(buds[1][0])
		and int(buds[1][0]) >= int(buds[2][0]) and int(buds[0][1]) == DB.dispatch_start_of("nail")
		and int(buds[1][1]) == DB.dispatch_start_of("split") and int(buds[2][1]) == DB.dispatch_start_of("mult"))

	# 群獸流：固定手牌 大象 麻雀 犀牛 海膽，牌庫留 刺蝟×2 + 犰狳×2
	# v4.63：點數改讀資料（大象 3→4），預算＝大象＋麻雀＋1，擺完兩隻剩 1 點
	game.start_run("nail")
	await get_tree().process_frame
	var orig := _all_counts()
	game.hand.clear()
	game.deck.draw_pile.clear()
	game.deck.discard_pile.clear()
	for id in ["hedgehog", "hedgehog", "armadillo", "armadillo", "urchin", "rhino", "sparrow", "elephant"]:
		game.deck.draw_pile.append(id)
	game._begin_ball()
	var cap: int = DB.dp("elephant") + DB.dp("sparrow") + DB.dp("urchin")
	game.place_left = cap   # 擺放機制測試：從固定預算開始
	print("HAND %s cap=%d" % [str(_ids(game.hand)), cap])

	# CHECK2：擺大象（3）＋麻雀（1）
	var e_part := _place_input(_find("elephant"))
	var s_part := _place_input(_find("sparrow"))
	print("AFTER elephant+sparrow left=%d parts=%d/%d" % [game.place_left, e_part, s_part])
	_check(2, e_part >= 0 and s_part >= 0 and game.place_left == cap - DB.dp("elephant") - DB.dp("sparrow"))

	# CHECK3：剩 1 點，犀牛（2）不可擺；海膽（1）可擺
	var ri := _find("rhino")
	var cpos: Vector2 = game._hand_rect(ri).get_center()
	game._on_press(cpos)
	var started: bool = game.drag_idx >= 0
	game._on_release(cpos)
	print("RHINO afford=%s drag_started=%s urchin_afford=%s" % [str(game.can_afford(ri)), str(started), str(game.can_afford(_find("urchin")))])
	_check(3, not game.can_afford(ri) and not started and game.can_afford(_find("urchin"))
		and not bool(game.hand[ri]["placed"]))

	# CHECK4（v6.9.5）：擺上去就收進機台，拖回手牌區不會被收回、也不退點
	var before_cnt: int = game.board.part_count()
	var ppos: Vector2 = game.board.rect_of(game.board.parts[e_part]).get_center()
	var hpos: Vector2 = game._hand_rect(0).get_center()
	game._on_press(ppos)
	game._drag_update(hpos)
	game._on_release(hpos)
	print("NO_TAKEBACK left=%d alive=%s parts %d->%d" % [game.place_left,
		str(game.board.alive(game.board.parts[e_part])), before_cnt, game.board.part_count()])
	_check(4, game.place_left == cap - DB.dp("elephant") - DB.dp("sparrow")
		and game.board.alive(game.board.parts[e_part]) and game.board.part_count() == before_cnt)

	# CHECK5：大象已留在機台、手牌裡不該再有牠；再擺海膽（剩 1 → 0），移動大象不扣點
	var u_part := _place_input(_find("urchin"))
	var left0: int = game.place_left
	var p: Dictionary = game.board.parts[e_part]
	var from := Vector2i(int(p["cx"]), int(p["cy"]))
	var dest := _free_cell("elephant", int(p["rot"]), from)
	var moved := false
	if dest.x >= 0:
		var fp: Vector2i = game.board.foot("elephant", int(p["rot"]))
		var dpos := _cell_pos(dest, fp)
		game._on_press(game.board.rect_of(p).get_center())
		game._drag_update(dpos)
		game._on_release(dpos)
		moved = int(p["cx"]) == dest.x and int(p["cy"]) == dest.y
	print("MOVE left_before=%d left_after=%d from=%s to=%s moved=%s urchin=%d" % [left0, game.place_left,
		str(from), str(dest), str(moved), u_part])
	_check(5, u_part >= 0 and _find("elephant") < 0 and left0 == 0 and game.place_left == 0 and moved)

	# CHECK6：發射 → 大象／麻雀／海膽離開循環，犀牛進棄牌；下一隻預算重置
	game.fire()
	var gone := _cnt(game.deck.draw_pile, "elephant") + _cnt(game.deck.discard_pile, "elephant") \
		+ _cnt(game.deck.draw_pile, "sparrow") + _cnt(game.deck.discard_pile, "sparrow") \
		+ _cnt(game.deck.draw_pile, "urchin") + _cnt(game.deck.discard_pile, "urchin")
	var rh := _cnt(game.deck.discard_pile, "rhino")
	game.state = "build"
	game.ball_index += 1
	var left_before: int = game.place_left
	game._begin_ball()
	print("FIRE placed_in_piles=%d rhino_discard=%d next_left=%d/%d hand=%s" % [gone, rh,
		game.place_left, game.place_cap(), str(_ids(game.hand))])
	_check(6, gone == 0 and rh == 1
		and game.place_left == mini(game.place_cap(), left_before + DB.dispatch_gain_of("nail")))
	# CHECK9：沒花完的點數留到下一隻，但不超過上限
	game.place_left = game.place_cap() - 1
	game.state = "build"
	game.ball_index += 1
	game._begin_ball()
	var capped: bool = game.place_left == game.place_cap()
	game.place_left = 0
	game.state = "build"
	game.ball_index += 1
	game._begin_ball()
	print("CARRY capped=%s from0=%d gain=%d" % [str(capped), game.place_left, DB.dispatch_gain_of("nail")])
	_check(9, capped and game.place_left == DB.dispatch_gain_of("nail"))
	game.place_left = game.place_cap()

	# CHECK8：測試 AI 在預算內擺多隻（給一手固定的牌）
	for h in game.hand:
		if not bool(h["placed"]):
			game.deck.discard(String(h["id"]))
	game.hand.clear()
	for extra in ["sparrow", "urchin", "hedgehog", "rhino"]:
		game.deck.draw_pile.append(extra)
		orig[extra] = int(orig.get(extra, 0)) + 1   # 測試額外塞進來的牌也算進守恆基準
	game._refill_hand()
	var hand_ids := _ids(game.hand)
	game.auto_build()
	var spent := 0
	var n := 0
	for h in game.hand:
		if bool(h["placed"]):
			spent += DB.dp(String(h["id"]))
			n += 1
	print("AUTO hand=%s placed=%d spent=%d left=%d cap=%d" % [str(hand_ids), n, spent, game.place_left, game.place_cap()])
	_check(8, spent <= game.place_cap() and game.place_left == game.place_cap() - spent and n >= 2)

	# CHECK7：換關後總張數不變
	game.level = 2
	game._start_level()
	await get_tree().process_frame
	var now := _all_counts()
	print("COUNTS orig=%s now=%s" % [str(orig), str(now)])
	_check(7, orig == now)

	print("RESULT %s" % ("OK" if fails == 0 else "FAIL %d" % fails))
	get_tree().quit()


func _check(n: int, ok: bool) -> void:
	print("CHECK%d %s" % [n, "OK" if ok else "FAIL"])
	if not ok:
		fails += 1


# 用滑鼠路徑擺手牌第 hi 張：按手牌 → 拖到可擺格 → 放開；回傳盤面 part 索引
func _place_input(hi: int) -> int:
	if hi < 0:
		return -1
	var id := String(game.hand[hi]["id"])
	var cell := _free_cell(id, 0, Vector2i(-99, -99))
	if cell.x < 0:
		return -1
	var fp: Vector2i = game.board.foot(id, 0)
	var pos := _cell_pos(cell, fp)
	var n0: int = game.board.parts.size()
	var hr: Rect2 = game._hand_rect(hi)
	game._on_press(Vector2(game._hand_at_x(hi), hr.position.y + 27.0))
	game._drag_update(pos)
	game._on_release(pos)
	return game.board.parts.size() - 1 if game.board.parts.size() == n0 + 1 else -1


func _cell_pos(cell: Vector2i, fp: Vector2i) -> Vector2:
	return Vector2(G.FX0 + (float(cell.x) + float(fp.x) * 0.5) * G.CELL,
		G.FY0 + (float(cell.y) + float(fp.y) * 0.5) * G.CELL)


# 找一個擺得下、而且離 avoid 夠遠的格子（洞口貼底列）
func _free_cell(id: String, rot: int, avoid: Vector2i) -> Vector2i:
	var fp: Vector2i = game.board.foot(id, rot)
	var d: Dictionary = DB.def(id)
	for cy in range(0, G.ROWS - fp.y + 1):
		if String(d["shape"]) == "zone" and cy != G.ROWS - fp.y:
			continue
		for cx in range(0, G.COLS - fp.x + 1):
			if absi(cx - avoid.x) + absi(cy - avoid.y) < 8:
				continue
			if game.board.can_place(id, cx, cy, fp.x, fp.y, -1) and not game._ban_blocked(cx, cy, fp.x, fp.y):
				return Vector2i(cx, cy)
	return Vector2i(-1, -1)


func _find(id: String) -> int:
	for i in game.hand.size():
		if String(game.hand[i]["id"]) == id:
			return i
	return -1


func _ids(arr: Array) -> Array:
	var out: Array = []
	for h in arr:
		out.append(String(h["id"]))
	return out


func _cnt(arr: Array, id: String) -> int:
	var n := 0
	for s in arr:
		if String(s) == id:
			n += 1
	return n


# 牌庫＋棄牌＋手牌（含已擺上機台、還活著的）每種夥伴的張數
func _all_counts() -> Dictionary:
	var c: Dictionary = {}
	for s in game.deck.draw_pile:
		c[String(s)] = int(c.get(String(s), 0)) + 1
	for s in game.deck.discard_pile:
		c[String(s)] = int(c.get(String(s), 0)) + 1
	for h in game.hand:
		if not bool(h["placed"]):
			c[String(h["id"])] = int(c.get(String(h["id"]), 0)) + 1
	for p in game.board.parts:
		if game.board.alive(p) and not bool(p.get("seed", false)):
			c[String(p["id"])] = int(c.get(String(p["id"]), 0)) + 1
	return c
