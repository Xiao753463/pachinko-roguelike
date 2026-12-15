extends Node2D

var main: Node2D

func _ready() -> void:
	main = load("res://Build.tscn").instantiate()
	add_child(main)
	await get_tree().process_frame
	# 1) 選流派：點第一張卡片
	main._handle_press(Vector2(140, 400))
	print("after school press state=", main.state, " deck=", main.deck.size())
	# 2) 拖一張零件到盤面
	var before: int = main.placed.size()
	var r: Rect2 = main._hand_rect(0)
	var id := String(main.hand[0]["id"])
	main._handle_press(r.get_center())
	main._drag_update(Vector2(360, 500))
	print("drag_idx=", main.drag_idx, " cell=", main.drag_cell, " valid=", main.drag_valid)
	main._handle_release(Vector2(360, 500))
	print("placed ", before, " -> ", main.placed.size(), " hand0.placed=", main.hand[0]["placed"], " id=", id)
	# 3) 右鍵收回
	main._remove_part(main.placed.size() - 1)
	print("after remove placed=", main.placed.size(), " hand0.placed=", main.hand[0]["placed"])
	# 4) 確定 → 發射 → 點盤面發射
	main._handle_press(Vector2(360, 1139))
	print("state after confirm=", main.state)
	main.state = "fire"
	main._handle_press(Vector2(360, 600))
	print("balls_left after board click=", main.balls_left, " balls=", main.ball_nodes.size())
	get_tree().quit()
