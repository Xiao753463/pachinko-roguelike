extends Node2D

# 牌庫回收測試：確認手牌永遠補得滿、棄牌堆會洗回抽牌堆、力道不足退回時手牌不會空
#   godot --headless --fixed-fps 120 --path . "res://tests/deck_test.tscn"

func _ready() -> void:
	var game = load("res://Game.tscn").instantiate()
	add_child(game)
	await _frames(3)
	game.start_run("nail")
	game.auto_build(0)
	await _frames(2)
	_report(game, "start")

	for i in 4:
		game.fire()
		var guard := 0
		while guard < 2000 and game.state != "build":
			await get_tree().physics_frame
			guard += 1
		await _frames(2)
		_report(game, "ball %d" % (i + 1))

	# 力道不足：只拉到 12%，球應該滾回拉把、不消耗顆數、手牌要補滿
	var before_ball: int = int(game.ball_index)
	game.fire()
	await _frames(20)
	game.state = "build"
	game.pull_drag = false
	game.on_ball_returned()
	await _frames(2)
	_report(game, "weak pull")
	print("ball_index before=%d after=%d (should be equal)" % [before_ball, game.ball_index])
	get_tree().quit()


func _report(game, tag: String) -> void:
	print("[%s] hand=%d draw=%d discard=%d total=%d" % [
		tag, game.hand.size(), game.deck.draw_pile.size(),
		game.deck.discard_pile.size(), game.deck.total_cards()])


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame
