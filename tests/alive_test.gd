extends Node

# v6.9 候選動物「活體」節奏回歸測試
#   godot --headless --fixed-fps 120 --quit-after 900 --path . "res://tests/alive_test.tscn"
# 驗：手牌／商店／擺放預覽用的 _alive_pose 是純計算（不建節點、不動物理）、
#     小鳥用跳的、大隻只呼吸、每隻相位錯開、Squash & Stretch 體積守恆、
#     而且節奏跟動物園共用同一套 ZooArt.tempo_of

const DB = preload("res://scripts/v4/part_db.gd")
const ZART = preload("res://scripts/v4/zoo_art.gd")

var game: Node2D = null
var fails := 0


func _check(name: String, ok: bool, info: String = "") -> void:
	if not ok:
		fails += 1
	print("CHECK %s %s %s" % [name, "OK" if ok else "FAIL", info])


func _ready() -> void:
	game = load("res://Game.tscn").instantiate()
	game.prologue_seen = true
	add_child(game)
	await get_tree().process_frame
	game.start_run("nail")
	await get_tree().process_frame

	# 找兩隻天區動物（看相位是否錯開）＋一隻大隻陸地動物
	var birds: Array = []
	var big := ""
	for id in DB.card_ids():
		var d: Dictionary = DB.def(String(id))
		var area := int(d.get("w", 1)) * int(d.get("h", 1))
		if String(d.get("region", "")) == "sky" and birds.size() < 2:
			birds.append(String(id))
		if big == "" and String(d.get("region", "")) == "land" and area >= 4:
			big = String(id)
	_check("alive_found_targets", birds.size() == 2 and big != "",
		"birds=%s big=%s" % [str(birds), big])
	if birds.size() < 2 or big == "":
		print("ALIVE RESULT FAIL (%d fail)" % fails)
		return

	var bird := String(birds[0])
	var bird2 := String(birds[1])

	# ① 純計算：同一時間點呼叫兩次要完全一樣
	var p0: Dictionary = game._alive_pose(bird, 1.234)
	var p1: Dictionary = game._alive_pose(bird, 1.234)
	_check("alive_deterministic",
		is_equal_approx(float(p0["hop"]), float(p1["hop"]))
		and is_equal_approx(float(p0["kx"]), float(p1["kx"]))
		and is_equal_approx(float(p0["ky"]), float(p1["ky"])))

	# ② Squash & Stretch 體積守恆（橫脹縱縮加起來維持 2）
	var vol_ok := true
	for k in 60:
		var pk: Dictionary = game._alive_pose(bird, float(k) * 0.05)
		if absf(float(pk["kx"]) + float(pk["ky"]) - 2.0) > 0.001:
			vol_ok = false
	_check("alive_volume", vol_ok, "kx+ky=%.4f" % (float(p0["kx"]) + float(p0["ky"])))

	# ③ 小鳥會跳（一段時間內 hop 有高有低）；大隻只呼吸、不跳
	var bmin := 1e9
	var bmax := -1e9
	var hmax := -1e9
	for k in 240:
		var tt := float(k) * 0.02
		var pb: Dictionary = game._alive_pose(bird, tt)
		bmin = minf(bmin, float(pb["hop"]))
		bmax = maxf(bmax, float(pb["hop"]))
		var ph: Dictionary = game._alive_pose(big, tt)
		hmax = maxf(hmax, float(ph["hop"]))
	_check("alive_bird_hops", bmax - bmin > 3.0, "hop %.1f~%.1f" % [bmin, bmax])
	_check("alive_big_no_hop", hmax < 0.01, "hop max=%.2f" % hmax)

	# ④ 同一時刻兩隻小鳥的姿態不一樣（相位錯開，整排手牌不會同步呼吸）
	var pa: Dictionary = game._alive_pose(bird, 2.0)
	var pb2: Dictionary = game._alive_pose(bird2, 2.0)
	_check("alive_phase_off", not is_equal_approx(float(pa["kx"]), float(pb2["kx"])),
		"kx %.4f vs %.4f" % [float(pa["kx"]), float(pb2["kx"])])

	# ⑤ 節奏來源跟動物園同一套（tempo_of 只有一份，zoo_ui 直接轉呼叫）
	var tp := ZART.tempo_of(bird, DB.def(bird))
	var tp_big := ZART.tempo_of(big, DB.def(big))
	_check("alive_tempo_shared",
		float(tp["hop_freq"]) > 0.0 and float(tp_big["hop_freq"]) <= 0.0,
		"bird hop_freq=%.1f big hop_freq=%.1f" % [float(tp["hop_freq"]), float(tp_big["hop_freq"])])
	var zoo_tp: Dictionary = game.zoo._tempo_of(bird, DB.def(bird))
	_check("alive_zoo_same", float(zoo_tp["speed"]) == float(tp["speed"]))

	# ⑥ 純計算不長節點：連算 60 次，場景子節點數不變（不偷偷生成展示節點／碰撞體）
	var n0 := game.get_child_count()
	for k in 60:
		game._alive_pose(bird, float(k) * 0.03)
	_check("alive_no_nodes", game.get_child_count() == n0, "children %d → %d" % [n0, game.get_child_count()])

	# ⑦ 動物園那套幾何尺寸沒被動到（候選動畫只在繪製層，改不到盤面定義）
	var d_bird: Dictionary = DB.def(bird)
	_check("alive_geom_intact",
		ZART.foot_px(d_bird) == Vector2(float(int(d_bird["w"])) * float(game.G.CELL),
			float(int(d_bird["h"])) * float(game.G.CELL)))

	# ⑧ v6.9.1 預覽的動物是「走」過去的：畫面位置落後指標，但放手落點 drag_pos 完全不動
	if game.hand.is_empty():
		_check("ghost_walk_setup", false, "手牌空的，沒法測拖曳")
	else:
		game.drag_idx = 0
		game.ghost_on = false
		game.drag_pos = Vector2(300, 600)
		game._tick_ghost_walk(1.0 / 60.0)
		_check("ghost_starts_on_target", game.ghost_vis.distance_to(Vector2(300, 600)) < 0.01,
			"start=%.1f" % game.ghost_vis.distance_to(Vector2(300, 600)))
		game.drag_pos = Vector2(520, 900)
		game._tick_ghost_walk(1.0 / 60.0)
		var lag: float = game.ghost_vis.distance_to(Vector2(520, 900))
		_check("ghost_walks_behind", lag > 3.0 and lag <= 26.5, "一步之後還差 %.1f px" % lag)
		_check("ghost_target_untouched", game.drag_pos == Vector2(520, 900))
		for k in 90:
			game._tick_ghost_walk(1.0 / 60.0)
		_check("ghost_catches_up", game.ghost_vis.distance_to(Vector2(520, 900)) < 0.6,
			"追到剩 %.2f px" % game.ghost_vis.distance_to(Vector2(520, 900)))
		game.drag_idx = -1
		game._tick_ghost_walk(1.0 / 60.0)
		_check("ghost_off_when_idle", not game.ghost_on)
		# ⑩ v6.9.4：手指還壓在手牌台上（還沒抓上去）時，盤面上不該先站一隻預覽
		game.place_left = 99
		game.drag_idx = 0
		game.drag_rot = 0
		game.ghost_on = false
		game._drag_update(Vector2(360, 1190))      # 手牌面板裡
		game._tick_ghost_walk(1.0 / 60.0)
		_check("ghost_hidden_over_hand", (not game.ghost_on) and game.drag_quiet,
			"quiet=%s drag_pos.y=%.0f" % [str(game.drag_quiet), game.drag_pos.y])
		game._drag_update(Vector2(360, 700))       # 離開手牌台、真的拖上盤面
		for k in 4:
			game._tick_ghost_walk(1.0 / 60.0)
		var lag2: float = game.ghost_vis.distance_to(Vector2(360, 700))
		_check("ghost_starts_at_finger", game.ghost_on and lag2 < 40.0, "lag=%.1f" % lag2)
		game.drag_idx = -1
		game._tick_ghost_walk(1.0 / 60.0)

	# ⑨ v6.9.2 手牌拆框：動物自由站在手牌台上，縮放要塞得進格子、晃動不會走出自己的命中範圍
	var fit_ok := true
	var fit_info := ""
	for id2 in DB.card_ids():
		var d2: Dictionary = DB.def(String(id2))
		var kk: float = game._hand_beast_k(d2)
		var box: Vector2 = ZART.zoo_size(d2) * kk
		if box.x > 78.5 or box.y > 36.5 or kk > 1.0001:
			fit_ok = false
			fit_info = "%s %.0fx%.0f" % [String(id2), box.x, box.y]
	_check("hand_beast_fits", fit_ok, fit_info)
	var roam_ok := true
	var moved := 0.0
	var x0: float = game._hand_at_x(0)
	var panel: Rect2 = game._hand_panel()
	for k2 in 900:
		game._tick_hand_walk(1.0 / 60.0)
		var x0b: float = game._hand_at_x(0)
		moved = maxf(moved, absf(x0b - x0))
		for j in game.hand.size():
			var xj: float = game._hand_at_x(j)
			if xj < panel.position.x - 1.0 or xj > panel.end.x + 1.0:
				roam_ok = false
	_check("hand_roam_across_shelf", roam_ok and moved > 20.0, "移動 %.1f px" % moved)
	# 動物走到哪就抓得到哪：把第一隻推到最右邊，點牠身上要回傳第 0 張
	var far_x: float = panel.end.x - 40.0
	if game.hand_walk.size() > 0:
		game.hand_walk[0]["x"] = far_x
		game.hand_walk[0]["tx"] = far_x
	var hit: int = game._hand_at(Vector2(far_x, game.HAND_Y + 25.0))
	_check("hand_hit_follows_animal", hit == 0, "hit=%d" % hit)

	print("ALIVE RESULT %s (%d fail)" % ["OK" if fails == 0 else "FAIL", fails])
