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
#   shelf_no_overlap     HUD 道具架（一般關／魔王關、0～上限件）不壓到手牌、按鈕、資訊框，點得到且不搶手牌
#   top_no_overlap       頂部介面（資訊列、代幣、道具架、魔王橫幅、訊息）彼此不重疊，也不碰發射軌道與軌道上的小豬
#   boss_chips_fit       第 3／6／9 關＋最長的手段組合：每一項都畫得出來，且在橫幅內
#   block_*              放不下的原因：拖曳、點放、搬動、旋轉失敗都說得出同一套原因；放回手牌與取消不誤報
#   zap_*                電擊柵欄放電：每次觸電都重播且不疊、手套是擋下版、拆掉就斷弧、飄字不蓋小豬不疊行、時間到收掉、不動全域亂數
#   block_tag_area       原因小牌在每個落點都留在盤面範圍內，不碰頂部介面、軌道、托盤，也不在指尖底下
#   codex_relic_fit      圖鑑道具卡的說明全部排得進卡片，卡片不壓到分頁按鈕
#   sell_loot_warn       賣魔王專屬道具的第一次點擊要加註「買不回來」，一般道具不加，第一次點都不會賣掉
#   shelf_drag_quiet     拖著手牌經過道具架不跳道具說明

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
	_check("shelf_no_overlap", _shelf_no_overlap())
	_check("shelf_drag_quiet", _shelf_drag_quiet())
	_check("top_no_overlap", _top_no_overlap())
	_check("boss_chips_fit", _boss_chips_fit())
	_block_reasons()
	_check("block_tag_area", _block_tag_area())
	_zap_checks()
	_check("codex_relic_fit", _codex_relic_fit())
	_check("sell_loot_warn", _sell_loot_warn())
	_shot_bar_checks()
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


# 道具架 vs 手牌：手牌 1～8 張（目前規則最多 4 張，多測幾張當餘裕）× 道具 0～SLOTS_MAX 件 × 一般／魔王關
func _shelf_no_overlap() -> bool:
	var ok := true
	var view := Rect2(0, 0, G.VIEW_W, G.VIEW_H)
	for lv in [1, 3]:
		game.level = lv
		game._start_level()
		game.state = "build"
		game.cam_zoom = 1.0
		game.place_left = 99   # 只驗位置：每張都點得起來
		var hand0: Array = game.hand.duplicate(true)
		for nr in game.RDB.SLOTS_MAX + 1:
			game.relics = game.RDB.RELICS.keys().slice(0, nr)
			for nh in range(1, 9):
				game.hand.clear()
				for k in nh:
					game.hand.append(hand0[k % hand0.size()].duplicate(true))
				var solid: Array = [game._hand_panel(), game.BTN_MAIN, game.INFO_BOX, game.SCORE_BOX]
				for k in nh:
					solid.append(game._hand_rect(k))
					_click(game._hand_rect(k).get_center())
					ok = ok and game.hover_relic == "" and game.drag_idx == k
					game.drag_idx = -1
				for i in nr:
					var hit: Rect2 = game._hud_relic_rect(i).grow(3.0)
					ok = ok and view.encloses(hit)
					for r in solid:
						ok = ok and not hit.intersects(r)
					_click(hit.get_center())
					ok = ok and game.hover_relic == "hud:%d" % i and game.hover_card == -1 \
						and game.drag_idx == -1 and game.state == "build"
		game.hand = hand0
		print("  level %d boss=%s shelf y=%.0f ok=%s" % [lv, str(game.boss), game._hud_relic_rect(0).position.y, str(ok)])
	return ok


func _shelf_drag_quiet() -> bool:
	game.drag_idx = 0
	_move(game._hud_relic_rect(0).get_center())
	var ok: bool = game.hover_relic == ""
	game.drag_idx = -1
	_move(game._hud_relic_rect(0).get_center())
	return ok and game.hover_relic == "hud:0"


# 某個方框離軌道（弧形外殼＋直軌＋青色警示嘴＋沿軌道跑的小豬）最近多遠；< 0 就是重疊
func _rail_gap(r: Rect2) -> float:
	var ctr := Vector2(G.ARC_CX, G.ARC_CY)
	var gap := INF
	var rr := G.RAIL_CH_X - G.ARC_CX
	for i in 61:
		var a := deg_to_rad((G.ARC_DEG + 11.0) * float(i) / 60.0)
		var dir := Vector2(cos(a), -sin(a))
		# 外緣線（含描邊 2.5）；內側整段弧帶用中線±半寬涵蓋
		for q in [[ctr + dir * (G.RAIL_R_OUT - 3.0), 2.5], [ctr + dir * rr, G.BALL_R if rad_to_deg(a) <= G.ARC_DEG else 0.0]]:
			var p: Vector2 = q[0]
			gap = minf(gap, p.distance_to(p.clamp(r.position, r.end)) - float(q[1]))
	var side := Rect2(G.ARC_CX + G.RAIL_R_IN, G.ARC_CY, G.RAIL_R_OUT - G.RAIL_R_IN, G.RAIL_BOT - G.ARC_CY)
	return -1.0 if r.intersects(side) else gap


func _top_no_overlap() -> bool:
	var ok := true
	var font: Font = game._get_ui_font()
	for lv in [1, 3, 6, 9]:
		game.relics = game.RDB.RELICS.keys().slice(0, game.RDB.SLOTS_MAX)
		game.level = lv
		game._start_level()
		var msg: Rect2 = game._message_rect(font, game.message, 12)
		var rects: Array = [game.HUD_BAR.grow(2.5), game.HUD_COIN.grow(1.5), msg.grow(2.0)]
		for i in game.relics.size():
			rects.append(game._hud_relic_rect(i).grow(3.0))
		if game.boss:
			rects.append(game.BOSS_BAR.grow(2.25))
		var gap := INF
		for i in rects.size():
			gap = minf(gap, _rail_gap(rects[i]))
			for j in range(i + 1, rects.size()):
				# 相鄰徽章的點擊範圍剛好貼齊，縮一點點再比
				if (rects[i] as Rect2).grow(-0.05).intersects((rects[j] as Rect2).grow(-0.05)):
					print("  level %d overlap %s %s" % [lv, rects[i], rects[j]])
					ok = false
		print("  level %d rail gap %.1f msg w=%.0f" % [lv, gap, msg.size.x])
		ok = ok and gap > 0.0 and msg.size.x <= game.HUD_RIGHT - game.HUD_LEFT
	return ok


func _boss_chips_fit() -> bool:
	var ok := true
	var font: Font = game._get_ui_font()
	for lv in [3, 6, 9]:
		game.level = lv
		game._start_level()
		var rects: Array = game._boss_chip_rects(font)
		ok = ok and rects.size() == game.boss_mods.size()
		for r in rects:
			ok = ok and game.BOSS_BAR.encloses(r)
		print("  level %d chips %d/%d" % [lv, rects.size(), game.boss_mods.size()])
	return ok


# 盤面清空、手牌第 0 張換成指定動物，按住卡片準備拖
func _grab(id: String) -> void:
	game.message = ""
	game.message_t = 0.0
	game.block_hint_t = 0.0
	game._cancel_stale_drag()
	game.hand[0] = {"id": id, "placed": false, "part": -1, "rot": 0, "spent": 0}
	game.place_left = 9
	_click(game._hand_rect(0).get_center())
	game.drag_tap_ok = false


func _drop_at(cx: int, cy: int) -> void:
	var p := G.cell_center(float(cx), float(cy), 2.0, 2.0)
	game._pointer_move(p)
	game._on_release(p)


func _said(why: String) -> bool:
	return String(game.message).contains(why) and game.block_hint_t > 0.0 and String(game.block_hint["text"]).contains(why) \
		and game.drag_idx == -1 and game.move_idx == -1


func _block_reasons() -> void:
	game.level = 1
	game._start_level()
	game.state = "build"
	var b = game.board
	b.reset()
	b.place_hazard("fence", 8, 20, 150)
	b.place_seed("stone", 16, 20)
	b.place("lion", 20, 20, 0)
	game.ban_rects = [Rect2(4, 26, 8, 3)]
	for q in [["hazard", 8, 21, "被電擊柵欄擋住"], ["peg", 16, 20, "被園方鐵樁擋住"], ["animal", 20, 20, "會撞到"],
			["bounds_l", -1, 22, "超出盤面"], ["bounds_r", 27, 22, "超出盤面"], ["region", 4, 4, "只能放在陸區"], ["ban", 6, 27, "封鎖線"]]:
		_grab("armadillo")
		_drop_at(int(q[1]), int(q[2]))
		_check("block_drag_%s" % q[0], _said(String(q[3])) and not bool(game.hand[0]["placed"]))
	for q in [["bounds_t", "sparrow", -1], ["bounds_b", "duck", 40]]:
		_grab(q[1])
		_drop_at(12, q[2])
		_check("block_drag_%s" % q[0], _said("超出盤面"))
	# 點一下抓起 → 點壞位置：仍抓著，訊息說原因
	_grab("armadillo")
	game.drag_hold = true
	game._pointer_move(G.cell_center(8, 21, 2, 2))
	_click(G.cell_center(8, 21, 2, 2))
	_check("block_hold", String(game.message).contains("被電擊柵欄擋住") and game.drag_idx == 0)
	# 派遣點不夠
	game.place_left = 0
	game._drag_update(G.cell_center(14, 24, 2, 2))
	_check("block_afford", game._drag_block_text().contains("派遣點不夠"))
	game._hold_cancel()
	# 正常操作不誤報：拖回手牌、Esc 取消、成功放下
	_grab("armadillo")
	game._pointer_move(G.cell_center(8, 21, 2, 2))
	var home: Vector2 = game._hand_panel().get_center()
	game._pointer_move(home)
	var quiet: bool = game._drag_block_text() == ""
	game._on_release(home)
	_check("block_quiet_hand", quiet and game.message == "" and game.block_hint_t == 0.0 and game.drag_idx == -1)
	_grab("armadillo")
	game._pointer_move(G.cell_center(8, 21, 2, 2))
	game._hold_cancel()
	_check("block_quiet_cancel", game.message == "" and game.block_hint_t == 0.0)
	_grab("armadillo")
	_drop_at(14, 24)
	_check("block_quiet_ok", bool(game.hand[0]["placed"]) and game.block_hint_t == 0.0)
	# 搬動盤面上的夥伴：放不下就回原位並說原因；回原位也不誤報
	var mi: int = game.hand[0]["part"]
	var home_cell := Vector2i(int(b.parts[mi]["cx"]), int(b.parts[mi]["cy"]))
	game._begin_move(mi, G.cell_center(14, 24, 2, 2))
	game.move_tap_ok = false
	_drop_at(16, 20)
	_check("block_move", _said("被園方鐵樁擋住") and Vector2i(int(b.parts[mi]["cx"]), int(b.parts[mi]["cy"])) == home_cell)
	game.message = ""
	game._begin_move(mi, G.cell_center(14, 24, 2, 2))
	game.move_tap_ok = false
	_drop_at(14, 24)
	_check("block_quiet_move_back", game.message == "" and game.block_hint_t == 0.0)
	# 旋轉失敗：長頸鹿兩側都有鐵樁
	b.reset()
	var gi: int = b.place("giraffe", 12, 22, 0)
	var gp: Dictionary = b.parts[gi]
	for y in range(18, 27):
		for x in range(8, 21):
			b.place_seed("stone", x, y)
	game._begin_move(gi, b.raw_rect_of(gp).get_center())
	game._tap_rotate(gi)
	game.move_idx = -1
	_check("block_rotate", _said("擋住") and String(game.message).contains("轉不過去") and int(gp["rot"]) == 0)
	game.ban_rects = []


func _codex_relic_fit() -> bool:
	var font: Font = game._get_ui_font()
	game.codex_tab = 2
	var ids: Array = game._codex_items()
	var ok := true
	for i in ids.size():
		var r: Rect2 = game._codex_rect(i, ids.size())
		var n: int = game._tidy_lines(font, String(game.RDB.def(String(ids[i]))["desc"]), r.size.x - 22.0, 10).size()
		# 說明從卡片上緣 +56 起，第 n 行基線在 +70 + 15×(n-1)，下緣留 4 px
		if 70.0 + 15.0 * float(n - 1) + 4.0 > r.size.y or r.end.y > game.CDX_TAB_RELICS.position.y:
			print("  %s lines=%d %s" % [ids[i], n, r])
			ok = false
	game.codex_tab = 0
	return ok


func _sell_loot_warn() -> bool:
	game.state = "shop"
	game.relics = ["whistle", "ground_hammer", "office_key"]
	var ok := true
	for i in 3:
		game.relic_sell_pick = -1
		_click(game._held_rect(i, game.SHOP_HELD_Y).get_center())
		ok = ok and game.relics.size() == 3 and String(game.shop_note).contains("買不回來") == (i > 0)
	game.relic_sell_pick = -1
	game.relics = []
	return ok


func _block_tag_area() -> bool:
	var ok := true
	var font: Font = game._get_ui_font()
	var texts: Array = ["超出盤面", "被電擊柵欄等 12 個擋住"]
	for id in DB.card_ids():
		texts.append(game._block_text(String(id), {"reason": "region"}))
	for bz in [false, true]:
		game.boss = bz
		var top: float = game._message_rect(font, "測", 12).end.y + 2.0
		var area := Rect2(24, top, 634 - 24, 962 - top)
		for sz in [2, 4, 6]:
			for cy in range(-3, 42):
				for cx in range(-3, 29):
					var r := G.cell_rect(cx, cy, sz, sz)
					for t in texts:
						var tag: Rect2 = game._block_tag_rect(font, r, String(t))
						var tip := r.get_center()
						if not area.encloses(tag.grow(2.0)) or tag.grow(8.0).has_point(tip):
							if ok:
								print("  tag %s ghost %s %s boss=%s" % [tag, r, t, bz])
							ok = false
	game.boss = false
	return ok


func _zap_ball(at: Vector2) -> RigidBody2D:
	var b: RigidBody2D = game.balls.spawn(at, Vector2.ZERO, Color.WHITE, 0, {}, "basic")
	b.freeze = true
	b.set_meta("raw", 100.0)
	return b


func _zap_checks() -> void:
	game.relics = []
	game._sync_relics()
	game.level = 1
	game._start_level()
	game.board.reset()
	var d: Dictionary = DB.def("fence")
	var f: int = game.board.place_hazard("fence", 10, 20, 30)
	var p: Dictionary = game.board.parts[f]
	var at: Vector2 = game.board.center_of(p) + Vector2(0, -38)
	p["hp"] = 9
	_check("zap_idle_live", game.zaps.is_empty() and game._hazard_live(p))
	var b := _zap_ball(at)
	game.balls._hazard_hit(b, p, d, f)
	_check("zap_hit", game.zaps.size() == 1 and not game.zaps[0]["block"] and game.zaps[0]["linked"] and game._hazard_live(p))
	# 同一隻再撞：規則又電一次，放電從頭重播、仍然只有一份；飄字原地換新，也只有一份
	game._update_zaps(0.2)
	game.balls._hazard_hit(b, p, d, f)
	_check("zap_replay", float(b.get_meta("raw")) == 100.0 - 2.0 * float(d["drain_pts"]) and game.zaps.size() == 1 \
		and float(game.zaps[0]["t"]) == 0.0 and _shocks().size() == 1 and int(_shocks()[0]["row"]) == 0)
	# 貼著抖動（fresh＝false）規則不電，畫面也不重播
	game._update_zaps(0.1)
	game.balls._hazard_hit(b, p, d, f, false)
	_check("zap_not_fresh", game.zaps.size() == 1 and is_equal_approx(float(game.zaps[0]["t"]), 0.1))
	_check("zap_float_clear", absf(float((_shocks()[0]["p"] as Vector2).y) - b.position.y) > 60.0)
	var b2 := _zap_ball(at + Vector2(60, 0))
	_check("zap_next_ball_live", game._hazard_live(p))
	game.balls.no_drain_pts = true
	game.balls._hazard_hit(b2, p, d, f)
	_check("zap_block", game.zaps.size() == 2 and game.zaps[1]["block"] and float(b2.get_meta("raw")) == 100.0)
	game.balls.no_drain_pts = false
	# 撞壞的那一下：小豬還帶電，但柵欄已經沒了，不再拉電弧
	var b3 := _zap_ball(at)
	p["hp"] = 1
	game.balls._hazard_hit(b3, p, d, f)
	game._update_zaps(0.0)
	_check("zap_dead_not_live", not game._hazard_live(p))
	_check("zap_broken", not game.board.alive(p) and game.zaps.size() == 3 and not game.zaps[2]["linked"])
	game._update_zaps(1.0)
	_check("zap_end", game.zaps.is_empty())
	# 放電的更新與上限都不碰全域亂數
	seed(77)
	var want := randi()
	seed(77)
	for i in 12:
		game._add_zap([b, b2, b3][i % 3], p, i % 2 == 0)
		game._update_zaps(0.01)
	_check("zap_no_global_rng", randi() == want and game.zaps.size() == 3)
	for q in [b, b2, b3]:
		game.balls.balls.erase(q)
		q.free()
	game._update_zaps(0.01)
	_check("zap_ball_gone", game.zaps.is_empty())
	# 五隻同時觸電：最多三行，行與行不重疊
	game.board.reset()
	game.floaters.clear()
	f = game.board.place_hazard("fence", 10, 20, 0)
	p = game.board.parts[f]
	p["hp"] = 99
	var many: Array = []
	for i in 5:
		many.append(_zap_ball(game.board.center_of(p) + Vector2(float(i) * 8.0 - 16.0, -37)))
		game.balls._hazard_hit(many[i], p, d, f)
	var ys: Array = _shocks().map(func(q): return float(q["p"].y))
	ys.sort()
	_check("zap_float_rows", ys.size() == 3 and ys[1] - ys[0] > 20.0 and ys[2] - ys[1] > 20.0)
	for q in many:
		game.balls.balls.erase(q)
		q.free()
	game._update_floaters(0.1)
	# 救援提示：分母跟規則的上限一致
	var nb := _zap_ball(Vector2(300, 600))
	game.floaters.clear()
	game.on_ball_nudge(nb, 1)
	_check("nudge_max", String(game.floaters[0]["text"]).ends_with("1/%d" % game.balls.MAX_NUDGE))
	game.balls.balls.erase(nb)
	nb.free()


# 算式條：畫面上的「接力 × 聲勢 × 管理費」取整後一定等於這投分數；不壓到操作區；黏鼠板寫出減半前後
func _shot_bar_checks() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var bad := 0
	for tax in [1.0, 0.85]:
		game.score_tax = tax
		for i in 4000:
			game.balls.clear_all()
			game.score.combo = rng.randi_range(0, 400)
			game.score.hype_pool = rng.randf_range(0.0, 60000.0) if i % 9 != 0 else 0.0
			var e: Dictionary = game._shot_eq()
			var v := roundf(String(e["hype_s"]).to_float() * float(e["relay"]) * tax)
			if v != float(e["score"]) or absf(String(e["hype_s"]).to_float() - float(e["hype"])) > 1.11:
				bad += 1
	_check("shot_eq_exact", bad == 0)
	game.score_tax = 1.0
	game.score.begin_shot()
	var box: Rect2 = game.SHOT_BAR.grow(2.5)
	_check("shot_bar_clear", Rect2(0, 0, 720, 1430).encloses(box) and not box.intersects(game.BTN_MAIN.grow(2.0))
		and not box.intersects(game.INFO_BOX.grow(2.0)) and not box.intersects(game.SCORE_BOX.grow(2.0)))
	var b := _zap_ball(Vector2(300, 600))
	game.floaters.clear()
	game.on_hazard_effect(b, {}, game.DB.def("glue"), {"combo": 7, "before": 13, "after": 6})
	_check("glue_half_text", String(game.floaters[0]["text"]).contains("13→6"))
	_check("glue_half_desc", String(game._effect_summary(game.DB.def("glue"))).contains("接力 ×0.5"))
	game.balls.balls.erase(b)
	b.free()


func _shocks() -> Array:
	return game.floaters.filter(func(q): return q.has("shock"))
