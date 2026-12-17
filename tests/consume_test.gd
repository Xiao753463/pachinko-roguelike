extends Node

# v4.17 牌庫消耗回歸測試：
#   1. 分裂流牌庫只有 1 張分裂器
#   2. 放上機台後該張牌從牌庫消失，下一球的手牌不會再出現
#   3. 進新關卡時，場上的零件圖紙會回到牌庫（跨關不會少牌）

func _ready() -> void:
	var game: Node2D = load("res://Game.tscn").instantiate()
	add_child(game)
	await get_tree().process_frame
	game.start_run("split")
	await get_tree().process_frame

	var before := _count(game.hand, "splitter")
	var deck_before: int = game.deck.draw_pile.size()
	print("START hand=%d splitter=%d deck=%d" % [game.hand.size(), before, deck_before])

	# 直接放一張分裂器到盤面（等效拖曳成功）
	var idx: int = game.board.place("splitter", 6, 6, 0, -1)
	game.deck.remove_one("splitter")
	game._recycle_hand()
	game._begin_ball()
	await get_tree().process_frame

	var after := _count(game.hand, "splitter")
	print("AFTER_PLACE hand=%d splitter=%d deck=%d" % [game.hand.size(), after, game.deck.draw_pile.size()])
	print("CHECK1 %s" % ("OK" if before == 1 else "FAIL"))
	print("CHECK2 %s" % ("OK" if after == 0 else "FAIL"))
	print("CHECK3 %s" % ("OK" if game.deck.draw_pile.size() == deck_before - 1 else "FAIL"))

	# 進下一關：機台清空、圖紙回牌庫
	game.level = 2
	game._start_level()
	await get_tree().process_frame
	print("LEVEL2 hand=%d deck=%d" % [game.hand.size(), game.deck.draw_pile.size()])
	var back := _count(game.hand, "splitter")
	print("CHECK4 %s" % ("OK" if back == 1 else "FAIL"))
	get_tree().quit()


func _count(arr: Array, id: String) -> int:
	var n := 0
	for h in arr:
		if String(h["id"]) == id:
			n += 1
	return n
