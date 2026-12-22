extends Node

# v4.37 UI 落差修正回歸測試（headless）：
#   shop_repro         同一關開店兩次，貨架完全相同（商店用關卡種子）
#   shop_reroll_repro  同一關開店後刷新 2 次，兩輪逐次結果相同
#   codex_esc_shop     商店開圖鑑按 Esc 回到商店（不會連帶離開商店）
#   codex_esc_select   封面開圖鑑按 Esc 回到封面
#   rclick_noop        右鍵沒有任何作用（手牌、盤面、牌庫不變）
#   levelclear_click   達標畫面點一下立刻進商店，且下一幀不會再重抽貨架

var game: Node2D = null


func _ready() -> void:
	game = load("res://Game.tscn").instantiate()
	add_child(game)
	await get_tree().process_frame
	game.start_run("nail")
	await get_tree().process_frame

	_check("shop_repro", _shop_repro())
	_check("shop_reroll_repro", _shop_reroll_repro())
	_check("codex_esc_shop", _codex_esc("shop"))
	_check("codex_esc_select", _codex_esc("select"))
	_check("rclick_noop", _rclick_noop())
	_check("levelclear_click", await _levelclear_click())
	get_tree().quit()


func _check(name: String, ok: bool) -> void:
	print("CHECK %s %s" % [name, "OK" if ok else "FAIL"])


func _shelf() -> Array:
	var out: Array = []
	for it in game.shop_items:
		out.append("%s:%s" % [String(it["kind"]), String(it["id"])])
	return out


func _shop_repro() -> bool:
	game.level = 2
	game._open_shop()
	var a := _shelf()
	game._open_shop()
	var b := _shelf()
	print("  shelf A=%s" % str(a))
	print("  shelf B=%s" % str(b))
	return a.size() == 6 and a == b


func _shop_reroll_repro() -> bool:
	game.level = 2
	var rounds: Array = []
	for r in 2:
		game.coin_total = 999
		game._open_shop()
		var seq: Array = [_shelf()]
		for k in 2:
			game._reroll_shop()
			seq.append(_shelf())
		rounds.append(seq)
	return rounds[0] == rounds[1]


func _key(code: Key) -> void:
	var ev := InputEventKey.new()
	ev.keycode = code
	ev.pressed = true
	game._unhandled_input(ev)


func _codex_esc(from: String) -> bool:
	game.state = from
	var lv: int = game.level
	_key(KEY_C)
	if game.state != "codex":
		return false
	_key(KEY_ESCAPE)
	return game.state == from and game.level == lv


func _rclick_noop() -> bool:
	game.state = "build"
	game._refill_hand()
	var hand_n: int = game.hand.size()
	var parts_n: int = game.board.parts.size()
	var deck_n: int = game.deck.total_cards()
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_RIGHT
	ev.pressed = true
	ev.position = game._hand_rect(0).get_center()
	game._unhandled_input(ev)
	return (game.hand.size() == hand_n and game.board.parts.size() == parts_n
		and game.deck.total_cards() == deck_n)


func _levelclear_click() -> bool:
	game.state = "levelclear"
	game.state_t = 0.5
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.pressed = true
	ev.position = Vector2(360, 640)
	game._unhandled_input(ev)
	if game.state != "shop":
		return false
	var a := _shelf()
	await get_tree().process_frame
	await get_tree().process_frame
	return game.state == "shop" and _shelf() == a
