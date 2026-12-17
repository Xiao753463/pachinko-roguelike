extends Node

# v4.18 牌庫／手牌／棄牌區 三段循環回歸測試：
#   1. 每回合從牌庫抽 4 張
#   2. 放上機台的那張離開循環（不會再被抽到，分裂器只有一個）
#   3. 沒放的牌進棄牌區
#   4. 牌庫不足 4 張時抽完剩下的，並把棄牌洗回牌庫（下一回合用）
#   5. 進新關卡時場上零件圖紙回牌庫，全場仍只有一張

func _ready() -> void:
	var game: Node2D = load("res://Game.tscn").instantiate()
	add_child(game)
	await get_tree().process_frame
	game.start_run("split")
	await get_tree().process_frame

	# 固定牌序（draw_pile 從尾端抽）：先抽 splitter，最後一張留在牌庫
	game.hand.clear()
	game.deck.draw_pile.clear()
	game.deck.discard_pile.clear()
	for id in ["peg", "peg", "peg", "mushroom", "splitter"]:
		game.deck.draw_pile.append(id)
	game._refill_hand()
	print("START hand=%d splitter=%d draw=%d discard=%d" % [
		game.hand.size(), _count(game.hand, "splitter"),
		game.deck.draw_pile.size(), game.deck.discard_pile.size()])
	print("CHECK1 %s" % ("OK" if game.hand.size() == 4 and game.deck.draw_pile.size() == 1 else "FAIL"))

	# 模擬「放 1 張上機台」：splitter 進盤面，其餘 3 張進棄牌區
	var hi := _find(game.hand, "splitter")
	game.board.place("splitter", 6, 6, 0, -1)
	game.hand[hi]["placed"] = true
	game._recycle_hand()
	print("AFTER_PLACE hand=%d discard=%d draw=%d splitter_in_piles=%d" % [
		game.hand.size(), game.deck.discard_pile.size(), game.deck.draw_pile.size(),
		_count(game.deck.draw_pile, "splitter") + _count(game.deck.discard_pile, "splitter")])
	print("CHECK2 %s" % ("OK" if game.deck.discard_pile.size() == 3 else "FAIL"))
	print("CHECK3 %s" % ("OK" if _count(game.deck.draw_pile, "splitter") + _count(game.deck.discard_pile, "splitter") == 0 else "FAIL"))

	# 下一回合：牌庫只剩 1 張 → 抽完、棄牌洗回牌庫（本回合只有 1 張可選）
	game._refill_hand()
	print("NEXT hand=%d draw=%d discard=%d splitter=%d" % [
		game.hand.size(), game.deck.draw_pile.size(), game.deck.discard_pile.size(),
		_count(game.hand, "splitter")])
	print("CHECK4 %s" % ("OK" if game.hand.size() == 1 and game.deck.draw_pile.size() == 3 else "FAIL"))
	print("CHECK5 %s" % ("OK" if _count(game.hand, "splitter") == 0 else "FAIL"))

	# 進下一關：機台上的 splitter 圖紙回收，全場仍只有一張
	game.level = 2
	game._start_level()
	await get_tree().process_frame
	var total: int = _count(game.deck.draw_pile, "splitter") + _count(game.deck.discard_pile, "splitter") + _count(game.hand, "splitter")
	print("LEVEL2 hand=%d draw=%d splitter_total=%d" % [game.hand.size(), game.deck.draw_pile.size(), total])
	print("CHECK6 %s" % ("OK" if total == 1 else "FAIL"))
	get_tree().quit()


func _find(arr: Array, id: String) -> int:
	for i in arr.size():
		if String(arr[i]["id"]) == id:
			return i
	return -1


func _count(arr: Array, id: String) -> int:
	var n := 0
	for h in arr:
		var s := String(h["id"]) if h is Dictionary else String(h)
		if s == id:
			n += 1
	return n
