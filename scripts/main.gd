extends Node2D

# ===== Machine tuning =====
const BALL_SCENE_RADIUS := 8.0
const MAX_ACTIVE_BALLS := 30
const FIRE_COOLDOWN := 0.10
# 同じ力道でも経路が変わるようにするための発射ばらつき。
# 速度 ±2.5%、銃口位置 ±1.5px / ±1px。
const LAUNCH_JITTER_SPEED := 0.012
const LAUNCH_JITTER_X := 1.5
const LAUNCH_JITTER_Y := 1.0
# コリジョンレイヤ。ガイド（発射レーン＝弧＝下料口）の中にいる玉は
# LAYER_GUIDE_BALL に切り替えて玉同士をすり抜けさせる。0.1 秒間隔で
# 1 本の 32px 通路に玉を送ると、後続が先行を弾き落としてしまうため。
const LAYER_WORLD := 1
const LAYER_BOARD_BALL := 2
const LAYER_GUIDE_BALL := 3
# 9:16 化。The extra 380 px goes entirely into the nail field (7 more rows) and the
# funnel below it; the top of the machine (arc, chute, launch geometry) is untouched
# so the tuned 70-degree parabola still holds. Everything below the field is moved
# down by DROP, and the launch speed is re-derived so the ball still ARRIVES at the
# arc with exactly the old speed: v' = sqrt(v^2 + 2*g*DROP), g = 980 px/s^2.
const DROP := 384.0
const VIEW := Vector2(720, 1280)
const BOARD := Rect2(55, 75, 610, 735 + DROP)
const LAUNCH_POS := Vector2(699, 755 + DROP)
const LAUNCH_SPEED_MIN := 1546.0     # == sqrt(1280^2 + 2*980*384)
const LAUNCH_SPEED_MAX := 1820.0     # == sqrt(1600^2 + 2*980*384)
const BALL_COLORS := [Color("#e8edf2"), Color("#c7d5e5"), Color("#f4d58d")]

# ===== 天レール（feed rail） =====
# 90 度で水平に抜ける天レール。半径 40/72 のまま、弧心を右へ寄せて内周が
# 発射レーンの左レール (x=676) に接するようにしている。
# 弧の頂点は y=91、玉は y=107 を水平に抜ける。第一列の釘 (y=165) の頭は
# y=159.5 なので 50px 以上のクリアランスがあり、出た直後に釘へ突っ込まず
# しばらく自然落下してから盤面に入る。
const ARC_CENTER := Vector2(636.0, 218.0)
const ARC_DEGREES := 70.0
const ARC_RADII := [40.0, 72.0]      # inner / outer feed rail, 32 px channel
const ARC_STEPS := 18
const CHUTE_LENGTH := 46.0
const GUIDE_BOUNCE := 0.05
const GUIDE_FRICTION := 0.03
const FEED_BOUNCE := 0.02
const FEED_FRICTION := 0.02
const FEED_THICKNESS := 8.0

# ===== 盤面配置 =====
const CENTER_UNIT := Rect2(265, 352, 190, 143)   # 中央役物
const CENTER_ROOF_PEAK := Vector2(360, 325)
const START_POCKET_POS := Vector2(360, 630 + DROP)      # ヘソ（始動口）
const START_POCKET_SIZE := Vector2(24, 12)
const START_POCKET_FRAME := Vector2(68, 28)      # 見た目の受け皿（当たり判定は穴だけ）
const ATTACKER_POS := Vector2(360, 692 + DROP)          # 大入賞口
const ATTACKER_SIZE := Vector2(200, 30)
const GENERAL_SIZE := Vector2(10, 6)             # 当たり判定＝実際の穴
const GENERAL_FRAME := Vector2(38, 17)           # 見た目のプレート
const GENERAL_POCKETS := [
	Vector2(118, 300), Vector2(602, 300), Vector2(118, 470), Vector2(602, 470)
]
const WINDMILL_POS := [
	# 下段の風車は寄りレールの真上に置くと「風車＋レール」の V 字ポケットが
	# できて玉が永久に噛む（実測 5/80 が同一座標 192,564 で回収された）。
	# 風車とレールの間を玉 2 個分以上あけて、下をそのまま流れるようにする。
	Vector2(215, 300), Vector2(505, 300), Vector2(215, 745), Vector2(505, 745)
]
const YORI_LEFT_A := Vector2(165, 506 + DROP)
const YORI_LEFT_B := Vector2(300, 560 + DROP)
const YORI_RIGHT_A := Vector2(555, 506 + DROP)
const YORI_RIGHT_B := Vector2(420, 560 + DROP)

# 釘配列（実機に近い密度：釘間隔 ≒ ボール 3 個分）
const PEG_LEFT := 88.0
const PEG_TOP := 165.0
const PEG_COLS := 12
const PEG_ROWS := 17
const PEG_ROW_LIMIT := 850.0      # no nails below the 寄り rails
const PEG_COL_GAP := 48.0
const PEG_ROW_GAP := 42.0

# ===== 出玉ルール =====
const START_BALLS := 250          # 貸玉
const TARGET_WON := 600           # 目標累計出玉
const PAY_GENERAL := 3            # 一般入賞口
const PAY_START := 3              # ヘソ
const PAY_ATTACK := 15            # 大入賞口 1 個
const START_ODDS := 25            # 始動抽選 1/25（体験を短くするため実機より大幅に甘い）
const JACKPOT_ROUNDS := 4
const ROUND_BALL_LIMIT := 10
const ROUND_OPEN_SECONDS := 12.0
const ROUND_PAUSE_SECONDS := 1.2

# A ball that cannot move for this long is treated as drained. This keeps a
# wedged ball from permanently blocking its active-ball slot.
const STUCK_SPEED := 20.0
const STUCK_SECONDS := 3.0

var power := 0.58
# データランプ用カウンタ（ベース＝通常時のおおよその戻り率）
var shots_fired := 0
var general_hits := 0
var start_hits := 0
var attack_hits := 0
var recycled_balls := 0          # 詰まり回収（デバッグ用）
var held_balls := START_BALLS     # 持玉
var won_balls := 0                # 累計出玉
var active_balls := 0
var balls_spawned := 0
var fire_timer := 0.0
var game_state := "playing" # playing, won, lost
var jackpot_round := 0            # 0 = 非当たり
var jackpot_open := false
var jackpot_timer := 0.0
var jackpot_hits := 0
var jackpot_count := 0
var flash := 0.0
var pegs: Array[Vector2] = []
var pocket_visuals: Array[Dictionary] = []
var launcher_bar_rect := Rect2(175, 835 + DROP, 370, 18)
var message := ""

# ===== Roguelike run =====
# The run layer only *reads* the physics: characters change firing numbers, balls
# change the body that is spawned, relics hook into the combo/payout path, and
# cabinet cards rebuild the static geometry. Nothing in _build_board's core
# math changes, so the machine still behaves like the tuned 70-degree build.
var run: RunState = null
var stage := 1
var stage_won := 0
var stage_elapsed := 0.0   # informative only: there is no stage clock any more
var combo := 0
var combo_timer := 0.0
var combo_best := 0
var offer: Array = []
var offer_rects: Array[Rect2] = []
var char_rects: Array[Rect2] = []
var shard_count := 0
var _board_visual_visible := true
var held_bonus_shown := 0.0
# Board fittings are vars, not the consts above, because 機台 cards rebuild the
# machine between stages.
var windmills: Array[Vector2] = []
var general_pockets: Array[Vector2] = []
var yori_left_a := YORI_LEFT_A
var yori_left_b := YORI_LEFT_B
var yori_right_a := YORI_RIGHT_A
var yori_right_b := YORI_RIGHT_B
var peg_col_gap := PEG_COL_GAP
var pegs_to_remove := 0

# ===== 中央役物 LCD 動画 =====
# 動画を GIF 化 → 122 フレーム（12fps、往復再生でループ継ぎ目なし）→ 12 列の
# 雪碧図 1 枚に焼いてある。1 フレーム 200x141 で、画面の LCD は 158x111 なので
# 1.27 倍の解像度（等倍でなく少し大きく持って拡大時のぼけを抑える）。
const LCD_SHEET := "res://assets/lcd_sheet.png"
const LCD_COLS := 12
const LCD_FPS := 12.0
const LCD_FRAMES := 122
const LCD_FRAME_SIZE := Vector2(200, 141)
var lcd_tex: Texture2D = null
var lcd_time := 0.0


func _ready() -> void:
	run = RunState.new()
	_reset_geometry()
	_build_board()
	_load_lcd_sheet()
	fx_layer = FxLayer.new()
	fx_layer.items = fx
	fx_layer.z_index = 2
	add_child(fx_layer)
	# 画面揺れ lives on a Camera2D, NOT on this node's transform. Moving the parent
	# would translate every RigidBody2D child in world space every frame and the
	# balls stop registering nail contacts at all (measured: 176 shots, 0 hits, 0
	# 出玉 - the machine was silently dead). A camera moves only the view.
	cam = Camera2D.new()
	cam.anchor_mode = Camera2D.ANCHOR_MODE_FIXED_TOP_LEFT
	cam.position = Vector2.ZERO
	cam.enabled = true
	add_child(cam)
	_enter_select()
	queue_redraw()


# Fresh machine layout, before any 機台 card is applied.
func _reset_geometry() -> void:
	windmills.clear()
	for p in WINDMILL_POS:
		windmills.append(p)
	general_pockets.clear()
	for p in GENERAL_POCKETS:
		general_pockets.append(p)
	yori_left_a = YORI_LEFT_A
	yori_left_b = YORI_LEFT_B
	yori_right_a = YORI_RIGHT_A
	yori_right_b = YORI_RIGHT_B
	peg_col_gap = PEG_COL_GAP
	pegs_to_remove = 0


# Re-derive the layout from the cards taken so far.
func _refresh_geometry() -> void:
	_reset_geometry()
	if run.has_cabinet("add_mills"):
		windmills.append(Vector2(160, 412))
		windmills.append(Vector2(560, 412))
	if run.has_cabinet("wide_yori"):
		# Swing the 寄り rails outward: the mouth at the bottom goes 120 -> 148 px.
		yori_left_a += Vector2(-16, -6)
		yori_left_b += Vector2(-14, 0)
		yori_right_a += Vector2(16, -6)
		yori_right_b += Vector2(14, 0)
	if run.has_cabinet("extra_pockets"):
		# Flanking the 中央役物: outside its body, clear of the 寄り rails.
		general_pockets.append(Vector2(232, 420))
		general_pockets.append(Vector2(488, 420))
	if run.has_cabinet("peg_spread"):
		peg_col_gap = 54.0
	pegs_to_remove = run.peg_removal()


# 雪碧図は import 済みなら load() で、未 import（エディタ未起動）でも動くように
# 実ファイルから直接デコードするフォールバックを用意している。
func _load_lcd_sheet() -> void:
	if ResourceLoader.exists(LCD_SHEET):
		lcd_tex = load(LCD_SHEET)
	if lcd_tex == null:
		var path := ProjectSettings.globalize_path(LCD_SHEET)
		if not FileAccess.file_exists(path):
			path = LCD_SHEET
		var img := Image.load_from_file(path)
		if img != null:
			lcd_tex = ImageTexture.create_from_image(img)
	if lcd_tex == null:
		push_warning("LCD sheet missing: %s" % LCD_SHEET)


func _process(delta: float) -> void:
	fire_timer = maxf(0.0, fire_timer - delta)
	flash = maxf(0.0, flash - delta)
	lcd_time = fmod(lcd_time + delta, float(LCD_FRAMES) / LCD_FPS)
	_update_fx(delta)
	_update_shake(delta)
	_burn_embers(delta)
	if fx_layer != null:
		fx_layer.queue_redraw()
	_track_stuck_balls(delta)
	# HUD chain = the best chain still alive on the board; it dies with its ball.
	var live_chain := 0
	for child in get_children():
		if _is_ball(child):
			live_chain = maxi(live_chain, int(child.get_meta("chain", 0)))
	combo = live_chain
	if game_state == "playing":
		_update_jackpot(delta)
		# No stage clock (v0.9.1). v0.9.2: the goal is the 持玉 tray itself, so a
		# stage clears the moment `held_balls` reaches the target - the number you
		# chase and the number you can lose are the same one.
		stage_elapsed += delta
		if held_balls >= run.stage_target():
			_open_draft()
		elif held_balls <= 0 and active_balls <= 0 and jackpot_round == 0:
			game_state = "lost"
			message = "持玉が尽きた"
	elif game_state == "draft":
		_update_jackpot(delta)
	# Overlays are drawn by this node, so child nodes (balls, mills, sparks) would
	# punch through them. Hide them while a menu is up.
	_sync_board_visuals(game_state == "playing")
	queue_redraw()


func _sync_board_visuals(show_board: bool) -> void:
	if _board_visual_visible == show_board:
		return
	_board_visual_visible = show_board
	# A menu means the impact feedback is over: never shake a paused board.
	if not show_board:
		shake_amp = 0.0
		if cam != null:
			cam.offset = Vector2.ZERO
	for child in get_children():
		if child is RigidBody2D or child is Windmill or child is BallVisual or child is FxLayer:
			child.visible = show_board


# ガイド（戻りレーン・弧・下料口）の中では玉同士をすり抜けさせる。実機も
# 供給機構が 1 個ずつ送るので通路内で玉はぶつからない。盤面に出たら通常の
# 玉同士衝突に戻す。
func _update_ball_layer(body: RigidBody2D) -> void:
	var p := body.position
	var in_guide: bool = p.x > 660.0 or (p.y < ARC_CENTER.y + 12.0 and p.x > 540.0)
	if in_guide == bool(body.get_meta("in_guide", false)):
		return
	body.set_meta("in_guide", in_guide)
	if in_guide:
		body.collision_layer = 1 << (LAYER_GUIDE_BALL - 1)
		body.collision_mask = 1 << (LAYER_WORLD - 1)
	else:
		body.collision_layer = 1 << (LAYER_BOARD_BALL - 1)
		body.collision_mask = (1 << (LAYER_WORLD - 1)) | (1 << (LAYER_BOARD_BALL - 1))


func _track_stuck_balls(delta: float) -> void:
	for child in get_children():
		if not _is_ball(child):
			continue
		var body := child as RigidBody2D
		if body == null:
			continue
		if body.has_meta("scored"):
			continue
		# Bail out of anything that left the cabinet, whatever the reason.
		if body.position.y > 1180.0 or body.position.x < 0.0 or body.position.x > 720.0:
			body.set_meta("scored", true)
			body.queue_free()
			continue
		# Shards are short-lived debris: they never ride the guide ghost layer
		# (that would drop their world collision and let them fall through pegs).
		if not body.is_in_group("shards"):
			_update_ball_layer(body)
		var idle: float = body.get_meta("idle_time", 0.0)
		if body.linear_velocity.length() < STUCK_SPEED:
			idle += delta
		else:
			idle = 0.0
		body.set_meta("idle_time", idle)
		if idle > STUCK_SECONDS:
			body.set_meta("scored", true)
			recycled_balls += 1
			body.queue_free()


# ===== 大当たり進行 =====
func _update_jackpot(delta: float) -> void:
	if jackpot_round <= 0:
		return
	if jackpot_open:
		jackpot_timer -= delta
		if jackpot_timer <= 0.0 or jackpot_hits >= run.round_limit():
			jackpot_open = false
			jackpot_timer = ROUND_PAUSE_SECONDS
	else:
		jackpot_timer -= delta
		if jackpot_timer <= 0.0:
			if jackpot_round >= JACKPOT_ROUNDS:
				jackpot_round = 0
				message = "大当たり終了"
			else:
				jackpot_round += 1
				jackpot_hits = 0
				jackpot_open = true
				jackpot_timer = run.round_seconds()


func _start_jackpot() -> void:
	jackpot_count += 1
	jackpot_round = 1
	jackpot_hits = 0
	jackpot_open = true
	jackpot_timer = run.round_seconds()
	flash = 0.8
	message = "大当たり！ ラウンド 1"
	# Jackpot fanfare: a big gold burst at the centre unit plus a slow ring.
	_fx_burst(CENTER_UNIT.get_center(), Color("#ffcf5c"), 34, 1.6)
	_add_fx(CENTER_UNIT.get_center(), Vector2.ZERO, 0.9, Color("#ffe9a8"), 150.0, "ring")
	# The one event in the whole run that is allowed to slam the cabinet.
	_add_shake(SHAKE_JACKPOT)


func _roll_lottery() -> void:
	if jackpot_round > 0:
		message = "始動口 +%d球" % run.pay_start()
		return
	if randi() % run.odds() == 0:
		_start_jackpot()
	else:
		message = "始動口 +%d球" % run.pay_start()


func _award(count: int) -> void:
	held_balls += count
	won_balls += count
	stage_won += count
	if run != null:
		run.run_won = won_balls


# ===== 入力・発射 =====
func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		if _handle_overlay_click(event.position):
			return
		if game_state != "playing":
			return
		if launcher_bar_rect.grow(12).has_point(event.position):
			_set_power_from_mouse(event.position.x)
		else:
			# Tap anywhere on the machine to shoot (phone-style). Holding the
			# button keeps the power slider live via the motion branch below.
			_fire_ball()
	elif event is InputEventMouseMotion and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		if game_state == "playing" and launcher_bar_rect.grow(30).has_point(event.position):
			_set_power_from_mouse(event.position.x)
	elif event is InputEventKey and event.pressed and not event.echo:
		if game_state == "select":
			if event.keycode >= KEY_1 and event.keycode <= KEY_3:
				_choose_char(event.keycode - KEY_1)
		elif game_state == "draft":
			if event.keycode >= KEY_1 and event.keycode <= KEY_3 and offer.size() > 0:
				_apply_pick((event.keycode - KEY_1) % offer.size())
		elif event.keycode == KEY_SPACE:
			_fire_ball()
		elif event.keycode == KEY_R and (game_state == "won" or game_state == "lost"):
			_restart()


func _handle_overlay_click(pos: Vector2) -> bool:
	if game_state == "select":
		for i in char_rects.size():
			if char_rects[i].has_point(pos):
				_choose_char(i)
				return true
	elif game_state == "draft":
		for i in offer_rects.size():
			if offer_rects[i].has_point(pos):
				_apply_pick(i)
				return true
	return false


func _set_power_from_mouse(mouse_x: float) -> void:
	power = clampf((mouse_x - launcher_bar_rect.position.x) / launcher_bar_rect.size.x, 0.0, 1.0)
	queue_redraw()


func _fire_ball() -> void:
	if game_state != "playing" or fire_timer > 0.0 or active_balls >= run.max_active():
		return
	# 暴走・鐵雄: one free shot in every N. Keeps a broke run alive instead of
	# instantly ending it, which is what makes his "+10% speed" trade readable.
	var cost := 1
	var free_n := int(run.char_def()["free"])
	if free_n > 0 and shots_fired % free_n == free_n - 1:
		cost = 0
	if cost > 0 and held_balls <= 0:
		return
	held_balls -= cost
	shots_fired += 1
	fire_timer = run.fire_cooldown()
	_spawn_ball(lerpf(LAUNCH_SPEED_MIN, LAUNCH_SPEED_MAX, power) * run.speed_mul())
	# A trigger pull is felt, not heard: the cabinet takes a small kick.
	_add_shake(SHAKE_FIRE)


func _spawn_ball(speed: float) -> void:
	active_balls += 1
	var ball := RigidBody2D.new()
	# Unique names: plain "Ball" would be auto-renamed for every ball after the
	# first, which silently broke every name-based lookup on the ball.
	balls_spawned += 1
	ball.name = "Ball%d" % balls_spawned
	ball.add_to_group("balls")
	ball.set_meta("counted", true)
	var jit := run.jitter_mul()
	ball.position = LAUNCH_POS + Vector2(randf_range(-LAUNCH_JITTER_X, LAUNCH_JITTER_X) * jit,
			randf_range(-LAUNCH_JITTER_Y, LAUNCH_JITTER_Y) * jit)
	ball.set_meta("in_guide", true)
	# Balls inside the guide ride a ghost layer: no ball-ball contact there.
	# Firing every 0.1 s into one 32 px channel otherwise means the follower
	# punts the leader back down the lane.
	ball.collision_layer = 1 << (LAYER_GUIDE_BALL - 1)
	ball.collision_mask = 1 << (LAYER_WORLD - 1)
	ball.gravity_scale = 1.0
	ball.mass = 0.8
	ball.linear_damp = 0.03
	ball.angular_damp = 0.05
	ball.continuous_cd = RigidBody2D.CCD_MODE_CAST_SHAPE
	ball.contact_monitor = true
	ball.max_contacts_reported = 4
	# 弾性玉 overrides the ball's own material: peg bounce is a combined
	# coefficient, so raising it here is enough to make the field bouncier.
	if run.ball_id == "bouncy":
		var mat := PhysicsMaterial.new()
		# 0.9, not 0.96: at 0.96 balls never settle, the field fills with 10
		# perpetual orbiters and the shot rate collapses (measured: 出玉 174 -> 280
		# over 45 s, stage 2 unreachable).
		mat.bounce = 0.9
		mat.friction = 0.02
		ball.physics_material_override = mat
	var shape_node := CollisionShape2D.new()
	var circle := CircleShape2D.new()
	circle.radius = BALL_SCENE_RADIUS
	shape_node.shape = circle
	ball.add_child(shape_node)
	var visual := BallVisual.new()
	visual.radius = BALL_SCENE_RADIUS
	var ball_def: Dictionary = RunState.BALLS[run.ball_id]
	visual.color = ball_def["color"]
	visual.glow = String(run.ball_id) != "standard"
	ball.add_child(visual)
	ball.tree_exiting.connect(_on_ball_removed.bind(ball))
	add_child(ball)
	# Contact sparks. contact_monitor is already on for the stuck detector, so
	# body_entered fires once per new contact - exactly the moment a nail is hit.
	ball.body_entered.connect(_on_ball_hit.bind(ball))
	# Fire vertically up the return channel. The arc at the top redirects the
	# ball leftward and the chute drops it into the peg field.
	# A small random spread on speed and muzzle position: two shots at the same
	# power now leave the chute a few dozen px/s apart, which is enough for the
	# nails to send them down visibly different routes.
	ball.linear_velocity = Vector2.UP * speed * randf_range(1.0 - LAUNCH_JITTER_SPEED * jit, 1.0 + LAUNCH_JITTER_SPEED * jit)


func _on_ball_removed(body: Node) -> void:
	if body != null and body.has_meta("counted"):
		active_balls = maxi(0, active_balls - 1)


# Both fired balls and 分裂玉 shards score and drain, so every handler asks this
# instead of testing for the "balls" group by name.
func _is_ball(body: Node) -> bool:
	if body == null:
		return false
	return body.is_in_group("balls") or body.is_in_group("shards")


# ===== パーティクル =====
# Everything is drawn in _draw() from a flat array: no nodes are spawned, no
# one-shot emitters are created per hit, so dozens of nail contacts a second cost
# nothing but a few draw_line calls.
const FX_MAX := 460
const FX_MIN_IMPACT := 140.0        # px/s; slower touches are not worth a spark
const FX_BALL_INTERVAL_MS := 45     # per-ball cooldown so a rolling contact cannot flood
var fx: Array[Dictionary] = []
var fx_layer: Node2D = null


# Sparks are drawn by a child node with z_index 2 rather than inside _draw(): the
# balls are children too, and a hit flash drawn underneath an 8 px ball is
# invisible.
class FxLayer extends Node2D:
	# Same Array object as Main.fx - Array is a shared reference, so appends made
	# by Main are visible here without any copying.
	var items: Array[Dictionary] = []

	func _draw() -> void:
		for q in items:
			var t: float = q["t"]
			var life: float = q["life"]
			var k := clampf(1.0 - t / life, 0.0, 1.0)
			var c: Color = q["c"]
			var col := Color(c.r, c.g, c.b, c.a * k)
			match String(q["k"]):
				"ring":
					var grow: float = 1.0 - k
					draw_arc(q["p"], float(q["e"]) * (0.2 + grow), 0.0, TAU, 26, col, 1.5 + 2.5 * k)
				"pop":
					# Fake glow: three stacked discs instead of one flat circle.
					var s := float(q["s"]) * (0.4 + 0.6 * k)
					draw_circle(q["p"], s, Color(c.r, c.g, c.b, c.a * 0.22 * k))
					draw_circle(q["p"], s * 0.62, Color(c.r, c.g, c.b, c.a * 0.45 * k))
					draw_circle(q["p"], s * 0.30, Color(1.0, 1.0, 1.0, c.a * 0.85 * k))
				"star":
					var sv: Vector2 = q["v"]
					var tip: Vector2 = q["p"]
					draw_line(tip - sv.normalized() * float(q["s"]) * 3.2, tip, col, 2.0)
				_:
					var v: Vector2 = q["v"]
					var spd := v.length()
					var tail: Vector2 = q["p"] - v.normalized() * clampf(spd * 0.032, 2.0, 12.0)
					var w := maxf(1.4, float(q["s"]) * (0.55 + 0.75 * k))
					draw_line(tail, q["p"], col, w)
					# Bright head so a thin streak still reads as a spark.
					draw_circle(q["p"], w * 0.85, Color(1.0, 1.0, 1.0, c.a * 0.9 * k))


# ===== 画面揺れ =====
# The view is jolted by a Camera2D offset, so nothing in the physics world moves.
# Amplitudes are px in the 720x900 authoring space: ~0.7 px is a faint tick, 6 px
# is a jackpot slam. `max()` instead of `+=` keeps ten balls drumming the nail
# field from accumulating into permanent seasickness.
const SHAKE_FIRE := 0.8
const SHAKE_PEG := 2.0
const SHAKE_MILL := 2.4
const SHAKE_POCKET := 2.6
const SHAKE_START := 3.2
const SHAKE_ATTACK := 3.8
const SHAKE_JACKPOT := 6.0
const SHAKE_CAP := 6.5
const SHAKE_DECAY := 13.0           # exp() rate: ~0.27 of the amplitude per 100 ms
const SHAKE_PEG_GAP := 0.20         # global gap so a nail drum-roll reads as ticks,
                                    # not as a board that never stops buzzing
var shake_amp := 0.0
var shake_phase := 0.0
var shake_gap := 0.0
var cam: Camera2D = null


func _add_shake(amount: float, respect_gap := false) -> void:
	if respect_gap and shake_gap > 0.0:
		return
	shake_gap = SHAKE_PEG_GAP
	shake_amp = minf(SHAKE_CAP, maxf(shake_amp, amount))


func _update_shake(delta: float) -> void:
	shake_gap = maxf(0.0, shake_gap - delta)
	if shake_amp <= 0.03:
		shake_amp = 0.0
		if cam != null and cam.offset != Vector2.ZERO:
			cam.offset = Vector2.ZERO
		return
	shake_amp *= exp(-SHAKE_DECAY * delta)
	shake_phase += delta * 62.0
	# Two incommensurate sines: the jolt never repeats exactly, so it reads as a
	# knock rather than a metronome. Vertical is 0.82x horizontal because the
	# cabinet is taller than it is wide.
	if cam != null:
		cam.offset = Vector2(sin(shake_phase * 1.31) * shake_amp,
			cos(shake_phase * 1.77) * shake_amp * 0.82)


# A burning ball sheds embers. One per ball every 55 ms keeps the trail visible
# without competing with the nail sparks for the shared fx budget (FX_MAX 460).
func _burn_embers(delta: float) -> void:
	for child in get_children():
		if not _is_ball(child):
			continue
		if int(child.get_meta("chain", 0)) < 10:
			continue
		var t := float(child.get_meta("ember_t", 0.0)) - delta
		if t <= 0.0:
			t = 0.055
			_add_fx(child.position + Vector2(randf_range(-3.0, 3.0), randf_range(-9.0, -2.0)),
				Vector2(randf_range(-20.0, 20.0), -randf_range(30.0, 75.0)),
				randf_range(0.22, 0.42), Color(1.0, randf_range(0.42, 0.78), 0.14, 0.9),
				randf_range(1.5, 2.7), "spark")
		child.set_meta("ember_t", t)


func _add_fx(pos: Vector2, vel: Vector2, life: float, color: Color, size: float, kind: String, extra := 0.0) -> void:
	if fx.size() >= FX_MAX:
		fx.remove_at(0)
	fx.append({"p": pos, "v": vel, "t": 0.0, "life": life, "c": color, "s": size, "k": kind, "e": extra})


func _update_fx(delta: float) -> void:
	var i := fx.size() - 1
	while i >= 0:
		var q: Dictionary = fx[i]
		q["t"] = float(q["t"]) + delta
		if float(q["t"]) >= float(q["life"]):
			fx.remove_at(i)
		elif String(q["k"]) != "ring":
			# Rings stay put and just expand; sparks fall and slow down.
			# The damping is written per second (exp) so it does not depend on the
			# 120 Hz physics rate - a flat 0.96 per tick killed all motion in 0.1 s.
			var v: Vector2 = q["v"]
			v.y += 1050.0 * delta
			v *= exp(-1.2 * delta)
			q["v"] = v
			q["p"] = Vector2(q["p"]) + v * delta
		i -= 1


# A short cone of sparks around `dir`, length/energy scaled by `power`.
func _fx_sparks(pos: Vector2, dir: Vector2, power: float, color: Color, count: int) -> void:
	for i in count:
		var a := dir.angle() + randf_range(-0.95, 0.95)
		_add_fx(pos, Vector2(cos(a), sin(a)) * randf_range(95.0, 285.0) * power,
			randf_range(0.22, 0.55), color, randf_range(2.0, 3.8), "spark")


# Radial burst + ring: used when a ball is swallowed by a pocket.
func _fx_burst(pos: Vector2, color: Color, count: int, spread := 1.0, with_ring := true) -> void:
	for i in count:
		var a := randf() * TAU
		_add_fx(pos + Vector2(randf_range(-4, 4), randf_range(-4, 4)),
			Vector2(cos(a), sin(a)) * randf_range(60.0, 235.0) * spread,
			randf_range(0.32, 0.75), color, randf_range(1.8, 3.4), "spark")
	for i in 6:
		var a2 := randf() * TAU
		_add_fx(pos, Vector2(cos(a2), sin(a2)) * randf_range(70.0, 165.0),
			randf_range(0.42, 0.9), color.lightened(0.4), randf_range(1.8, 3.0), "star")
	if with_ring:
		_add_fx(pos, Vector2.ZERO, 0.42, color, 26.0, "ring")
	_add_fx(pos, Vector2.ZERO, 0.22, Color(color.r, color.g, color.b, 0.75), 22.0, "pop")


func _on_ball_hit(other: Node, ball: RigidBody2D) -> void:
	if ball == null or not is_instance_valid(ball):
		return
	var speed := ball.linear_velocity.length()
	if speed < FX_MIN_IMPACT:
		return
	var now := Time.get_ticks_msec()
	# Combo counting uses its own per-ball window: 連鎖 must keep ticking even
	# when the spark effect is throttled, otherwise a fast ball reads as a
	# "slower" combo than a slow one.
	if other.is_in_group("peg") or other.is_in_group("mill") or other.is_in_group("unit"):
		if now - int(ball.get_meta("combo_ms", -9999)) >= FX_BALL_INTERVAL_MS:
			ball.set_meta("combo_ms", now)
			_combo_hit(ball, ball.position)
			if other.is_in_group("peg"):
				_try_crit(ball, ball.position)
				_try_split(ball)
				_try_ball_trait(ball, ball.position)
			elif other.is_in_group("mill"):
				var boost := 1.0 + 0.08 * float(run.count("mill_boost"))
				if boost > 1.0:
					ball.linear_velocity *= boost
	if now - int(ball.get_meta("fx_ms", -9999)) < FX_BALL_INTERVAL_MS:
		return
	ball.set_meta("fx_ms", now)
	# Throw sparks away from whatever was hit, falling back to the incoming
	# direction if the obstacle has no usable centre.
	var dir := -ball.linear_velocity.normalized()
	if other is Node2D:
		var d: Vector2 = ball.position - (other as Node2D).position
		if d.length() > 0.5:
			dir = d.normalized()
	if other.is_in_group("mill"):
		_fx_sparks(ball.position, dir, 1.3, Color("#a8dcff"), 9)
		_add_fx(ball.position, Vector2.ZERO, 0.30, Color("#c8ecff"), 12.0, "ring")
		_add_fx(ball.position, Vector2.ZERO, 0.20, Color(0.72, 0.9, 1.0, 0.6), 20.0, "pop")
		_add_fx(ball.position, Vector2.ZERO, 0.10, Color("#f2fbff"), 8.0, "pop")
		# 風車 is a big springy target: it kicks harder than a nail.
		_add_shake(SHAKE_MILL)
	elif other.is_in_group("unit"):
		_fx_sparks(ball.position, dir, 0.8, Color("#c3b0ee"), 4)
		_add_fx(ball.position, Vector2.ZERO, 0.16, Color(0.85, 0.78, 1.0, 0.55), 16.0, "pop")
	elif other.is_in_group("peg"):
		_fx_sparks(ball.position, dir, clampf(speed / 700.0, 0.6, 1.35), Color("#eef6ff"), 5)
		_add_fx(ball.position, Vector2.ZERO, 0.15, Color(0.85, 0.93, 1.0, 0.5), 14.0, "pop")
		_add_fx(ball.position, Vector2.ZERO, 0.09, Color("#ffffff"), 6.5, "pop")
		# Faint tick per nail, but gated globally: 10 balls rattling would
		# otherwise hold the board at full amplitude forever.
		_add_shake(SHAKE_PEG, true)


# 連鎖（combo）is tracked PER BALL. A global counter never breaks once 10 balls are
# on the board (measured: best 564, i.e. it was just a lifetime hit counter), so the
# chain now belongs to one ball's journey: 30+ means a single 玉 bounced off 30
# nails before reaching a pocket. `combo` mirrors the best live chain for the HUD
# and the payout multiplier.
func _combo_hit(ball: RigidBody2D, pos: Vector2) -> void:
	var prev := int(ball.get_meta("chain", 0))
	# 暴走玉 counts one nail as two links, so 発火 arrives twice as fast.
	var step := maxi(1, int(run.ball_def().get("chain_step", 1)))
	var chain := prev + step
	ball.set_meta("chain", chain)
	if chain > combo_best:
		combo_best = chain
	# 発火: the link that crosses 10 is the moment the sphere ignites (BallVisual
	# switches to its burning look on the same frame), so it gets its own burst.
	if prev < 10 and chain >= 10:
		_add_shake(2.2)
		_fx_burst(pos, Color("#ff8a1f"), 12, 1.05, true)
		message = "発火！ 連鎖 %d" % chain
	if chain % 10 != 0:
		return
	# 連鎖 impulse: a deep chain shoves every ball around it. This is what turns a
	# single lucky ball into a board-wide cascade - the neighbours pick up speed,
	# hit more nails, and start chains of their own.
	for child in get_children():
		if child == ball or not _is_ball(child):
			continue
		var d: Vector2 = child.position - pos
		var len := d.length()
		if len < 58.0 and len > 1.0:
			(child as RigidBody2D).linear_velocity += d.normalized() * 130.0
			_add_fx(child.position, Vector2.ZERO, 0.22, Color("#9fe8ff"), 11.0, "pop")
	var n := run.count("chain_core")
	_add_fx(pos, Vector2.ZERO, 0.55, Color("#ffd166"), 30.0, "ring")
	_fx_burst(pos, Color("#ffd166"), 8 + 6 * n, 1.2, false)
	if n > 0:
		_award(n)
		message = "連鎖 %d  →  +%d 玉" % [chain, n]


func _try_crit(ball: RigidBody2D, pos: Vector2) -> void:
	var n := run.count("crit")
	if n <= 0:
		return
	if randf() > 0.09 * float(n):
		return
	# Rate limit per ball (0.45 s) so a ball grinding along nails cannot print
	# 玉 at 20 Hz; without this the pencil-out rate dwarfs every pocket.
	var now := Time.get_ticks_msec()
	if now - int(ball.get_meta("crit_ms", -9999)) < 450:
		return
	ball.set_meta("crit_ms", now)
	_award(1)
	_add_fx(pos, Vector2.ZERO, 0.30, Color("#ff7b7b"), 17.0, "pop")
	_add_fx(pos, Vector2.ZERO, 0.34, Color("#ffd0d0"), 12.0, "ring")


# 専用玉 (v0.9.2): each of the three starting characters launches with its own
# signature ball. Traits live in RunState.BALLS and are read here, so adding a
# fourth character later means data only.
func _try_ball_trait(ball: RigidBody2D, pos: Vector2) -> void:
	var bd := run.ball_def()
	# 静謐玉: nails occasionally hand back a ball.
	var pc := float(bd.get("peg_yield", 0.0))
	if pc > 0.0 and randf() < pc:
		var now := Time.get_ticks_msec()
		if now - int(ball.get_meta("yield_ms", -9999)) >= 300:
			ball.set_meta("yield_ms", now)
			_award(1)
			_add_fx(pos, Vector2.ZERO, 0.32, Color("#a8e6ff"), 15.0, "ring")


func _try_split(ball: RigidBody2D) -> void:
	if run.ball_id != "split":
		return
	if shard_count >= 8 or randf() > 0.14:
		return
	shard_count += 1
	# Deferred: body_entered is emitted while the physics server flushes queries,
	# and adding a collision shape there errors out with "Can't change this state
	# while flushing queries".
	call_deferred("_spawn_shard", ball.position, ball.linear_velocity)


# 分裂玉 debris: a lighter body on the board layer. It scores like a ball but
# never takes a launch slot, and dies after 2.5 s so the field cannot fill up.
func _spawn_shard(pos: Vector2, vel: Vector2) -> void:
	balls_spawned += 1
	var s := RigidBody2D.new()
	s.name = "Shard%d" % balls_spawned
	s.add_to_group("shards")
	s.position = pos + Vector2(randf_range(-3.0, 3.0), randf_range(-3.0, 3.0))
	s.collision_layer = 1 << (LAYER_BOARD_BALL - 1)
	s.collision_mask = (1 << (LAYER_WORLD - 1)) | (1 << (LAYER_BOARD_BALL - 1))
	s.mass = 0.35
	s.gravity_scale = 1.0
	s.linear_damp = 0.05
	s.angular_damp = 0.1
	s.continuous_cd = RigidBody2D.CCD_MODE_CAST_SHAPE
	s.contact_monitor = true
	s.max_contacts_reported = 3
	var shape_node := CollisionShape2D.new()
	var circle := CircleShape2D.new()
	circle.radius = 5.5
	shape_node.shape = circle
	s.add_child(shape_node)
	var visual := BallVisual.new()
	visual.radius = 5.5
	visual.color = Color("#8ee6c8")
	visual.glow = true
	s.add_child(visual)
	add_child(s)
	s.body_entered.connect(_on_ball_hit.bind(s))
	s.tree_exiting.connect(func() -> void: shard_count = maxi(0, shard_count - 1))
	var dir := vel.normalized().rotated(randf_range(-1.4, 1.4)) if vel.length() > 1.0 else Vector2.DOWN
	s.linear_velocity = dir * maxf(vel.length() * 0.62, 260.0)
	_add_fx(pos, Vector2.ZERO, 0.28, Color("#8ee6c8"), 14.0, "pop")
	var shard_id := s.get_instance_id()
	get_tree().create_timer(2.5).timeout.connect(func() -> void:
		# Capture the id, not the node: a shard that drains or scores is freed
		# earlier, and a freed capture aborts the lambda with "capture was freed".
		var still: Object = instance_from_id(shard_id)
		if still != null and is_instance_valid(still):
			(still as Node).queue_free())


# ===== 盤面構築 =====
func _build_board() -> void:
	# Playfield frame. The right boundary only covers the field below the feed
	# arc: above ARC_CENTER.y the arc's own rail is the boundary. Running it all
	# the way to the top made it slice through the feed channel, which is why
	# balls used to dead-stop partway round the bend.
	_add_static_segment(Vector2(BOARD.position.x, 135), Vector2(BOARD.position.x, 760 + DROP), 9)
	_add_static_segment(Vector2(BOARD.end.x, ARC_CENTER.y), Vector2(BOARD.end.x, 760 + DROP), 9)
	# The top wall is continuous now: the chute no longer crosses it, so the old
	# 450-490 slot was just a hole a hard bounce could escape through.
	_add_static_segment(Vector2(BOARD.position.x, BOARD.position.y), Vector2(BOARD.end.x, BOARD.position.y), 9)
	# アウト口: the bottom corners funnel strays toward the centre drain.
	_add_static_segment(Vector2(BOARD.position.x, 735 + DROP), Vector2(155, 790 + DROP), 8)
	_add_static_segment(Vector2(BOARD.end.x, 735 + DROP), Vector2(565, 790 + DROP), 8)

	# Launcher lane on the far right, outside the playable field.
	_add_rail(Vector2(676, ARC_CENTER.y), Vector2(676, 755 + DROP), FEED_THICKNESS, Vector2.LEFT, FEED_BOUNCE, FEED_FRICTION)
	_add_rail(Vector2(708, ARC_CENTER.y), Vector2(708, 755 + DROP), FEED_THICKNESS, Vector2.RIGHT, FEED_BOUNCE, FEED_FRICTION)
	# 70-degree arc (30% shorter than the 100-degree build): the vertical launch
	# rises, turns, and leaves NOSE-UP on a 20-degree tangent. The arc centre sits
	# well below the ceiling on purpose - a nose-up launch needs 40-75 px of
	# headroom above the mouth, and at the old height the ball just hit the ceiling
	# and skated along it.
	for radius in ARC_RADII:
		var points := _arc_points(radius)
		var outward_sign := 1.0 if is_equal_approx(radius, float(ARC_RADII[1])) else -1.0
		for i in range(1, points.size()):
			var mid := (points[i - 1] + points[i]) * 0.5
			var radial := ((mid - ARC_CENTER).normalized()) * outward_sign
			_add_rail(points[i - 1], points[i], FEED_THICKNESS, radial, FEED_BOUNCE, FEED_FRICTION)
	# Exit chute continues the arc tangent, so the ball leaves the guide with
	# its momentum intact instead of slamming into a horizontal wall.
	var chute := _chute_rails()
	var to_channel := (chute[2] - chute[0]).normalized()
	_add_rail(chute[0], chute[1], FEED_THICKNESS, -to_channel, FEED_BOUNCE, FEED_FRICTION)
	_add_rail(chute[2], chute[3], FEED_THICKNESS, to_channel, FEED_BOUNCE, FEED_FRICTION)
	# The lower rail runs 14 px past the mouth. Fired balls roll up the 20-degree
	# chute sitting on that rail and leave cleanly, but a ball kicked back down
	# from the nails lands on the overhang and rolls off left instead of dropping
	# straight into the mouth (戻り玉 measured 6.5% -> 2-3% with this).
	_add_rail(chute[3], chute[3] + (chute[3] - chute[2]).normalized() * 8.0,
			FEED_THICKNESS, to_channel, FEED_BOUNCE, FEED_FRICTION)
	# No end lip any more: the chute now leaves nose-up, so a stub above the
	# outer rail sits exactly in the ball's rising path and clips it (measured:
	# vertical speed 270 -> 5 px/s at the mouth).

	# 中央役物 with a sloped roof so nothing can perch on top of it.
	_add_center_unit()

	# 風車
	for p in windmills:
		_add_windmill(p)

	# 寄り rails gather balls toward the ヘソ.
	_add_static_segment(yori_left_a, yori_left_b, 8)
	_add_static_segment(yori_right_a, yori_right_b, 8)

	# Peg field, with deliberate gaps around the fittings.
	# Dense lattice like a real machine (about 3 ball widths between pins) so the
	# descent is chaotic instead of a straight fall into the nearest pocket.
	var candidates: Array[Vector2] = []
	for row in range(PEG_ROWS):
		var y := PEG_TOP + row * PEG_ROW_GAP
		var offset := 0.0 if row % 2 == 0 else peg_col_gap * 0.5
		for col in range(PEG_COLS):
			var x := PEG_LEFT + col * peg_col_gap + offset
			var p := Vector2(x, y)
			if x < 630.0 and _peg_slot_free(p):
				candidates.append(p)
	# 盤面整理: pull a few nails out of the candidate list *before* the bodies are
	# created, so a removed nail never leaves an invisible collider behind.
	var remove := mini(pegs_to_remove, candidates.size())
	for i in remove:
		candidates.remove_at(randi() % candidates.size())
	for p in candidates:
		pegs.append(p)
		_add_circle_obstacle(p, 5.5)

	# 入賞口
	for p in general_pockets:
		# Labels read the LIVE payout, not the PAY_GENERAL constant: v0.9.2 dropped
		# the base to 2, and 払い出し強化 can raise it mid-run.
		_add_pocket(p, GENERAL_SIZE, run.pay_general(), "一般", "general", GENERAL_FRAME)
	_add_pocket(START_POCKET_POS, START_POCKET_SIZE, run.pay_start(), "始動口", "start", START_POCKET_FRAME)
	_add_pocket(ATTACKER_POS, ATTACKER_SIZE, PAY_ATTACK, "大入賞口", "attacker")

	# Out-of-play drain. It spans the playfield AND the launcher lane, so a
	# failed shot returns instead of falling out of the world and leaking a slot.
	var drain := Area2D.new()
	drain.position = Vector2(382, 850 + DROP)
	drain.collision_mask = (1 << (LAYER_WORLD - 1)) | (1 << (LAYER_BOARD_BALL - 1)) | (1 << (LAYER_GUIDE_BALL - 1))
	var drain_shape := CollisionShape2D.new()
	var rect := RectangleShape2D.new()
	rect.size = Vector2(660, 55)
	drain_shape.shape = rect
	drain.add_child(drain_shape)
	drain.body_entered.connect(_on_drain_entered)
	add_child(drain)

	# Every static body scans all three ball layers: balls hop between the guide
	# layer and the board layer, so the walls have to see both.
	var ball_layers := (1 << (LAYER_WORLD - 1)) | (1 << (LAYER_BOARD_BALL - 1)) | (1 << (LAYER_GUIDE_BALL - 1))
	for child in get_children():
		if child is StaticBody2D:
			child.collision_mask = ball_layers


func _peg_slot_free(p: Vector2) -> bool:
	if p.y > PEG_ROW_LIMIT:
		return false
	if CENTER_UNIT.grow(18).has_point(p):
		return false
	# Wide berth above the 中央役物 roof: a peg right over the eaves makes a
	# pocket that pins a ball until the stuck timer eats it.
	if Rect2(CENTER_UNIT.position.x - 26, CENTER_ROOF_PEAK.y - 34,
			CENTER_UNIT.size.x + 52, CENTER_UNIT.size.y + 40).has_point(p):
		return false
	if not _feed_rail_clear(p):
		return false   # 天レール／下料口の通り道
	if Rect2(ATTACKER_POS - ATTACKER_SIZE * 0.5, ATTACKER_SIZE).grow(12).has_point(p):
		return false
	if Rect2(START_POCKET_POS - START_POCKET_SIZE * 0.5, START_POCKET_SIZE).grow(12).has_point(p):
		return false
	for gp in general_pockets:
		if Rect2(gp - GENERAL_SIZE * 0.5, GENERAL_SIZE).grow(12).has_point(p):
			return false
	for wp in windmills:
		if p.distance_to(wp) < 34.0:
			return false
	return true


func _add_center_unit() -> void:
	var body := StaticBody2D.new()
	body.add_to_group("unit")
	var material := PhysicsMaterial.new()
	material.bounce = 0.18
	material.friction = 0.06
	body.physics_material_override = material
	var collision := CollisionShape2D.new()
	var rect := RectangleShape2D.new()
	rect.size = CENTER_UNIT.size
	collision.shape = rect
	collision.position = CENTER_UNIT.position + CENTER_UNIT.size * 0.5
	body.add_child(collision)
	add_child(body)
	# Sloped roof: a ball landing here slides off instead of resting on a flat top.
	_add_static_segment(CENTER_UNIT.position, CENTER_ROOF_PEAK, 8)
	_add_static_segment(CENTER_ROOF_PEAK, Vector2(CENTER_UNIT.end.x, CENTER_UNIT.position.y), 8)


func _add_windmill(pos: Vector2) -> void:
	var body := StaticBody2D.new()
	body.position = pos
	body.add_to_group("mill")
	var material := PhysicsMaterial.new()
	material.bounce = 0.85
	material.friction = 0.05
	body.physics_material_override = material
	var collision := CollisionShape2D.new()
	var circle := CircleShape2D.new()
	circle.radius = 15.0
	collision.shape = circle
	body.add_child(collision)
	add_child(body)
	var mill := Windmill.new()
	mill.position = pos
	mill.radius = 24.0
	mill.spin = 2.0 + randf() * 1.2
	mill.add_to_group("mill_visual")
	add_child(mill)


func _arc_points(radius: float) -> Array[Vector2]:
	var points: Array[Vector2] = []
	for step in range(ARC_STEPS + 1):
		var angle := deg_to_rad(-ARC_DEGREES * float(step) / float(ARC_STEPS))
		points.append(ARC_CENTER + Vector2(cos(angle) * radius, sin(angle) * radius))
	return points


# Keeps nails off the feed rail and out of the mouth of the chute. Measuring the
# distance to the actual rail polylines (instead of a fixed rectangle) means the
# clearance follows the arc automatically when the geometry is retuned.
func _feed_rail_clear(p: Vector2) -> bool:
	var chute := _chute_rails()
	var curves := [
		[_arc_points(float(ARC_RADII[0])), 24.0],
		[_arc_points(float(ARC_RADII[1])), 24.0],
		[[chute[2], chute[3]], 34.0],
		[[chute[0], chute[1]], 34.0],
		[[Vector2(676.0, ARC_CENTER.y), Vector2(676.0, 755.0 + DROP)], 24.0],
		[[Vector2(708.0, ARC_CENTER.y), Vector2(708.0, 755.0 + DROP)], 24.0],
	]
	for entry in curves:
		var pts: Array = entry[0]
		var limit: float = float(entry[1]) * float(entry[1])
		for i in range(1, pts.size()):
			var near := Geometry2D.get_closest_point_to_segment(p, pts[i - 1], pts[i])
			if near.distance_squared_to(p) < limit:
				return false
	return true


func _arc_exit_tangent() -> Vector2:
	var angle := deg_to_rad(-ARC_DEGREES)
	return Vector2(sin(angle), -cos(angle)).normalized()


# Returns the four chute endpoints: [outer_start, outer_end, inner_start, inner_end].
func _chute_rails() -> Array[Vector2]:
	var angle := deg_to_rad(-ARC_DEGREES)
	var tangent := _arc_exit_tangent() * CHUTE_LENGTH
	var outer_start := ARC_CENTER + Vector2(cos(angle), sin(angle)) * float(ARC_RADII[1])
	var inner_start := ARC_CENTER + Vector2(cos(angle), sin(angle)) * float(ARC_RADII[0])
	return [outer_start, outer_start + tangent, inner_start, inner_start + tangent]


func _add_static_segment(a: Vector2, b: Vector2, thickness: float) -> void:
	# Solid capsules instead of zero-thickness SegmentShape2D walls. A segment can
	# hand back a degenerate contact normal, which silently kills the ball's
	# velocity; and a square-cut rail tip gives the ball a ledge to perch on.
	# Round caps make rails behave like real 釘/レール ends.
	var delta := b - a
	if delta.length() < 0.001:
		return
	var body := StaticBody2D.new()
	var material := PhysicsMaterial.new()
	material.bounce = GUIDE_BOUNCE
	material.friction = GUIDE_FRICTION
	body.physics_material_override = material
	var collision := CollisionShape2D.new()
	var capsule := CapsuleShape2D.new()
	capsule.radius = thickness * 0.5
	capsule.height = delta.length() + thickness
	collision.shape = capsule
	collision.position = (a + b) * 0.5
	collision.rotation = delta.angle() + PI * 0.5
	body.add_child(collision)
	add_child(body)


# Feed rails are hit at a steep angle on the way up, so they are built as solid
# walls instead of zero-thickness segments: a thin segment gave the ball a
# meaningless contact normal, which swallowed its whole velocity at the first
# touch and made the arc impassable. `outward` points from the guide face into
# the wall body, so the face stays exactly on the given line.
func _add_rail(a: Vector2, b: Vector2, thickness: float, outward: Vector2, bounce: float, friction: float) -> void:
	var delta := b - a
	if delta.length() < 0.001:
		return
	var body := StaticBody2D.new()
	var material := PhysicsMaterial.new()
	material.bounce = bounce
	material.friction = friction
	body.physics_material_override = material
	var collision := CollisionShape2D.new()
	var rect := RectangleShape2D.new()
	rect.size = Vector2(delta.length() + thickness, thickness)
	collision.shape = rect
	collision.position = (a + b) * 0.5 + outward.normalized() * (thickness * 0.5)
	collision.rotation = delta.angle()
	body.add_child(collision)
	add_child(body)


func _add_circle_obstacle(pos: Vector2, radius: float) -> void:
	var body := StaticBody2D.new()
	body.position = pos
	body.add_to_group("peg")
	var material := PhysicsMaterial.new()
	material.bounce = 0.72
	material.friction = 0.05
	body.physics_material_override = material
	var collision := CollisionShape2D.new()
	var circle := CircleShape2D.new()
	circle.radius = radius
	collision.shape = circle
	body.add_child(collision)
	add_child(body)


func _add_pocket(pos: Vector2, size: Vector2, points: int, label: String, kind: String, frame := Vector2.ZERO) -> void:
	var area := Area2D.new()
	area.position = pos
	# Scan every ball layer: balls switch layer while climbing the guide.
	area.collision_mask = (1 << (LAYER_WORLD - 1)) | (1 << (LAYER_BOARD_BALL - 1)) | (1 << (LAYER_GUIDE_BALL - 1))
	var collision := CollisionShape2D.new()
	var rect := RectangleShape2D.new()
	rect.size = size
	collision.shape = rect
	area.add_child(collision)
	area.body_entered.connect(_on_pocket_entered.bind(points, label, kind))
	add_child(area)
	var color := Color("#3c91c9")
	if kind == "start":
		color = Color("#e6a83d")
	elif kind == "attacker":
		color = Color("#c0504d")
	pocket_visuals.append({
		"pos": pos, "size": size, "points": points, "label": label, "kind": kind, "color": color,
		"frame": frame if frame != Vector2.ZERO else size
	})


func _on_pocket_entered(body: Node2D, points: int, label: String, kind: String) -> void:
	if not _is_ball(body):
		return
	if body.has_meta("scored"):
		return
	# 連鎖 multiplies every pocket payout. This is the payoff for keeping a chain
	# alive: a 40-chain 大入賞口 hit is worth several times its base 15 玉.
	var mult := run.combo_mult(combo)
	match kind:
		"general":
			var pay := maxi(1, int(round(float(run.pay_general()) * mult)))
			general_hits += 1
			_award(pay)
			flash = 0.25
			message = "一般入賞口 +%d球%s" % [pay, _combo_suffix()]
			_fx_burst(body.position, Color("#6fc0ef"), 12, 1.0)
			_add_shake(SHAKE_POCKET)
		"start":
			var pay_s := maxi(1, int(round(float(run.pay_start()) * mult)))
			start_hits += 1
			_award(pay_s)
			flash = 0.3
			_fx_burst(body.position, Color("#f0b855"), 18, 1.15)
			# ヘソ is the goal pocket: it lands noticeably harder than a 一般入賞口.
			_add_shake(SHAKE_START)
			_roll_lottery()
		"attacker":
			# Closed shutter is pass-through: no payout, the ball keeps falling.
			if not jackpot_open or jackpot_hits >= run.round_limit():
				return
			var pay_a := maxi(1, int(round(PAY_ATTACK * mult)))
			jackpot_hits += 1
			attack_hits += 1
			_award(pay_a)
			flash = 0.3
			message = "大入賞口 +%d球  (%d/%d)" % [pay_a, jackpot_hits, run.round_limit()]
			_fx_burst(body.position, Color("#ffd479"), 24, 1.35)
			_add_shake(SHAKE_ATTACK)
	body.set_meta("scored", true)
	body.queue_free()


func _combo_suffix() -> String:
	if combo < 10:
		return ""
	return "  連鎖×%d (%.2fx)" % [combo, run.combo_mult(combo)]


func _on_drain_entered(body: Node2D) -> void:
	# Group check instead of name check: Godot renames the 2nd, 3rd... ball
	# automatically, so name matching silently leaked active-ball slots.
	if not _is_ball(body):
		return
	if body.has_meta("scored"):
		return
	body.set_meta("scored", true)
	# 回収玉: a drained ball sometimes comes back to the tray, which turns a bad
	# shot into a small refund instead of a pure loss.
	if run.ball_id == "recycle" and body.is_in_group("balls") and randf() < 0.20:
		held_balls += 1
		message = "回収玉 +1"
		_add_fx(body.position, Vector2.ZERO, 0.35, Color("#b9c8ff"), 20.0, "ring")
	body.queue_free()


func _restart() -> void:
	_clear_balls()
	run = RunState.new()
	stage_won = 0
	won_balls = 0
	shots_fired = 0
	general_hits = 0
	start_hits = 0
	attack_hits = 0
	combo = 0
	combo_timer = 0.0
	combo_best = 0
	power = 0.58
	jackpot_round = 0
	jackpot_open = false
	jackpot_timer = 0.0
	jackpot_hits = 0
	jackpot_count = 0
	flash = 0.0
	fx.clear()
	offers_clear()
	_enter_select()


func offers_clear() -> void:
	offer.clear()
	offer_rects.clear()


func _clear_balls() -> void:
	for child in get_children():
		if _is_ball(child):
			child.queue_free()
	active_balls = 0
	shard_count = 0


# Cabinet cards rebuild the machine between stages: drop every static body, every
# pocket area and the windmill visuals, then build again from the new layout.
func _clear_board() -> void:
	for child in get_children():
		if child == fx_layer:
			continue
		if child is StaticBody2D or child is Area2D or child.is_in_group("mill_visual"):
			child.queue_free()
	pegs.clear()
	pocket_visuals.clear()


# ===== ラン進行 =====
func _enter_select() -> void:
	game_state = "select"
	message = ""
	queue_redraw()


func _choose_char(idx: int) -> void:
	if game_state != "select" or idx < 0 or idx >= RunState.CHARS.size():
		return
	run = RunState.new()
	run.set_char(String(RunState.CHARS[idx]["id"]))
	held_balls = run.start_balls()
	_start_stage(1)


func _start_stage(n: int) -> void:
	stage = n
	run.stage = n
	run.stage_won = 0
	stage_won = 0
	combo = 0
	combo_timer = 0.0
	jackpot_round = 0
	jackpot_open = false
	jackpot_hits = 0
	_clear_balls()
	stage_elapsed = 0.0
	# 玉貸し pays at every stage start (the card is "stege entry +45 玉").
	var grant := 45 * run.count("free_ball")
	if grant > 0:
		held_balls += grant
	_refresh_geometry()
	_clear_board()
	_build_board()
	game_state = "playing"
	message = "STAGE %d / %d   目標 持玉 %d" % [stage, RunState.STAGE_COUNT, run.stage_target()]
	flash = 0.4
	queue_redraw()


func _open_draft() -> void:
	game_state = "draft"
	jackpot_round = 0
	jackpot_open = false
	_clear_balls()
	offer = run.weighted_pick(3)
	offer_rects.clear()
	message = "STAGE %d CLEAR  —  強化を 1 つ選択" % stage
	_fx_burst(CENTER_UNIT.get_center(), Color("#ffe19a"), 26, 1.4)
	queue_redraw()


func _apply_pick(i: int) -> void:
	if game_state != "draft" or i < 0 or i >= offer.size():
		return
	var entry: Dictionary = offer[i]
	run.apply_card(entry)
	var info := run.card_info(entry)
	offer.clear()
	offer_rects.clear()
	_award(RunState.STAGE_BONUS)
	if stage >= RunState.STAGE_COUNT:
		game_state = "won"
		message = "全ステージ突破！ 総出玉 %d / 持玉 %d" % [won_balls, held_balls]
		_fx_burst(CENTER_UNIT.get_center(), Color("#ffd166"), 40, 1.8)
		queue_redraw()
		return
	message = "%s 取得  +%d 玉" % [String(info["name"]), RunState.STAGE_BONUS]
	_start_stage(stage + 1)


# ===== 描画 =====
const UI_FONT_PATH := "res://assets/ui_font.otf"
var ui_font: Font = null


# Bundled subset font so CJK labels survive the Web export
# (browsers have no system-font fallback, ThemeDB.fallback_font would draw tofu).
func _get_ui_font() -> Font:
	if ui_font == null and ResourceLoader.exists(UI_FONT_PATH):
		var f = load(UI_FONT_PATH)
		if f is Font:
			ui_font = f
	if ui_font == null:
		return ThemeDB.fallback_font
	return ui_font


func _draw() -> void:
	var font := _get_ui_font()
	# Bleed: 画面揺れ offsets the camera by up to ~6 px, which would otherwise
	# uncover the viewport clear colour as a black band around the cabinet.
	draw_rect(Rect2(-24, -24, 768, 1328), Color("#10141d"), true)
	draw_rect(Rect2(Vector2.ZERO, VIEW), Color("#10141d"), true)
	draw_rect(Rect2(16, 35, 692, 1215), Color("#242c3b"), true)
	draw_rect(BOARD, Color("#111b2a"), true)
	# Frame follows the actual collision rails.
	draw_line(Vector2(55, 135), Vector2(55, 760 + DROP), Color("#6d8299"), 4)
	draw_line(Vector2(665, ARC_CENTER.y), Vector2(665, 760 + DROP), Color("#6d8299"), 4)
	draw_line(Vector2(55, 75), Vector2(665, 75), Color("#6d8299"), 4)
	# Subtle board grid.
	for x in range(85, 660, 40):
		draw_line(Vector2(x, 90), Vector2(x, 795 + DROP), Color(1, 1, 1, 0.035), 1)
	# アウト口 funnels and 寄り rails.
	draw_line(Vector2(55, 735 + DROP), Vector2(155, 790 + DROP), Color("#8295a9"), 7)
	draw_line(Vector2(665, 735 + DROP), Vector2(565, 790 + DROP), Color("#8295a9"), 7)
	draw_line(yori_left_a, yori_left_b, Color("#8295a9"), 7)
	draw_line(yori_right_a, yori_right_b, Color("#8295a9"), 7)
	for rail in [[yori_left_a, yori_left_b], [yori_right_a, yori_right_b]]:
		draw_circle(rail[0], 3, Color("#c4d0dc"))
		draw_circle(rail[1], 3, Color("#c4d0dc"))
	# Pegs.
	for p in pegs:
		draw_circle(p, 6.5, Color("#a9b8c8"))
		draw_circle(p + Vector2(-2, -2), 2.5, Color("#f4f7fb"))
	# 中央役物.
	_draw_center_unit(font)
	# 入賞口.
	for target in pocket_visuals:
		_draw_pocket(target, font)
	# 天レール.
	draw_line(Vector2(676, 755 + DROP), Vector2(676, ARC_CENTER.y), Color("#e0a84f"), 5)
	draw_line(Vector2(708, 755 + DROP), Vector2(708, ARC_CENTER.y), Color("#e0a84f"), 5)
	for radius in ARC_RADII:
		var points := _arc_points(radius)
		for i in range(1, points.size()):
			draw_line(points[i - 1], points[i], Color("#e0a84f"), 5)
	var chute := _chute_rails()
	draw_line(chute[0], chute[1], Color("#e0a84f"), 5)
	draw_line(chute[2], chute[3], Color("#e0a84f"), 5)
	draw_line(chute[3], chute[3] + (chute[3] - chute[2]).normalized() * 8.0, Color("#e0a84f"), 5)
	draw_circle(LAUNCH_POS, 13, Color("#d7e0e8"))
	draw_circle(LAUNCH_POS + Vector2(-4, -4), 4, Color.WHITE)
	_draw_hud(font)
	if game_state == "select":
		_draw_select(font)
	elif game_state == "draft":
		_draw_draft(font)
	elif game_state == "won" or game_state == "lost":
		draw_rect(Rect2(Vector2.ZERO, VIEW), Color(0.03, 0.04, 0.07, 0.97), true)
		draw_rect(Rect2(70, 520, 580, 190), Color(0, 0, 0, 0.55), true)
		draw_rect(Rect2(70, 520, 580, 190), Color("#ffd166") if game_state == "won" else Color("#7d93a8"), false, 2)
		_ctext(font, 572, "ALL CLEAR" if game_state == "won" else "GAME OVER", 30,
			Color("#ffe19a") if game_state == "won" else Color("#c9d5e2"))
		_ctext(font, 608, "総出玉 %d   最高連鎖 %d   STAGE %d/%d" % [won_balls, combo_best, stage, RunState.STAGE_COUNT],
			14, Color("#dce7f2"))
		if message != "":
			_ctext(font, 638, message, 13, Color("#9fb6cc"))
		_ctext(font, 676, "R で新しいラン（R: new run）", 15, Color.WHITE)


func _draw_center_unit(font: Font) -> void:
	var unit := CENTER_UNIT
	draw_rect(Rect2(unit.position, unit.size), Color("#1d2634"), true)
	draw_rect(Rect2(unit.position, unit.size), Color("#39485b"), false, 2)
	# Roof.
	draw_line(unit.position, CENTER_ROOF_PEAK, Color("#39485b"), 7)
	draw_line(CENTER_ROOF_PEAK, Vector2(unit.end.x, unit.position.y), Color("#39485b"), 7)
	# LCD panel: plays the looped animation; the 大当たり counter sits on top.
	var screen := unit.grow(-16)
	draw_rect(screen, Color("#0b1420"), true)
	if lcd_tex != null:
		var idx := int(lcd_time * LCD_FPS) % LCD_FRAMES
		var src := Rect2(
			Vector2(float(idx % LCD_COLS), float(idx / LCD_COLS)) * LCD_FRAME_SIZE,
			LCD_FRAME_SIZE)
		draw_texture_rect_region(lcd_tex, screen, src)
	if jackpot_round > 0:
		# Jackpot: gold pulse around the screen plus a compact counter strip so
		# the video stays visible instead of being covered by three text lines.
		var glow := 0.55 + 0.45 * sin(Time.get_ticks_msec() / 120.0)
		var tint := Color(1.0, 0.85, 0.35, glow)
		var band := Rect2(screen.position.x, screen.end.y - 30, screen.size.x, 30)
		draw_rect(band, Color(0.02, 0.03, 0.06, 0.88), true)
		var label := "大当たり ROUND %d/%d  %d/%d球" % [jackpot_round, JACKPOT_ROUNDS, jackpot_hits, ROUND_BALL_LIMIT]
		draw_string(font, Vector2(band.position.x + 1, band.position.y + 20), label,
			HORIZONTAL_ALIGNMENT_CENTER, band.size.x, 12, Color(0, 0, 0, 0.85))
		draw_string(font, Vector2(band.position.x, band.position.y + 19), label,
			HORIZONTAL_ALIGNMENT_CENTER, band.size.x, 12, Color(1.0, 0.88, 0.55))
		draw_rect(screen, tint, false, 1.5)
		draw_rect(screen.grow(3), Color(1.0, 0.85, 0.35, glow * 0.45), false, 1.0)
	else:
		draw_rect(screen, Color("#2a3a4e"), false, 1.5)


func _draw_pocket(target: Dictionary, font: Font) -> void:
	var pos: Vector2 = target["pos"]
	var size: Vector2 = target["size"]
	var kind: String = target["kind"]
	var color: Color = target["color"]
	var frame: Vector2 = target["frame"]
	var rect := Rect2(pos - size * 0.5, size)
	# 大入賞口 is drawn as a mouth that visibly opens during a round.
	if kind == "attacker":
		if jackpot_open:
			var pulse := 0.6 + 0.4 * sin(Time.get_ticks_msec() / 90.0)
			draw_rect(rect, Color(1.0, 0.82, 0.35, pulse), true)
		else:
			draw_rect(rect, Color("#3a2226"), true)
			draw_rect(rect, Color("#8d4a48"), false, 1.5)
		if not jackpot_open:
			draw_string(font, Vector2(rect.position.x, pos.y + 4), "CLOSED",
				HORIZONTAL_ALIGNMENT_CENTER, size.x, 10, Color("#8d6a68"))
			draw_string(font, Vector2(pos.x - 60, rect.position.y - 4), "大入賞口",
				HORIZONTAL_ALIGNMENT_CENTER, 120, 11, Color("#c98d86"))
			return
		draw_string(font, Vector2(rect.position.x, pos.y + 5), "大入賞口 %d球" % int(target["points"]),
			HORIZONTAL_ALIGNMENT_CENTER, size.x, 13, Color("#2a1c10"))
		return
	# 一般入賞口 / ヘソ: a plate with a real hole in it. Only the hole is a
	# scoring zone, exactly like the counters on a real machine.
	var plate := Rect2(pos - frame * 0.5, frame)
	draw_rect(plate, color.darkened(0.45), true)
	draw_rect(plate, color, false, 1.5)
	draw_rect(rect, Color("#05090f"), true)
	draw_rect(rect, color.lightened(0.35), false, 1.0)
	draw_string(font, Vector2(pos.x - 50, plate.position.y - 4), str(target["label"]),
		HORIZONTAL_ALIGNMENT_CENTER, 100, 10, Color("#9fb6cc"))
	draw_string(font, Vector2(pos.x - 50, plate.end.y + 11), "%d球" % int(target["points"]),
		HORIZONTAL_ALIGNMENT_CENTER, 100, 11, Color("#ffe19a"))


func _draw_hud(font: Font) -> void:
	if game_state != "playing":
		return
	draw_string(font, Vector2(48, 27), "PACHINKO ROGUELIKE  /  v0.9.2 ROGUE BUILD",
		HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color("#dce7f2"))
	draw_string(font, Vector2(500, 27), "STAGE %d / %d" % [stage, RunState.STAGE_COUNT],
		HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color("#ffd166"))
	# 経過タイマー. There is no countdown any more: it only tells you how long the
	# stage is taking, so it stays neutral grey instead of turning red.
	draw_string(font, Vector2(612, 27), "経過 %04.1fs" % stage_elapsed, HORIZONTAL_ALIGNMENT_LEFT, -1, 14,
		Color("#7d93a8"))
	draw_string(font, Vector2(50, 62), "持玉 %04d" % held_balls, HORIZONTAL_ALIGNMENT_LEFT, -1, 22, Color("#ffffff"))
	draw_string(font, Vector2(180, 62), "出玉 %05d" % won_balls, HORIZONTAL_ALIGNMENT_LEFT, -1, 19,
		Color("#ffe19a") if flash > 0.0 else Color("#f3c36b"))
	var tgt := run.stage_target()
	draw_string(font, Vector2(340, 62), "目標 持玉 %d/%d" % [held_balls, tgt], HORIZONTAL_ALIGNMENT_LEFT, -1, 12,
		Color("#b9c9d8") if held_balls < tgt else Color("#8ee6c8"))
	draw_string(font, Vector2(430, 62), "場上 %d/%d" % [active_balls, run.max_active()],
		HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color("#b9c9d8"))
	if combo >= 3:
		var pulse := 0.65 + 0.35 * sin(Time.get_ticks_msec() / 90.0)
		var cc := Color("#ff8a5c") if combo >= 30 else Color("#ffd166")
		draw_string(font, Vector2(520, 64), "連鎖 %d" % combo, HORIZONTAL_ALIGNMENT_LEFT, -1, 18,
			Color(cc.r, cc.g, cc.b, pulse))
		draw_string(font, Vector2(596, 62), "%.2fx" % run.combo_mult(combo), HORIZONTAL_ALIGNMENT_LEFT, -1, 11,
			Color(1.0, 0.85, 0.5, 0.8))
	draw_string(font, Vector2(50, 105), "大当り %d回" % jackpot_count, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color("#dce7f2"))
	var base_rate := 0.0
	if shots_fired > 0:
		base_rate = float(general_hits * run.pay_general() + start_hits * run.pay_start()) / float(shots_fired) * 100.0
	draw_string(font, Vector2(185, 105), "ベース %.1f%%  /  抽選 1/%d" % [base_rate, run.odds()],
		HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color("#7d93a8"))
	_draw_chips(font)
	# Stage progress: a thin bar right under the chips, above the first nail row.
	var bar := Rect2(55, 148, 610, 5)
	draw_rect(bar, Color("#1b2434"), true)
	var ratio := clampf(float(held_balls) / maxf(1.0, float(tgt)), 0.0, 1.0)
	draw_rect(Rect2(bar.position, Vector2(bar.size.x * ratio, bar.size.y)), Color("#8ee6c8"), true)
	draw_rect(bar, Color("#2f4256"), false, 1)
	# Message line sits below the board, clear of the rail.
	if message != "":
		draw_rect(Rect2(120, 784 + DROP, 480, 22), Color(0, 0, 0, 0.42), true)
		draw_string(font, Vector2(130, 800 + DROP), message, HORIZONTAL_ALIGNMENT_CENTER, 460, 13, Color("#ffe19a"))
	draw_string(font, Vector2(175, 827 + DROP), "LAUNCH POWER", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color("#c4d0dc"))
	draw_rect(launcher_bar_rect, Color("#39485b"), true)
	draw_rect(Rect2(launcher_bar_rect.position, Vector2(launcher_bar_rect.size.x * power, launcher_bar_rect.size.y)),
		Color("#e6a83d"), true)
	draw_circle(Vector2(launcher_bar_rect.position.x + launcher_bar_rect.size.x * power,
		launcher_bar_rect.position.y + 9), 12, Color("#fff0bd"))
	draw_string(font, Vector2(95, 872 + DROP), "CLICK: FIRE   /   MOUSE BAR: POWER   /   SPACE: FIRE   /   1-3: PICK   /   R: NEW RUN",
		HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color("#9eacbb"))


# Compact run inventory: character, ball, relics (×stacks) and cabinet cards.
func _draw_chips(font: Font) -> void:
	var items: Array = []
	items.append({"t": String(run.char_def()["name"]).substr(String(run.char_def()["name"]).find("・") + 1),
		"c": Color(run.char_def()["color"])})
	items.append({"t": String(RunState.BALLS[run.ball_id]["name"]), "c": Color("#8ee6c8")})
	for id in RunState.RELICS.keys():
		var n := run.count(String(id))
		if n > 0:
			items.append({"t": "%s×%d" % [String(RunState.RELICS[id]["name"]), n], "c": Color("#b8a6ff")})
	for id in RunState.CABINETS.keys():
		if run.has_cabinet(String(id)):
			items.append({"t": String(RunState.CABINETS[id]["name"]), "c": Color("#ffb066")})
	var x := 48.0
	var shown := 0
	for it in items:
		if shown >= 8:
			draw_string(font, Vector2(x + 2, 137), "…+%d" % (items.size() - shown),
				HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color("#7d93a8"))
			break
		var label := String(it["t"])
		var w := clampf(14.0 + 8.4 * float(label.length()), 52.0, 128.0)
		if x + w > 668.0:
			draw_string(font, Vector2(x + 2, 137), "…+%d" % (items.size() - shown),
				HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color("#7d93a8"))
			break
		var c: Color = it["c"]
		draw_rect(Rect2(x, 118, w, 18), Color(c.r, c.g, c.b, 0.15), true)
		draw_rect(Rect2(x, 118, w, 18), Color(c.r, c.g, c.b, 0.52), false, 1)
		draw_string(font, Vector2(x + 5, 131), label, HORIZONTAL_ALIGNMENT_LEFT, w - 8, 10, c.lightened(0.4))
		x += w + 6.0
		shown += 1


func _draw_select(font: Font) -> void:
	draw_rect(Rect2(Vector2.ZERO, VIEW), Color(0.035, 0.045, 0.07, 0.97), true)
	_ctext(font, 420, "PACHINKO ROGUELIKE", 30, Color("#ffe19a"))
	_ctext(font, 450, "同じ一発でも、役と道具と台で化ける", 13, Color("#9fb6cc"))
	_ctext(font, 482, "キャラクターを選択  （クリック / 1・2・3）", 12, Color("#dce7f2"))
	char_rects.clear()
	var w := 196.0
	var gap := 18.0
	var x0 := 360.0 - (w * 3.0 + gap * 2.0) * 0.5
	for i in RunState.CHARS.size():
		var c: Dictionary = RunState.CHARS[i]
		var r := Rect2(x0 + float(i) * (w + gap), 506, w, 216)
		char_rects.append(r)
		var col: Color = c["color"]
		draw_rect(r, Color("#141c28"), true)
		draw_rect(Rect2(r.position, Vector2(r.size.x, 4)), col, true)
		draw_rect(r, Color(col.r, col.g, col.b, 0.42), false, 1)
		draw_string(font, Vector2(r.position.x + 14, r.position.y + 40), String(c["name"]),
			HORIZONTAL_ALIGNMENT_LEFT, w - 62, 16, Color("#ffffff"))
		draw_string(font, Vector2(r.end.x - 34, r.position.y + 40), "[%d]" % (i + 1),
			HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(col.r, col.g, col.b, 0.85))
		draw_rect(Rect2(r.position.x + 14, r.position.y + 50, 46, 16), Color(col.r, col.g, col.b, 0.2), true)
		draw_string(font, Vector2(r.position.x + 16, r.position.y + 62), String(c["tag"]),
			HORIZONTAL_ALIGNMENT_LEFT, 44, 10, col.lightened(0.3))
		draw_multiline_string(font, Vector2(r.position.x + 14, r.position.y + 90), String(c["desc"]),
			HORIZONTAL_ALIGNMENT_LEFT, w - 28, 10, 5, Color("#c3d2e0"))
		draw_string(font, Vector2(r.position.x + 14, r.position.y + 168), "持玉 %d" % int(c["start"]),
			HORIZONTAL_ALIGNMENT_LEFT, w - 28, 12, Color("#ffe19a"))
		var bdef: Dictionary = RunState.BALLS[String(c.get("ball", "standard"))]
		var odds := 25.0 / float(c["odds"]) * float(bdef.get("odds", 1.0))
		draw_string(font, Vector2(r.position.x + 14, r.position.y + 188), "始動 1/%d" % int(round(odds)),
			HORIZONTAL_ALIGNMENT_LEFT, w - 28, 11, Color("#7d93a8"))
		draw_string(font, Vector2(r.position.x + 14, r.position.y + 206), "専用玉 %s" % String(bdef["name"]),
			HORIZONTAL_ALIGNMENT_LEFT, w - 28, 11, Color("#8ee6c8"))
	_ctext(font, 760, "全 6 ステージ／クリアごとに強化を 1 枚", 12, Color("#63798f"))


func _draw_draft(font: Font) -> void:
	draw_rect(Rect2(Vector2.ZERO, VIEW), Color(0.03, 0.04, 0.07, 0.97), true)
	_ctext(font, 412, "STAGE %d CLEAR" % stage, 26, Color("#ffe19a"))
	_ctext(font, 442, "強化を 1 つ選択  （クリック / 1・2・3）", 12, Color("#dce7f2"))
	offer_rects.clear()
	if offer.size() == 0:
		return
	var w := 196.0
	var gap := 18.0
	var x0 := 360.0 - (w * float(offer.size()) + gap * float(offer.size() - 1)) * 0.5
	for i in offer.size():
		var info := run.card_info(offer[i])
		var kind := String(info["kind"])
		var col := Color("#8ee6c8")
		if kind == "relic":
			col = Color("#b8a6ff")
		elif kind == "cabinet":
			col = Color("#ffb066")
		var r := Rect2(x0 + float(i) * (w + gap), 470, w, 250)
		offer_rects.append(r)
		draw_rect(r, Color("#141c28"), true)
		draw_rect(Rect2(r.position, Vector2(r.size.x, 4)), col, true)
		draw_rect(r, Color(col.r, col.g, col.b, 0.45), false, 1)
		draw_rect(Rect2(r.position.x + 14, r.position.y + 20, 52, 16), Color(col.r, col.g, col.b, 0.2), true)
		draw_string(font, Vector2(r.position.x + 16, r.position.y + 32), String(info["tag"]),
			HORIZONTAL_ALIGNMENT_LEFT, 50, 10, col.lightened(0.35))
		if String(info["level"]) != "":
			draw_string(font, Vector2(r.end.x - 58, r.position.y + 32), String(info["level"]),
				HORIZONTAL_ALIGNMENT_RIGHT, 44, 10, Color("#7d93a8"))
		draw_string(font, Vector2(r.position.x + 14, r.position.y + 70), String(info["name"]),
			HORIZONTAL_ALIGNMENT_LEFT, w - 28, 17, Color("#ffffff"))
		draw_multiline_string(font, Vector2(r.position.x + 14, r.position.y + 100), String(info["desc"]),
			HORIZONTAL_ALIGNMENT_LEFT, w - 28, 10, 6, Color("#c3d2e0"))
		draw_string(font, Vector2(r.position.x + 14, r.position.y + 230), "[%d] 選ぶ" % (i + 1),
			HORIZONTAL_ALIGNMENT_LEFT, w - 28, 12, Color(col.r, col.g, col.b, 0.85))
	_ctext(font, 756, "所持: %s   総出玉 %d   最高連鎖 %d" % [_run_summary(), won_balls, combo_best],
		11, Color("#63798f"))


func _ctext(font: Font, y: float, text: String, size: int, color: Color) -> void:
	var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	draw_string(font, Vector2(360.0 - w * 0.5, y), text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, color)


func _run_summary() -> String:
	var parts: Array[String] = []
	for id in RunState.RELICS.keys():
		var n := run.count(String(id))
		if n > 0:
			parts.append("%s×%d" % [String(RunState.RELICS[id]["name"]), n])
	for id in RunState.CABINETS.keys():
		if run.has_cabinet(String(id)):
			parts.append(String(RunState.CABINETS[id]["name"]))
	if parts.is_empty():
		return "なし"
	return "・".join(parts)


class BallVisual extends Node2D:
	# 連鎖 heat: the sphere runs white -> red as its own chain grows and catches
	# fire at 10. Per-ball, like the chain itself: a fresh ball is always white,
	# which is what makes a long chain readable at a glance on a crowded board.
	const HEAT_CHAIN := 10.0
	var radius := 8.0
	var color := Color.WHITE
	var glow := false
	var heat := 0.0
	var burning := false

	func _process(_delta: float) -> void:
		var p := get_parent()
		var c := 0
		if p != null and p.has_meta("chain"):
			c = int(p.get_meta("chain"))
		var h := clampf(float(c) / HEAT_CHAIN, 0.0, 1.0)
		var b := c >= int(HEAT_CHAIN)
		if not is_equal_approx(h, heat) or b != burning:
			heat = h
			burning = b
			queue_redraw()
		elif burning:
			# Flames flicker every frame; no state change needed to justify it.
			queue_redraw()

	func _draw() -> void:
		var hot := Color("#ff2f1f")
		var col := color.lerp(hot, heat)
		var t := Time.get_ticks_msec() / 1000.0
		if glow or heat > 0.0:
			draw_circle(Vector2.ZERO, radius * (1.9 + 0.6 * heat),
				Color(col.r, col.g, col.b, 0.09 + 0.14 * heat))
			draw_circle(Vector2.ZERO, radius * 1.3, Color(col.r, col.g, col.b, 0.12 + 0.20 * heat))
		draw_circle(Vector2.ZERO, radius, col)
		draw_circle(Vector2(-2.5, -2.5), radius * 0.36, Color(1, 1, 1, 0.9))
		if burning:
			# 燃焼: three tongues rising off the top with phase-shifted sines, then a
			# white-hot core over the sphere.
			for i in 3:
				var ph := t * 11.0 + float(i) * 2.09
				var lift := -radius - 2.0 - (0.5 + 0.5 * sin(ph)) * 7.0
				var side := sin(ph * 0.7) * 3.2
				var s := radius * (0.62 - 0.13 * float(i)) * (0.75 + 0.25 * sin(ph * 1.9))
				draw_circle(Vector2(side, lift), s,
					Color(1.0, 0.42 + 0.18 * float(i), 0.08, 0.55 - 0.10 * float(i)))
			draw_circle(Vector2.ZERO, radius * 1.5, Color(1.0, 0.45, 0.10, 0.22))
			draw_circle(Vector2.ZERO, radius * 0.62, Color(1.0, 0.95, 0.72, 0.95))


class Windmill extends Node2D:
	var radius := 24.0
	var spin := 2.4
	func _process(delta: float) -> void:
		rotation += spin * delta
	func _draw() -> void:
		for i in range(4):
			var a := TAU * float(i) / 4.0
			draw_line(Vector2.ZERO, Vector2(cos(a), sin(a)) * radius, Color("#8fb4d8"), 5)
		draw_circle(Vector2.ZERO, 5.5, Color("#d7e0e8"))

















