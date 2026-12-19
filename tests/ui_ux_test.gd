extends Node

# v4.40 UI/UX 改善回歸測試（headless）：
#   hover_fire           build 狀態游標停在發射鈕 → hover_btn = "fire"
#   hover_disabled_fire  非 build 狀態停在發射鈕 → 沒有 hover 目標
#   cursor_school        封面停在流派卡 → 手指游標
#   cursor_plunger       build 狀態停在拉把 → 抓取游標
#   tray_tap             沒有 motion 直接點球種托盤 → hover_ball 正確、盤面零件沒被拿起
#   over_retry／over_menu／clear_retry／over_miss  失敗／全破畫面的按鈕
#   shop_hover_part      停在零件貨架卡 → hover_shop 設定
#   shop_hover_sold      已售出的卡不是 hover 目標
#   reroll_disabled      金幣不足時刷新鈕不是 hover 目標

const G = preload("res://scripts/v4/geom.gd")
const DB = preload("res://scripts/v4/part_db.gd")

var game: Node2D = null


func _ready() -> void:
	game = load("res://Game.tscn").instantiate()
	add_child(game)
	await get_tree().process_frame
	game.start_run("nail")
	await get_tree().process_frame

	_check("hover_fire", _hover_fire())
	_check("hover_disabled_fire", _hover_disabled_fire())
	_check("cursor_school", _cursor_school())
	_check("cursor_plunger", _cursor_plunger())
	_check("tray_tap", _tray_tap())
	_check("over_retry", _result_btn("over", game.RES_RETRY.get_center(), "build"))
	_check("over_menu", _result_btn("over", game.RES_MENU.get_center(), "select"))
	_check("clear_retry", _result_btn("clear", game.RES_RETRY.get_center(), "build"))
	_check("over_miss", _result_btn("over", Vector2(360, 300), "over"))
	_check("shop_hover_part", _shop_hover_part())
	_check("shop_hover_sold", _shop_hover_sold())
	_check("reroll_disabled", _reroll_disabled())
	get_tree().quit()


func _check(name: String, ok: bool) -> void:
	print("CHECK %s %s" % [name, "OK" if ok else "FAIL"])


# headless 拿不到真的滑鼠位置（_unhandled_input 讀 get_global_mouse_position），直接呼叫底層函式
func _move(pos: Vector2) -> void:
	game._update_hover(pos)


func _click(pos: Vector2) -> void:
	game._on_press(pos)


func _hover_fire() -> bool:
	game.state = "build"
	_move(game.BTN_MAIN.get_center())
	return game.hover_btn == "fire" and game._cursor_shape == Input.CURSOR_POINTING_HAND


func _hover_disabled_fire() -> bool:
	game.state = "flying"
	_move(game.BTN_MAIN.get_center())
	var ok: bool = game.hover_btn == ""
	game.state = "build"
	_move(Vector2(5, 5))
	return ok and game._cursor_shape == Input.CURSOR_ARROW


func _cursor_school() -> bool:
	game.state = "select"
	_move(game._school_rect(1).get_center())
	var ok: bool = game.hover_btn == "school:1" and game._cursor_shape == Input.CURSOR_POINTING_HAND
	game.state = "build"
	return ok


func _cursor_plunger() -> bool:
	game.state = "build"
	_move(game._plunger_rect().get_center())
	return game.hover_btn == "" and game._cursor_shape == Input.CURSOR_DRAG


func _tray_tap() -> bool:
	game.state = "build"
	_move(Vector2(5, 5))
	var i: int = game.ball_index + 1
	var p: Vector2 = game._ball_dot_pos(i)
	# 在托盤正下方放一個零件，確認點擊不會穿透去拿起它（id 取零件表第一個，零件改名也能跑）
	var pid := String(DB.PARTS.keys()[0])
	var fp: Vector2i = game.board.foot(pid, 0)
	var cx := int((p.x - G.FX0) / G.CELL) - fp.x / 2
	var cy := int((p.y - G.FY0) / G.CELL) - fp.y / 2
	game.board.place(pid, cx, cy, 0)
	var parts_n: int = game.board.parts.size()
	_click(p)
	print("  tray hover_ball=%d part_under=%d drag=%d move=%d state=%s" % [game.hover_ball,
		game._part_at(p), game.drag_idx, game.move_idx, game.state])
	return (game.hover_ball == i and game._part_at(p) >= 0 and game.drag_idx < 0 and game.move_idx < 0
		and game.state == "build" and game.board.parts.size() == parts_n)


func _result_btn(st: String, pos: Vector2, want: String) -> bool:
	game.state = st
	game.level = 4
	_click(pos)
	var ok: bool = game.state == want
	if want == "build":
		ok = ok and game.level == 1
	print("  %s click %s -> %s level=%d" % [st, str(pos), game.state, game.level])
	game.state = "build"
	return ok


func _open_shop_with(coins: int) -> void:
	game.level = 2
	game.coin_total = coins
	game._open_shop()


func _shop_hover_part() -> bool:
	_open_shop_with(999)
	for i in game.shop_items.size():
		if String(game.shop_items[i]["kind"]) == "part":
			_move(game._shop_rect(i).get_center())
			return game.hover_shop == i and game.hover_btn == "shop:%d" % i
	return false


func _shop_hover_sold() -> bool:
	_open_shop_with(999)
	game._buy_shop(0)
	_move(game._shop_rect(0).get_center())
	return bool(game.shop_items[0]["sold"]) and game.hover_btn == "" and game.hover_shop == -1


func _reroll_disabled() -> bool:
	_open_shop_with(0)
	_move(game.SHOP_REROLL.get_center())
	var a: bool = game.hover_btn == ""
	game.coin_total = 999
	_move(Vector2(5, 5))
	_move(game.SHOP_REROLL.get_center())
	return a and game.hover_btn == "reroll"
