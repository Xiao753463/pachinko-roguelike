extends Node

# v4.37 實機驗證用：開局後把第 1 關目標降到 60，讓第一顆球就達標，
# 方便用 Godot MCP 注入真實輸入測「達標點擊進店」「商店開圖鑑按 Esc」。
# 達標畫面會停住（不自動進店），只有真的點擊才會進商店。
#   在編輯器以 project_run(mode="custom", scene="res://tests/ui_live_setup.tscn") 執行

var game: Node2D = null


func _ready() -> void:
	game = load("res://Game.tscn").instantiate()
	add_child(game)
	await get_tree().process_frame
	game.start_run("nail")
	game.target = 60.0
	print("UI_LIVE ready state=%s target=%d" % [game.state, int(game.target)])


func _process(_delta: float) -> void:
	# 達標畫面停住不自動進店（父節點先於子節點處理，所以每幀把計時歸零），只有點擊能離開
	if game != null and game.state == "levelclear":
		game.state_t = 0.0
	if game != null and game.state != String(get_meta("last", "")):
		set_meta("last", game.state)
		print("UI_LIVE state=%s shop_items=%d" % [game.state, game.shop_items.size()])
