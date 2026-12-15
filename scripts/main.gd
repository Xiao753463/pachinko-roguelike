extends Node2D

# 夜市式（台灣彈珠台）柏青哥。一輪的節奏：
#   投注を決める → 抽選で倍率（×2/×4/×6/×8/×16）→ 盤面下段に入賞口が並ぶ
#   → 追加投注（任意）→ 拉把を拉下放開 → 1 球発射 → 穴に入れば 投注 × 倍率
# 倍率ごとに入賞口の「格数」が決まる（×2 は 5 格、×16 は 1 格）。格の幅は
# 固定なので、高倍率ほど当たる面積が小さくなる。
#
# 盤面（弧・下料口・釘・風車・中央役物・LCD）と物理は v0.9 系の調整済み
# ジオメトリをそのまま使い、下段の入賞口だけをラウンドごとに作り直す。

# ===== Machine tuning =====
const BALL_SCENE_RADIUS := 12.0     # v1.3 で 8 → 12（見た目 +50%、専用珠の絵が入る前提）
const LAUNCH_JITTER_SPEED := 0.012
const LAUNCH_JITTER_X := 1.5
const LAUNCH_JITTER_Y := 1.0
# ガイド（発射レーン＝弧＝下料口）の中では玉を LAYER_GUIDE_BALL に切り替えて
# 玉同士をすり抜けさせる。狭い通路で後続が先行を弾き落とすのを防ぐため。
const LAYER_WORLD := 1
const LAYER_BOARD_BALL := 2
const LAYER_GUIDE_BALL := 3
# 9:16 化で盤面を下へ 384px 延長した。弧と下料口の形はそのままなので、
# 玉が弧の頂点に着く速度が変わらないよう初速をエネルギー保存で補正している。
const DROP := 384.0
const VIEW := Vector2(720, 1280)
const BOARD := Rect2(55, 75, 610, 735 + DROP)
const LAUNCH_POS := Vector2(693, 755 + DROP)
const LAUNCH_SPEED_MIN := 1130.0     # 弧まで届かない領域を作るため下限を下げた
const LAUNCH_SPEED_MAX := 1860.0
const ARC_CLEAR_POWER := 0.35        # これ以下は弧を越えられず空振り
# 天レールを出て盤面へ入る瞬間に、速度をこの倍率へ落とす（発射威力 50% 減）。
# レールを登る速度は落とさないので「弧を越えられるか」の判定は今までどおり。
const ENTRY_SPEED_MUL := 0.5
const AIM_LO := 0.58                 # 狙い目ゲージ（実測で入賞口に届く帯）
const AIM_HI := 0.78

# ===== 天レール（feed rail） =====
const ARC_CENTER := Vector2(636.0, 218.0)
const ARC_DEGREES := 70.0
const ARC_RADII := [36.0, 80.0]      # inner / outer feed rail, 44 px channel（球 24px 用に拡張）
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
const WINDMILL_POS := [
	Vector2(215, 300), Vector2(505, 300), Vector2(215, 470), Vector2(505, 470)
]
# 4 關以後追加的風車（關卡參數 mills 會決定用幾個）
const WINDMILL_EXTRA := [
	Vector2(150, 640), Vector2(570, 640), Vector2(300, 700), Vector2(420, 700)
]

# 釘配列（実機に近い密度：釘間隔 ≒ ボール 3 個分）
# 左右の外壁と釘の隙間はボール径 16px より狭くしてある。隙間を開けると球が
# 壁沿いを滑り落ちて下段の左右に偏り、中央に落ちる球が激減する（実測で
# 31 発中 17 発が壁沿いだった）。
const PEG_LEFT := 99.0
# 最左の列は作らない。外壁と釘の隙間が 9.5px しかなく、玉はそこへ入れない代わりに
# 釘の頭と壁の間の V に乗って永久に震え続けた（実測で 22 秒回収に引っかかる個体が
# 毎投のように出た）。左 1 列を空けると壁沿いに素直に落ちるので詰まらない。
const PEG_COL_SKIP := 0
# 天レールを出た玉は y≒164 をほぼ水平（毎秒 500px 前後）で飛ぶ。1 段目の釘を
# 165 に置くと玉が釘の頭を「水面を石のように」跳ねて 2 秒も盤面の上を滑る
# （実測: x 665→300 まで跳ねてから落下）。70px 以上あけて落とす。
const PEG_TOP := 240.0
const PEG_COLS := 10
const PEG_ROWS := 15
const PEG_ROW_LIMIT := 850.0
# 釘を広げる（横 50→58、縦 42→45）。間隔が狭いと玉が釘の間で詰まりやすく、
# 広げると 1 回の落下で叩く釘が減って連鎖は伸びにくいが詰まりも減る。
const PEG_COL_GAP := 58.0
const PEG_ROW_GAP := 45.0
# 0.72 だと 1 球が盤面で 8〜10 秒も跳ね続ける（1 投 1 球の今は、長すぎる）。
# 0.52 まで落とすと 4〜5 秒で下段に届き、跳ね方の偏りも小さくなる。
const PEG_BOUNCE := 0.60

# ===== 夜市ラウンド =====
const SLOT_ROW_Y := 905.0        # 入賞口の口（上端）
const SLOT_H := 81.0
const SLOT_SPAN := 560.0         # 入賞口を並べる横幅（この中に等間隔で置く）
const SLOT_LEFT := 57.0          # 一番左の口の左端（盤面の左壁のすぐ内側）
const JACKPOT_OFFSET := 48.0     # ×16（1 格）だけ中央の谷を避けて右へずらす量
const DEAD_Y := 980.0            # アウト（下段の外）を拾うライン
const DRAW_HOLD := 0.75          # 出目が止まってから操作可能になるまで
const LEVELUP_HOLD := 2.2        # 關卡達成的演出時間
const RESOLVE_HOLD := 1.10       # 結果カードを見せる時間
# リール: 回り続けて、押して止めた位置がそのまま出目になる（抽選は内部で重み付き）
const REEL_SPIN_SPEED := 15.0    # 目盛り/秒
const REEL_LOCK_TIME := 0.55     # 停止アニメの長さ
# 拉把（レバー）。右の玉レーン脇に縦置き。引いた量がそのまま発射の強さになる。
const LEVER_X := 690.0
const LEVER_TRACK_TOP := 1102.0
const LEVER_REST_Y := 1146.0
const LEVER_TRAVEL := 74.0
const LEVER_KNOB_R := 23.0
const LEVER_ZONE := Rect2(658, 1084, 62, 196)
const POWER_LO := 0.24           # 引きが浅すぎると弧まで届かない（=空振り）
const POWER_HI := 1.0
const BTN_MINUS := Rect2(180, 1150, 44, 32)
const BTN_PLUS := Rect2(232, 1150, 44, 32)
const BTN_MAIN := Rect2(296, 1150, 350, 32)
const GAUGE_BAR := Rect2(46, 1214, 366, 16)

# A ball that cannot move for this long is treated as drained. Before that it gets
# nudged: a ball resting on a peg head is a physics artefact, not a game state, and
# silently eating it looks like a bug to the player.
const STUCK_SPEED := 22.0
const NUDGE_AFTER := 1.2
const NUDGE_GAP := 0.45
const STUCK_SECONDS := 5.0
const BALL_MAX_LIFE := 9.0       # 何があっても 1 球はこの秒数で回収する（詰まり保険）

# ===== 状態 =====
var game_state := "select"   # select / bet / draw / add / live / resolve / over
var run: RunState = null
var ammo: Array = []          # 弾倉（専用玉 2 + 普通玉 8 をシャッフル）
var ammo_at := 0
var held_balls := RunState.START_TRAY
var carry_in := 0       # 前一關帶進來的結餘紅利
var goal_tray := RunState.GOAL_TRAY   # テストから引き上げられるように var にしてある
var won_balls := 0
var bet := RunState.BET_DEFAULT
var stake := 0
var drawn_mult := 0
var round_no := 0
var free_round := false
var draw_t := 0.0
var resolve_t := 0.0
var round_open := false
var last_result := ""
var result_hit := false
var power := 0.68
var lever_pull := 0.0
var lever_vis := 0.0
var lever_vel := 0.0
var dragging := false
# 抽選リール
var reel_pos := 0.0        # 何番目の目盛りか（端数あり）
var reel_locking := false
var reel_lock_t := 0.0
var reel_from := 0.0
var reel_to := 0.0
var pending_mult := 0      # 停止時に決めた出目（_settle_draw で使い回す）
var active_balls := 0
var balls_spawned := 0
var flash := 0.0
var message := ""
var lcd_glow := 0.0
# 統計
var rounds_played := 0
var slot_hits := 0
var misses := 0
var best_pay := 0
var best_mult := 0
var total_paid := 0
var best_held := RunState.START_TRAY
# 計測用（sim が読む）: 倍率ごとの抽選回数と的中回数、実際に賭けた玉数。
var mult_draws := {}
var mult_hits := {}
var staked_total := 0
var land_x := -1.0      # 直近の球が最後にいた x（sim の分布測定用）
var flight_t := 0.0     # 直近の球の飛行時間（sim の測定用）
var cross_x: Array[float] = []   # 入賞口の 25px 上を通過した x（sim の分布測定用）
var fail_lane := 0      # レーンに戻って落ちた球 / 盤外へ出た球
var fail_stuck := 0     # 3 秒動けず回収された球
# 盤面
var pegs: Array[Vector2] = []
var windmills: Array[Vector2] = []
var slot_rects: Array[Rect2] = []   # 倍率マス（HUD の「N 格」用）
var cells: Array = []               # 10 マス全部（mult / is_mult / rect）
var hit_mult := 0.0                 # 実際に落ちたマスの倍率
var resolve_at := Vector2(360, 950)
var paid_now := 0                   # このラウンドで実際に払った籌碼（空振りの返金用）
var slot_mult := 0
var char_rects: Array[Rect2] = []
var combo := 0
var combo_best := 0
var fx: Array[Dictionary] = []
var fx_layer: Node2D = null
var _board_visual_visible := true

# ===== 中央役物 LCD 動画 =====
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
	# balls stop registering nail contacts at all. A camera moves only the view.
	cam = Camera2D.new()
	cam.anchor_mode = Camera2D.ANCHOR_MODE_FIXED_TOP_LEFT
	cam.position = Vector2.ZERO
	cam.enabled = true
	add_child(cam)
	_enter_select()
	queue_redraw()


func _reset_geometry() -> void:
	windmills.clear()
	for p in WINDMILL_POS:
		windmills.append(p)
	var want := int(run.level_def().get("mills", WINDMILL_POS.size()))
	var extra_i := 0
	while windmills.size() < want and extra_i < WINDMILL_EXTRA.size():
		windmills.append(WINDMILL_EXTRA[extra_i])
		extra_i += 1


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
	flash = maxf(0.0, flash - delta)
	lcd_glow = maxf(0.0, lcd_glow - delta)
	lcd_time = fmod(lcd_time + delta, float(LCD_FRAMES) / LCD_FPS)
	_update_fx(delta)
	_update_shake(delta)
	_update_lever(delta)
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
	if combo > combo_best:
		combo_best = combo
	best_held = maxi(best_held, held_balls)
	match game_state:
		"draw":
			draw_t += delta
			if drawn_mult == 0:
				if reel_locking:
					# 押してから止まるまで: 減速しながら目標の目盛りへ吸い込まれる。
					reel_lock_t += delta
					var p := clampf(reel_lock_t / REEL_LOCK_TIME, 0.0, 1.0)
					var e := 1.0 - pow(1.0 - p, 3.0)
					reel_pos = lerpf(reel_from, reel_to, e)
					if p >= 1.0:
						reel_pos = fposmod(reel_to, float(RunState.MULTS.size()))
						_settle_draw()
				else:
					reel_pos = fposmod(reel_pos + REEL_SPIN_SPEED * delta, float(RunState.MULTS.size()))
			elif draw_t >= DRAW_HOLD:
				game_state = "add"
				message = "拉一下拉把發射（也能按跟注把賭注 ×2）"
		"live":
			# Fallback: the ball vanished (stuck-recycle / fell out of bounds).
			if round_open and active_balls <= 0:
				_resolve_round(false, 0)
		"resolve":
			resolve_t -= delta
			if resolve_t <= 0.0:
				_next_round()
		"levelup":
			resolve_t -= delta
			if resolve_t <= 0.0:
				held_balls = run.level_start() + carry_in
				best_held = maxi(best_held, held_balls)
				_start_bet()
	# Overlays are drawn by this node, so child nodes (balls, mills, sparks) would
	# punch through them. Hide them while a menu is up.
	_sync_board_visuals(game_state != "select" and game_state != "over" and game_state != "clear")
	queue_redraw()


func _sync_board_visuals(show_board: bool) -> void:
	if _board_visual_visible == show_board:
		return
	_board_visual_visible = show_board
	if not show_board:
		shake_amp = 0.0
		if cam != null:
			cam.offset = Vector2.ZERO
	for child in get_children():
		if child is RigidBody2D or child is Windmill or child is BallVisual or child is FxLayer:
			child.visible = show_board


# ガイドの中では玉同士をすり抜けさせる。盤面に出たら通常の衝突に戻す。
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
		# 弧を出て盤面へ入るときに威力を半分に落とす（1 球につき 1 回だけ）。
		if not body.has_meta("entry_done"):
			body.set_meta("entry_done", true)
			body.linear_velocity *= ENTRY_SPEED_MUL


func _track_stuck_balls(delta: float) -> void:
	for child in get_children():
		if not _is_ball(child):
			continue
		var body := child as RigidBody2D
		if body == null:
			continue
		if body.has_meta("scored"):
			continue
		body.set_meta("air_t", float(body.get_meta("air_t", 0.0)) + delta)
		# 空振り（力道不足）: 弧まで届かずレーンを滑り落ちてきた玉。玉も賭けも
		# 消費せず、そのまま撃ち直せる。玉は下から列へ戻る。
		if body.position.y < 1000.0 and body.position.x > 660.0:
			body.set_meta("rose", true)
		if bool(body.get_meta("rose", false)) and body.position.y > 1122.0 and body.linear_velocity.y > 0.0:
			body.set_meta("scored", true)
			var back := body.position
			body.queue_free()
			_sputter(back)
			continue
		# Hard cap: 玉が溝にはまって微振動し続けると `idle` が毎回リセットされ、
		# 回収もアウトも起きずにラウンドが永久に終わらない。時間で必ず落とす。
		if float(body.get_meta("air_t", 0.0)) > BALL_MAX_LIFE:
			body.set_meta("scored", true)
			fail_stuck += 1
			print("LIFEOUT x=%.0f y=%.0f t=%.1f" % [body.position.x, body.position.y, float(body.get_meta("air_t", 0.0))])
			body.queue_free()
			continue
		if not body.has_meta("crossed") and body.position.y >= SLOT_ROW_Y - 22.0 and body.position.x < 660.0 and body.linear_velocity.y > 0.0:
			body.set_meta("crossed", true)
			cross_x.append(body.position.x)
		# Bail out of anything that left the cabinet, whatever the reason.
		if body.position.y > 1180.0 or body.position.x < 0.0 or body.position.x > 720.0:
			body.set_meta("scored", true)
			fail_lane += 1
			body.queue_free()
			continue
		_update_ball_layer(body)
		var idle: float = body.get_meta("idle_time", 0.0)
		if body.linear_velocity.length() < STUCK_SPEED:
			idle += delta
		else:
			idle = 0.0
		body.set_meta("idle_time", idle)
		if idle > NUDGE_AFTER and idle < STUCK_SECONDS:
			var nt := float(body.get_meta("nudge_t", 0.0)) - delta
			if nt <= 0.0:
				nt = NUDGE_GAP
				# 盤面の振動で玉を起こす（実機でも台を叩くと動く）。
				body.linear_velocity += Vector2(randf_range(-55.0, 55.0), randf_range(-30.0, 10.0))
			body.set_meta("nudge_t", nt)
		if idle > STUCK_SECONDS:
			body.set_meta("scored", true)
			fail_stuck += 1
			print("STUCK x=%.0f y=%.0f v=%.0f" % [body.position.x, body.position.y, body.linear_velocity.length()])
			body.queue_free()


func _award(count: int) -> void:
	held_balls += count
	won_balls += count


# ===== 入力 =====
func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			if _handle_click(event.position):
				return
			if (game_state == "bet" or game_state == "add") and LEVER_ZONE.has_point(event.position):
				dragging = true
				_update_pull(event.position)
		elif dragging:
			dragging = false
			_release_lever()
		return
	if event is InputEventMouseMotion and dragging:
		_update_pull(event.position)
		return
	if event is InputEventKey and event.pressed and not event.echo:
		match game_state:
			"select":
				if event.keycode >= KEY_1 and event.keycode <= KEY_3:
					_choose_char(event.keycode - KEY_1)
			"bet":
				if event.keycode == KEY_LEFT or event.keycode == KEY_A:
					bet = maxi(RunState.BET_MIN, bet - RunState.BET_STEP)
				elif event.keycode == KEY_RIGHT or event.keycode == KEY_D:
					bet = mini(maxi(RunState.BET_MIN, held_balls), bet + RunState.BET_STEP)
				elif event.keycode == KEY_SPACE:
					_press_draw()
			"add":
				if event.keycode == KEY_SPACE:
					_fire_now()
				elif event.keycode == KEY_UP or event.keycode == KEY_W:
					power = minf(POWER_HI, power + 0.06)
				elif event.keycode == KEY_DOWN or event.keycode == KEY_S:
					power = maxf(POWER_LO, power - 0.06)
			"draw":
				if event.keycode == KEY_SPACE:
					_stop_reel()
			"over":
				if event.keycode == KEY_R:
					_restart()
			"clear":
				if event.keycode == KEY_R:
					_restart()


func _handle_click(pos: Vector2) -> bool:
	if game_state == "select":
		for i in char_rects.size():
			if char_rects[i].has_point(pos):
				_choose_char(i)
				return true
		return false
	if game_state == "bet":
		if BTN_MINUS.has_point(pos):
			bet = maxi(RunState.BET_MIN, bet - RunState.BET_STEP)
			return true
		if BTN_PLUS.has_point(pos):
			bet = mini(maxi(RunState.BET_MIN, held_balls), bet + RunState.BET_STEP)
			return true
		if BTN_MAIN.has_point(pos):
			_press_draw()
			return true
		return false
	if game_state == "draw":
		# どこを押しても止まる（停止ボタンも盤面も同じ）。
		_stop_reel()
		return true
	if game_state == "add":
		if BTN_MINUS.has_point(pos) or BTN_PLUS.has_point(pos):
			_press_add()
			return true
		if BTN_MAIN.has_point(pos):
			_fire_now()
			return true
	return false


func _update_pull(pos: Vector2) -> void:
	lever_pull = clampf((pos.y - LEVER_REST_Y) / LEVER_TRAVEL, 0.0, 1.0)
	power = clampf(lerpf(POWER_LO, POWER_HI, lever_pull), POWER_LO, POWER_HI)


# 拉把を離す = 発射。引きが浅いと弧まで届かず空振りになる（実機と同じ）。
func _release_lever() -> void:
	if lever_pull > 0.04:
		power = clampf(lerpf(POWER_LO, POWER_HI, lever_pull), POWER_LO, POWER_HI)
	if game_state == "bet":
		message = "先按「開始抽選」"
	elif game_state == "add":
		_fire_now()
	lever_vis = lever_pull
	lever_vel = -7.5            # 反作用で跳ね返る
	lever_pull = 0.0


# 反作用のスプリング。引いた位置から 0 へ減衰振動で戻る。
func _update_lever(delta: float) -> void:
	var target := lever_pull if dragging else 0.0
	lever_vel += (target - lever_vis) * 320.0 * delta
	lever_vel *= exp(-10.0 * delta)
	lever_vis = clampf(lever_vis + lever_vel * delta, -0.12, 1.05)


# ===== ラウンド進行 =====
func _enter_select() -> void:
	game_state = "select"
	message = ""
	char_rects.clear()
	queue_redraw()


func _choose_char(idx: int) -> void:
	if game_state != "select" or idx < 0 or idx >= RunState.CHARS.size():
		return
	run = RunState.new()
	run.set_char(String(RunState.CHARS[idx]["id"]))
	run.level = 0
	goal_tray = run.level_goal()
	ammo = run.make_ammo()
	ammo_at = 0
	held_balls = run.level_start()
	carry_in = 0
	won_balls = 0
	bet = RunState.BET_DEFAULT
	stake = 0
	drawn_mult = 0
	round_no = 0
	rounds_played = 0
	slot_hits = 0
	misses = 0
	best_pay = 0
	best_mult = 0
	total_paid = 0
	staked_total = 0
	mult_draws.clear()
	mult_hits.clear()
	combo_best = 0
	best_held = held_balls
	_reset_geometry()
	_clear_balls()
	_clear_board()
	_build_board()
	_clear_slots()
	_start_bet()
	flash = 0.4


func _start_bet() -> void:
	game_state = "bet"
	stake = 0
	paid_now = 0
	drawn_mult = 0
	_clear_slots()
	last_result = ""
	message = "決定下注後按「開始抽選」"
	bet = clampi(bet, RunState.BET_MIN, maxi(RunState.BET_MIN, held_balls))
	queue_redraw()


# 下注を確定して抽選へ。鐵雄は 4 投に 1 投がタダ（下注が引かれない）。
func _press_draw() -> void:
	if game_state != "bet":
		return
	if held_balls < RunState.BET_MIN:
		_next_round()
		return
	bet = clampi(bet, RunState.BET_MIN, held_balls)
	var free_n := int(run.char_def()["free"])
	free_round = free_n > 0 and (round_no + 1) % free_n == 0
	stake = bet
	run.pending_ball = cur_ball()      # 次に撃つ玉で抽選の重みが決まる
	paid_now = 0
	if not free_round:
		held_balls -= stake
		staked_total += stake
		paid_now = stake
	round_no += 1
	drawn_mult = 0
	draw_t = 0.0
	reel_pos = 0.0
	reel_locking = false
	reel_lock_t = 0.0
	_clear_slots()
	game_state = "draw"
	message = "轉動中…　按一下停止"
	_add_shake(1.0)
	queue_redraw()


# リール停止。出目は内部で重み付き抽選済みで、そこへ減速しながら吸い込む。
func _stop_reel() -> void:
	if game_state != "draw" or drawn_mult != 0 or reel_locking:
		return
	var m := run.draw_mult()
	pending_mult = m
	var idx := RunState.MULTS.find(m)
	if idx < 0:
		idx = 0
	var n := float(RunState.MULTS.size())
	var cur := fposmod(reel_pos, n)
	# 見た目は最低 1 周は回してから止める（回転している実感を残す）。
	var target := idx
	while target <= cur + 1.2:
		target += n
	reel_from = cur
	reel_to = target
	reel_lock_t = 0.0
	reel_locking = true
	message = "停止！"
	_add_shake(1.2)
	queue_redraw()


# 跟注（コール）: 出目を見てから同じ額を上乗せする＝賭け金が 2 倍になる。
func _press_add() -> void:
	if game_state != "add":
		return
	var add := stake
	if add <= 0 or held_balls < add:
		message = "籌碼不夠跟注"
		queue_redraw()
		return
	held_balls -= add
	paid_now += add
	stake += add
	staked_total += add
	message = "跟注  +%d  （下注 %d）" % [add, stake]
	_add_fx(Vector2(300, 1168), Vector2(0, -60), 0.4, Color("#ffd166"), 3.0, "spark")
	queue_redraw()


func _settle_draw() -> void:
	# 出目は「止めた瞬間」に決めた値をそのまま使う（ここで引き直すとリールの位置と
	# 実際の倍率がズレる）。
	drawn_mult = pending_mult if pending_mult != 0 else run.draw_mult()
	pending_mult = 0
	best_mult = maxi(best_mult, drawn_mult)
	mult_draws[drawn_mult] = int(mult_draws.get(drawn_mult, 0)) + 1
	_build_slots(run.slot_count(drawn_mult), drawn_mult)
	draw_t = 0.0            # ここから DRAW_HOLD 秒だけ見せて操作可能にする
	reel_locking = false
	flash = 0.6
	lcd_glow = 1.2 if drawn_mult >= 8 else 0.0
	message = "倍率 ×%d　倍率格 %d/10" % [drawn_mult, slot_rects.size()]
	_add_fx(Vector2(360, 450), Vector2.ZERO, 0.8, _mult_color(drawn_mult), 90.0, "ring")
	# 粒は出目の文字を隠さないよう、入賞口の列のほうへ散らす。
	_fx_burst(Vector2(360, 916), _mult_color(drawn_mult), 22, 1.2)
	_add_shake(SHAKE_POCKET + (2.4 if drawn_mult >= 8 else 0.0))


func _fire_now() -> void:
	if game_state != "add":
		return
	game_state = "live"
	round_open = true
	var spd := lerpf(LAUNCH_SPEED_MIN, LAUNCH_SPEED_MAX, clampf(power, 0.0, 1.0)) * run.speed_mul()
	_spawn_ball(spd)
	_add_shake(SHAKE_FIRE + 1.6 * power)
	message = "發射　力道 %d%%" % int(round(power * 100.0))


func _resolve_round(hit: bool, chain: int) -> void:
	if game_state != "live" or not round_open:
		return
	round_open = false
	rounds_played += 1
	game_state = "resolve"
	resolve_t = RESOLVE_HOLD
	result_hit = hit
	var m := hit_mult if hit else 0.0
	if hit:
		slot_hits += 1
		mult_hits[drawn_mult] = int(mult_hits.get(drawn_mult, 0)) + 1
		var cm := run.combo_mult(chain)
		var pay := int(round(float(stake) * m * cm * run.payout()))
		_award(pay)
		total_paid += pay
		best_pay = maxi(best_pay, pay)
		if m < 1.0:
			last_result = "×%s 部分回收  +%d 籌碼" % [_fmt_mult(m), pay]
			message = last_result
			flash = 0.4
			_add_fx(resolve_at, Vector2.ZERO, 0.6, Color("#8fd4c0"), 70.0, "ring")
			_add_shake(SHAKE_POCKET)
		else:
			last_result = "×%s 的中  +%d 籌碼" % [_fmt_mult(m), pay]
			message = last_result
			flash = 0.8
			lcd_glow = 1.6
			_add_fx(Vector2(360, 470), Vector2.ZERO, 0.9, Color("#ffd166"), 160.0, "ring")
			_fx_burst(Vector2(360, 470), Color("#ffe19a"), 34, 1.7)
			_add_shake(SHAKE_ATTACK + 3.0 if m >= 8.0 else SHAKE_POCKET)
	else:
		misses += 1
		last_result = "×0 落球…  損失下注 %d" % stake
		message = "落球…"
		_add_fx(resolve_at, Vector2.ZERO, 0.5, Color("#7d93a8"), 40.0, "ring")
		_add_shake(SHAKE_PEG)
	# 玉は下段からレーンへ転がって戻り、弾倉の最後尾に並び直す。
	_return_ball(resolve_at)
	ammo_at = (ammo_at + 1) % maxi(1, ammo.size())
	queue_redraw()


func _fmt_mult(m: float) -> String:
	if is_equal_approx(m, round(m)):
		return "%d" % int(round(m))
	return "%.2f" % m


# 力道不足で戻ってきた玉: 玉も賭けも消費せず、そのまま撃ち直せる。
func _sputter(at: Vector2) -> void:
	if game_state != "live" or not round_open:
		return
	round_open = false
	held_balls += paid_now
	staked_total = maxi(0, staked_total - paid_now)
	paid_now = 0
	game_state = "add"
	last_result = "力道不足…  鋼珠滑回來（可重打）"
	message = "力道不足　賭注已退回（重新發射）"
	_add_fx(at, Vector2.ZERO, 0.4, Color("#7fd4ff"), 22.0, "ring")
	_add_fx(at, Vector2.ZERO, 0.3, Color(0.5, 0.83, 1.0, 0.6), 40.0, "pop")
	_add_shake(1.2)
	queue_redraw()


# 下段からレーン下まで転がって戻る演出（弾倉に並び直るのが見える）。
func _return_ball(from: Vector2) -> void:
	var r := ReturnShot.new()
	r.color = RunState.BALLS.get(cur_ball(), RunState.BALLS["standard"])["color"]
	r.from = from
	r.to = Vector2(699, 1150)
	add_child(r)


func _next_round() -> void:
	best_held = maxi(best_held, held_balls)
	if held_balls >= goal_tray:
		if run.next_level():
			# 結餘的 25%（上限 80）帶進下一關，目標與配當率也換一組。
			var carry := mini(int(float(held_balls - goal_tray) * 0.25), 80)
			goal_tray = run.level_goal()
			carry_in = carry
			game_state = "levelup"
			resolve_t = LEVELUP_HOLD
			message = "%s 達成！" % String(RunState.LEVELS[run.level - 1]["name"])
			flash = 1.0
			lcd_glow = 2.0
			_fx_burst(Vector2(360, 470), Color("#ffe19a"), 46, 2.0)
			_add_shake(SHAKE_ATTACK)
			_rebuild_for_level()
			queue_redraw()
			return
		game_state = "clear"
		message = "全部關卡達成！"
		flash = 1.0
		lcd_glow = 2.0
		_fx_burst(Vector2(360, 470), Color("#ffe19a"), 46, 2.0)
		_add_shake(SHAKE_ATTACK)
		queue_redraw()
		return
	if held_balls < RunState.BET_MIN:
		game_state = "over"
		best_held = maxi(best_held, held_balls)
		message = "籌碼用盡"
		queue_redraw()
		return
	_start_bet()


# 關卡交替: 盤面だけ作り直す（籌碼・投數・統計はそのまま持ち越す）。
func _rebuild_for_level() -> void:
	_clear_balls()
	_clear_board()
	_reset_geometry()
	_build_board()
	_clear_slots()


func _restart() -> void:
	_clear_balls()
	run = RunState.new()
	round_no = 0
	rounds_played = 0
	slot_hits = 0
	misses = 0
	best_pay = 0
	best_mult = 0
	total_paid = 0
	won_balls = 0
	combo = 0
	combo_best = 0
	power = 0.62
	lever_pull = 0.0
	lever_vis = 0.0
	lever_vel = 0.0
	fx.clear()
	_enter_select()


func _spawn_ball(speed: float) -> void:
	active_balls += 1
	var ball := RigidBody2D.new()
	balls_spawned += 1
	ball.name = "Ball%d" % balls_spawned
	ball.add_to_group("balls")
	ball.set_meta("counted", true)
	var bid := cur_ball()
	var bdef: Dictionary = RunState.BALLS.get(bid, RunState.BALLS["standard"])
	var jit := run.ball_jitter(bid)
	ball.position = LAUNCH_POS + Vector2(randf_range(-LAUNCH_JITTER_X, LAUNCH_JITTER_X) * jit,
			randf_range(-LAUNCH_JITTER_Y, LAUNCH_JITTER_Y) * jit)
	ball.set_meta("in_guide", true)
	ball.set_meta("ball_id", bid)
	ball.collision_layer = 1 << (LAYER_GUIDE_BALL - 1)
	ball.collision_mask = 1 << (LAYER_WORLD - 1)
	ball.gravity_scale = 1.0
	ball.mass = 0.8
	ball.linear_damp = 0.03
	ball.angular_damp = 0.05
	ball.continuous_cd = RigidBody2D.CCD_MODE_CAST_SHAPE
	ball.contact_monitor = true
	ball.max_contacts_reported = 4
	var shape_node := CollisionShape2D.new()
	var circle := CircleShape2D.new()
	circle.radius = BALL_SCENE_RADIUS
	shape_node.shape = circle
	ball.add_child(shape_node)
	var visual := BallVisual.new()
	visual.radius = BALL_SCENE_RADIUS
	visual.color = bdef["color"]
	visual.glow = true
	ball.add_child(visual)
	ball.tree_exiting.connect(_on_ball_removed.bind(ball))
	add_child(ball)
	ball.body_entered.connect(_on_ball_hit.bind(ball))
	ball.linear_velocity = Vector2.UP * speed * randf_range(1.0 - LAUNCH_JITTER_SPEED * jit,
		1.0 + LAUNCH_JITTER_SPEED * jit)


func _on_ball_removed(body: Node) -> void:
	if body != null and body.has_meta("counted"):
		active_balls = maxi(0, active_balls - 1)
		body.set_meta("counted", false)


func _is_ball(body: Node) -> bool:
	if body == null:
		return false
	return body.is_in_group("balls")


# 弾倉の先頭（次に撃つ玉）
func cur_ball() -> String:
	if ammo.is_empty():
		return "standard"
	return String(ammo[ammo_at % ammo.size()])


# 玉ごとの定義（専用玉だけ特殊効果を持つ）
func _ball_def(ball: Node) -> Dictionary:
	var bid := "standard"
	if ball != null:
		bid = String(ball.get_meta("ball_id", "standard"))
	return RunState.BALLS.get(bid, RunState.BALLS["standard"])


# ===== パーティクル =====
const FX_MAX := 460
const FX_MIN_IMPACT := 140.0
const FX_BALL_INTERVAL_MS := 45


class FxLayer extends Node2D:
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
					draw_circle(q["p"], w * 0.85, Color(1.0, 1.0, 1.0, c.a * 0.9 * k))


# ===== 画面揺れ =====
const SHAKE_FIRE := 0.8
const SHAKE_PEG := 2.0
const SHAKE_MILL := 2.4
const SHAKE_POCKET := 2.6
const SHAKE_START := 3.2
const SHAKE_ATTACK := 3.8
const SHAKE_JACKPOT := 6.0
const SHAKE_CAP := 6.5
const SHAKE_DECAY := 13.0
const SHAKE_PEG_GAP := 0.20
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
	if cam != null:
		cam.offset = Vector2(sin(shake_phase * 1.31) * shake_amp,
			cos(shake_phase * 1.77) * shake_amp * 0.82)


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
			var v: Vector2 = q["v"]
			v.y += 1050.0 * delta
			v *= exp(-1.2 * delta)
			q["v"] = v
			q["p"] = Vector2(q["p"]) + v * delta
		i -= 1


func _fx_sparks(pos: Vector2, dir: Vector2, power: float, color: Color, count: int) -> void:
	for i in count:
		var a := dir.angle() + randf_range(-0.95, 0.95)
		_add_fx(pos, Vector2(cos(a), sin(a)) * randf_range(95.0, 285.0) * power,
			randf_range(0.22, 0.55), color, randf_range(2.0, 3.8), "spark")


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
	if other.is_in_group("peg") or other.is_in_group("mill") or other.is_in_group("unit"):
		if now - int(ball.get_meta("combo_ms", -9999)) >= FX_BALL_INTERVAL_MS:
			ball.set_meta("combo_ms", now)
			_combo_hit(ball, ball.position)
			if other.is_in_group("peg"):
				_try_ball_trait(ball, ball.position)
	if now - int(ball.get_meta("fx_ms", -9999)) < FX_BALL_INTERVAL_MS:
		return
	ball.set_meta("fx_ms", now)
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
		_add_shake(SHAKE_MILL)
	elif other.is_in_group("unit"):
		_fx_sparks(ball.position, dir, 0.8, Color("#c3b0ee"), 4)
		_add_fx(ball.position, Vector2.ZERO, 0.16, Color(0.85, 0.78, 1.0, 0.55), 16.0, "pop")
	elif other.is_in_group("peg"):
		_fx_sparks(ball.position, dir, clampf(speed / 700.0, 0.6, 1.35), Color("#eef6ff"), 5)
		_add_fx(ball.position, Vector2.ZERO, 0.15, Color(0.85, 0.93, 1.0, 0.5), 14.0, "pop")
		_add_fx(ball.position, Vector2.ZERO, 0.09, Color("#ffffff"), 6.5, "pop")
		_add_shake(SHAKE_PEG, true)


# 連鎖は 1 球の中だけで数える（盤面の別の球とは混ざらない）。連鎖は入賞倍率に
# そのまま乗るので、1 投 1 球の今は「この球がどれだけ暴れたか」が得点になる。
func _combo_hit(ball: RigidBody2D, pos: Vector2) -> void:
	var prev := int(ball.get_meta("chain", 0))
	# 暴走玉 counts one nail as two links.
	var step := maxi(1, int(_ball_def(ball).get("chain_step", 1)))
	var chain := prev + step
	ball.set_meta("chain", chain)
	if chain > combo_best:
		combo_best = chain
	if prev < 10 and chain >= 10:
		_add_shake(2.2)
		_fx_burst(pos, Color("#ff8a1f"), 12, 1.05, true)
		message = "燃燒！ 連擊 %d" % chain
	if chain % 10 != 0:
		return
	# 連鎖 impulse: 深い連鎖は周りの玉を押し出す。1 投 1 球でも、分裂や
	# 戻り玉が絡めばここで盤面が動く。
	for child in get_children():
		if child == ball or not _is_ball(child):
			continue
		var d: Vector2 = child.position - pos
		var len := d.length()
		if len < 58.0 and len > 1.0:
			(child as RigidBody2D).linear_velocity += d.normalized() * 130.0
			_add_fx(child.position, Vector2.ZERO, 0.22, Color("#9fe8ff"), 11.0, "pop")
	_add_fx(pos, Vector2.ZERO, 0.55, Color("#ffd166"), 30.0, "ring")
	_fx_burst(pos, Color("#ffd166"), 10, 1.2, false)


# 専用玉の特性（データ駆動: RunState.BALLS を見るだけ）。
func _try_ball_trait(ball: RigidBody2D, pos: Vector2) -> void:
	var bd := _ball_def(ball)
	var pc := float(bd.get("peg_yield", 0.0))
	if pc > 0.0 and randf() < pc:
		var now := Time.get_ticks_msec()
		if now - int(ball.get_meta("yield_ms", -9999)) >= 300:
			ball.set_meta("yield_ms", now)
			_award(1)
			_add_fx(pos, Vector2.ZERO, 0.32, Color("#a8e6ff"), 15.0, "ring")


# ===== 盤面構築 =====
func _build_board() -> void:
	_add_static_segment(Vector2(BOARD.position.x, 135), Vector2(BOARD.position.x, 760 + DROP), 9)
	_add_static_segment(Vector2(BOARD.end.x, ARC_CENTER.y), Vector2(BOARD.end.x, 760 + DROP), 9)
	_add_static_segment(Vector2(BOARD.position.x, BOARD.position.y), Vector2(BOARD.end.x, BOARD.position.y), 9)

	# Launcher lane on the far right, outside the playable field.
	_add_rail(Vector2(672, ARC_CENTER.y), Vector2(672, 755 + DROP), FEED_THICKNESS, Vector2.LEFT, FEED_BOUNCE, FEED_FRICTION)
	_add_rail(Vector2(714, ARC_CENTER.y), Vector2(714, 755 + DROP), FEED_THICKNESS, Vector2.RIGHT, FEED_BOUNCE, FEED_FRICTION)
	for radius in ARC_RADII:
		var points := _arc_points(radius)
		var outward_sign := 1.0 if is_equal_approx(radius, float(ARC_RADII[1])) else -1.0
		for i in range(1, points.size()):
			var mid := (points[i - 1] + points[i]) * 0.5
			var radial := ((mid - ARC_CENTER).normalized()) * outward_sign
			_add_rail(points[i - 1], points[i], FEED_THICKNESS, radial, FEED_BOUNCE, FEED_FRICTION)
	var chute := _chute_rails()
	var to_channel := (chute[2] - chute[0]).normalized()
	_add_rail(chute[0], chute[1], FEED_THICKNESS, -to_channel, FEED_BOUNCE, FEED_FRICTION)
	_add_rail(chute[2], chute[3], FEED_THICKNESS, to_channel, FEED_BOUNCE, FEED_FRICTION)
	_add_rail(chute[3], chute[3] + (chute[3] - chute[2]).normalized() * 8.0,
			FEED_THICKNESS, to_channel, FEED_BOUNCE, FEED_FRICTION)

	_add_center_unit()
	for p in windmills:
		_add_windmill(p)

	# Peg field, with deliberate gaps around the fittings.
	var candidates: Array[Vector2] = []
	for row in range(PEG_ROWS):
		var y := PEG_TOP + row * PEG_ROW_GAP
		var offset := 0.0 if row % 2 == 0 else PEG_COL_GAP * 0.5
		for col in range(PEG_COL_SKIP, PEG_COLS):
			var x := PEG_LEFT + col * PEG_COL_GAP + offset
			var p := Vector2(x, y)
			if x > 98.0 and x < 622.0 and _peg_slot_free(p):
				candidates.append(p)
	for p in candidates:
		pegs.append(p)
		_add_circle_obstacle(p, 5.5)

	# アウト. It stops the ball well above the control deck, so a miss resolves
	# almost immediately instead of falling behind the panel.
	var drain := Area2D.new()
	drain.position = Vector2(360, DEAD_Y + 20.0)
	drain.collision_mask = (1 << (LAYER_WORLD - 1)) | (1 << (LAYER_BOARD_BALL - 1)) | (1 << (LAYER_GUIDE_BALL - 1))
	var drain_shape := CollisionShape2D.new()
	var rect := RectangleShape2D.new()
	rect.size = Vector2(600, 40)
	drain_shape.shape = rect
	drain.add_child(drain_shape)
	drain.body_entered.connect(_on_drain_entered)
	drain.add_to_group("drain")
	add_child(drain)


func _peg_slot_free(p: Vector2) -> bool:
	if p.y > PEG_ROW_LIMIT:
		return false
	if CENTER_UNIT.grow(18).has_point(p):
		return false
	if Rect2(CENTER_UNIT.position.x - 26, CENTER_ROOF_PEAK.y - 34,
			CENTER_UNIT.size.x + 52, CENTER_UNIT.size.y + 40).has_point(p):
		return false
	if not _feed_rail_clear(p):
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
	body.collision_mask = _ball_layers()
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
	body.collision_mask = _ball_layers()
	var mill := Windmill.new()
	mill.position = pos
	mill.radius = 24.0
	mill.spin = 2.0 + randf() * 1.2
	mill.add_to_group("mill_visual")
	add_child(mill)


func _ball_layers() -> int:
	return (1 << (LAYER_WORLD - 1)) | (1 << (LAYER_BOARD_BALL - 1)) | (1 << (LAYER_GUIDE_BALL - 1))


func _arc_points(radius: float) -> Array[Vector2]:
	var points: Array[Vector2] = []
	for step in range(ARC_STEPS + 1):
		var angle := deg_to_rad(-ARC_DEGREES * float(step) / float(ARC_STEPS))
		points.append(ARC_CENTER + Vector2(cos(angle) * radius, sin(angle) * radius))
	return points


func _feed_rail_clear(p: Vector2) -> bool:
	var chute := _chute_rails()
	var curves := [
		[_arc_points(float(ARC_RADII[0])), 24.0],
		[_arc_points(float(ARC_RADII[1])), 24.0],
		[[chute[2], chute[3]], 34.0],
		[[chute[0], chute[1]], 34.0],
		[[Vector2(672.0, ARC_CENTER.y), Vector2(672.0, 755.0 + DROP)], 24.0],
		[[Vector2(714.0, ARC_CENTER.y), Vector2(714.0, 755.0 + DROP)], 24.0],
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


func _chute_rails() -> Array[Vector2]:
	var angle := deg_to_rad(-ARC_DEGREES)
	var tangent := _arc_exit_tangent() * CHUTE_LENGTH
	var outer_start := ARC_CENTER + Vector2(cos(angle), sin(angle)) * float(ARC_RADII[1])
	var inner_start := ARC_CENTER + Vector2(cos(angle), sin(angle)) * float(ARC_RADII[0])
	return [outer_start, outer_start + tangent, inner_start, inner_start + tangent]


func _add_static_segment(a: Vector2, b: Vector2, thickness: float, grp := "") -> void:
	# Solid capsules instead of zero-thickness SegmentShape2D walls: a segment can
	# hand back a degenerate contact normal, which silently kills the ball's
	# velocity, and a square-cut tip gives the ball a ledge to perch on.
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
	body.collision_mask = _ball_layers()
	if grp != "":
		body.add_to_group(grp)
	add_child(body)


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
	body.collision_mask = _ball_layers()
	add_child(body)


func _add_circle_obstacle(pos: Vector2, radius: float) -> void:
	var body := StaticBody2D.new()
	body.position = pos
	body.add_to_group("peg")
	var material := PhysicsMaterial.new()
	material.bounce = PEG_BOUNCE
	material.friction = 0.05
	body.physics_material_override = material
	var collision := CollisionShape2D.new()
	var circle := CircleShape2D.new()
	circle.radius = radius
	collision.shape = circle
	body.add_child(collision)
	add_child(body)
	body.collision_mask = _ball_layers()


# ===== 入賞口（ラウンドごとに作り直す） =====
# 下段は 10 等分の固定マス。すべて同じ大きさで、抽選した倍率マス以外は
# ×1 / ×0.75 / ×0.5 / ×0 のどれか（×0 はアウト）。
const CELL_LEFT := 55.0
const CELL_RIGHT := 665.0


func _clear_slots() -> void:
	for child in get_children():
		if child.is_in_group("slot"):
			child.queue_free()
	slot_rects.clear()
	cells.clear()
	slot_mult = 0


func cell_width() -> float:
	return (CELL_RIGHT - CELL_LEFT) / float(RunState.CELLS)


func _cell_rect(i: int) -> Rect2:
	var w := cell_width()
	return Rect2(CELL_LEFT + float(i) * w + 2.0, SLOT_ROW_Y + 2.0, w - 4.0, SLOT_H - 4.0)


func _small_mult() -> float:
	var total := 0.0
	for w in RunState.SMALL_WEIGHTS:
		total += float(w)
	var roll := randf() * total
	for i in RunState.SMALL_WEIGHTS.size():
		roll -= float(RunState.SMALL_WEIGHTS[i])
		if roll <= 0.0:
			return float(RunState.SMALL_MULTS[i])
	return float(RunState.SMALL_MULTS[0])


func _build_slots(k: int, mult: int) -> void:
	_clear_slots()
	slot_mult = mult
	k = clampi(k, 1, RunState.CELLS)
	var w := cell_width()
	# 倍率マスは「両端の 2 マスを除いた内側 8 マス」に等間隔で置く。
	# 両端のマスは玉が壁沿いに落ちてくる実測ホットレーン（全体の 4 割前後）なので、
	# そこに倍率を置くと台が 150% 近い出玉になってしまう。実機のアウト口と同じ扱い。
	var inner_lo := 1
	var inner_hi := RunState.CELLS - 2
	var span := inner_hi - inner_lo + 1
	var mult_at: Array = []
	if k == 1:
		mult_at.append(randi_range(inner_lo + 1, inner_hi - 1))
	else:
		for i in k:
			var pos := inner_lo + int(floor((float(i) + 0.5) * float(span) / float(k)))
			pos = clampi(pos, inner_lo, inner_hi)
			while mult_at.has(pos):
				pos = pos + 1 if pos < inner_hi else inner_lo
			mult_at.append(pos)
	for i in RunState.CELLS:
		var is_m := mult_at.has(i)
		var m: float = float(mult) if is_m else _small_mult()
		var rect := _cell_rect(i)
		cells.append({"i": i, "mult": m, "is_mult": is_m, "rect": rect})
		if is_m:
			slot_rects.append(rect)
		var xl := CELL_LEFT + float(i) * w
		var xr := xl + w
		var cx := xl + w * 0.5
		cells[cells.size() - 1]["win"] = w
		# 床
		_add_static_segment(Vector2(xl, SLOT_ROW_Y + SLOT_H), Vector2(xr, SLOT_ROW_Y + SLOT_H), 9, "slot")
		# 仕切り（両端の壁は盤面の壁が兼ねる）
		if i == 0:
			_add_static_segment(Vector2(xl + 2, SLOT_ROW_Y - 4), Vector2(xl + 2, SLOT_ROW_Y + SLOT_H), 7, "slot")
		_add_static_segment(Vector2(xr - 2, SLOT_ROW_Y - 4), Vector2(xr - 2, SLOT_ROW_Y + SLOT_H), 7, "slot")
		# 仕切りの頭は尖らせる（玉が仕切りの上で座り込むのを防ぐ）
		var apex := Vector2(xr - 2, SLOT_ROW_Y - 18.0)
		_add_static_segment(apex, Vector2(xr - 2 - 9.0, SLOT_ROW_Y - 2.0), 5, "slot")
		_add_static_segment(apex, Vector2(xr - 2 + 9.0, SLOT_ROW_Y - 2.0), 5, "slot")
		var area := Area2D.new()
		var sense := maxf(w - 2.0 * BALL_SCENE_RADIUS - 2.0, 6.0)
		area.position = Vector2(cx, SLOT_ROW_Y + SLOT_H * 0.5)
		area.add_to_group("slot")
		area.collision_mask = _ball_layers()
		var collision := CollisionShape2D.new()
		var shape := RectangleShape2D.new()
		shape.size = Vector2(sense, SLOT_H - 6)
		collision.shape = shape
		area.add_child(collision)
		area.body_entered.connect(_on_slot_entered.bind(i))
		add_child(area)
	queue_redraw()


func _on_slot_entered(body: Node2D, idx: int) -> void:
	if not _is_ball(body):
		return
	if body.has_meta("scored"):
		return
	if game_state != "live" or not round_open:
		return
	body.set_meta("scored", true)
	var chain := int(body.get_meta("chain", 0))
	var at := body.position
	var m := 0.0
	if idx >= 0 and idx < cells.size():
		m = float(cells[idx]["mult"])
	land_x = at.x
	flight_t = float(body.get_meta("air_t", 0.0))
	resolve_at = at
	hit_mult = m
	body.queue_free()
	if m <= 0.0:
		_add_fx(at, Vector2.ZERO, 0.35, Color("#5d738a"), 18.0, "pop")
		_resolve_round(false, 0)
		return
	_fx_burst(at, _mult_color(int(round(maxf(m, 2.0)))), 22, 1.4)
	_add_fx(at, Vector2.ZERO, 0.5, Color("#ffe19a"), 46.0, "ring")
	_resolve_round(true, chain)


func _on_drain_entered(body: Node2D) -> void:
	if not _is_ball(body):
		return
	if body.has_meta("scored"):
		return
	body.set_meta("scored", true)
	var at := body.position
	land_x = at.x
	flight_t = float(body.get_meta("air_t", 0.0))
	resolve_at = at
	hit_mult = 0.0
	body.queue_free()
	_add_fx(at, Vector2.ZERO, 0.35, Color("#5d738a"), 18.0, "pop")
	_resolve_round(false, 0)


func _clear_balls() -> void:
	for child in get_children():
		if _is_ball(child):
			child.queue_free()
	active_balls = 0


func _clear_board() -> void:
	for child in get_children():
		if child == fx_layer:
			continue
		if child is StaticBody2D or child is Area2D or child.is_in_group("mill_visual"):
			child.queue_free()
	pegs.clear()
	slot_rects.clear()


# ===== 描画 =====
const UI_FONT_PATH := "res://assets/ui_font.otf"
var ui_font: Font = null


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
	# Bleed: 画面揺れ offsets the camera by up to ~6 px.
	draw_rect(Rect2(-24, -24, 768, 1328), Color("#10141d"), true)
	draw_rect(Rect2(Vector2.ZERO, VIEW), Color("#10141d"), true)
	draw_rect(Rect2(16, 35, 692, 1233), Color("#242c3b"), true)
	draw_rect(BOARD, Color("#111b2a"), true)
	draw_line(Vector2(55, 135), Vector2(55, 760 + DROP), Color("#6d8299"), 4)
	draw_line(Vector2(665, ARC_CENTER.y), Vector2(665, 760 + DROP), Color("#6d8299"), 4)
	draw_line(Vector2(55, 75), Vector2(665, 75), Color("#6d8299"), 4)
	for x in range(85, 660, 40):
		draw_line(Vector2(x, 90), Vector2(x, 800 + DROP), Color(1, 1, 1, 0.035), 1)
	# アウト area below the slot row.
	draw_rect(Rect2(55, SLOT_ROW_Y + SLOT_H, 610, 1132 - SLOT_ROW_Y - SLOT_H),
		Color(0.035, 0.055, 0.085, 0.85), true)
	# アウトへ流れる戻りレール（飾り）
	for i in 2:
		var yy := SLOT_ROW_Y + SLOT_H + 26.0 + float(i) * 34.0
		var xx := 90.0
		while xx < 620.0:
			draw_line(Vector2(xx, yy), Vector2(xx + 26.0, yy + 12.0), Color(0.35, 0.45, 0.58, 0.10), 2)
			draw_line(Vector2(xx + 26.0, yy + 12.0), Vector2(xx + 52.0, yy), Color(0.35, 0.45, 0.58, 0.10), 2)
			xx += 52.0
	draw_line(Vector2(55, SLOT_ROW_Y + SLOT_H), Vector2(665, SLOT_ROW_Y + SLOT_H),
		Color(0.35, 0.45, 0.58, 0.5), 2)
	for p in pegs:
		draw_circle(p, 6.5, Color("#a9b8c8"))
		draw_circle(p + Vector2(-2, -2), 2.5, Color("#f4f7fb"))
	_draw_center_unit(font)
	_draw_slots(font)
	draw_line(Vector2(672, 755 + DROP), Vector2(672, ARC_CENTER.y), run.level_def()["accent"], 5)
	draw_line(Vector2(714, 755 + DROP), Vector2(714, ARC_CENTER.y), run.level_def()["accent"], 5)
	for radius in ARC_RADII:
		var points := _arc_points(radius)
		for i in range(1, points.size()):
			draw_line(points[i - 1], points[i], run.level_def()["accent"], 5)
	var chute := _chute_rails()
	draw_line(chute[0], chute[1], run.level_def()["accent"], 5)
	draw_line(chute[2], chute[3], run.level_def()["accent"], 5)
	draw_line(chute[3], chute[3] + (chute[3] - chute[2]).normalized() * 8.0, run.level_def()["accent"], 5)
	draw_circle(LAUNCH_POS, BALL_SCENE_RADIUS + 2.0, Color("#d7e0e8"))
	draw_circle(LAUNCH_POS + Vector2(-5, -5), 5, Color.WHITE)
	_draw_hud(font)
	_draw_deck(font)
	if game_state == "select":
		_draw_select(font)
	elif game_state == "draw":
		_draw_reel(font)
	elif game_state == "resolve":
		_draw_result(font)
	elif game_state == "levelup":
		_draw_levelup(font)
	elif game_state == "over" or game_state == "clear":
		_draw_over(font, game_state == "clear")


# 關卡達成 → 下一關的過場。
func _draw_levelup(font: Font) -> void:
	var box := Rect2(120, 470, 480, 220)
	draw_rect(box.grow(10), Color(0.02, 0.03, 0.06, 0.72), true)
	draw_rect(box, Color("#141c28"), true)
	var acc: Color = run.level_def()["accent"]
	draw_rect(box, acc, false, 2)
	_ctext(font, box.position.y + 52, "關 卡 達 成 ！", 30, Color("#ffe19a"))
	var prev := String(RunState.LEVELS[run.level - 1]["name"])
	_ctext(font, box.position.y + 88, prev, 14, Color("#c3d2e0"))
	_ctext(font, box.position.y + 130, "進入 %s" % String(run.level_def()["name"]), 20, acc)
	_ctext(font, box.position.y + 168, "結餘 %d　帶進 +%d → 起始 %d" % [held_balls, carry_in,
		run.level_start() + carry_in], 13, Color("#9fb6cc"))
	_ctext(font, box.position.y + 196, "新目標 %d　配當 %d%%　過關率約 %d%%" % [goal_tray,
		int(round(run.payout() * 100.0)), int(run.level_def()["goal_pct"])], 12,
		Color(acc.r, acc.g, acc.b, 0.85))


func _draw_center_unit(font: Font) -> void:
	var unit := CENTER_UNIT
	draw_rect(Rect2(unit.position, unit.size), Color("#1d2634"), true)
	draw_rect(Rect2(unit.position, unit.size), Color("#39485b"), false, 2)
	draw_line(unit.position, CENTER_ROOF_PEAK, Color("#39485b"), 7)
	draw_line(CENTER_ROOF_PEAK, Vector2(unit.end.x, unit.position.y), Color("#39485b"), 7)
	var screen := unit.grow(-16)
	draw_rect(screen, Color("#0b1420"), true)
	if lcd_tex != null:
		var idx := int(lcd_time * LCD_FPS) % LCD_FRAMES
		var src := Rect2(
			Vector2(float(idx % LCD_COLS), float(idx / LCD_COLS)) * LCD_FRAME_SIZE,
			LCD_FRAME_SIZE)
		draw_texture_rect_region(lcd_tex, screen, src)
	if lcd_glow > 0.0:
		var glow := clampf(lcd_glow, 0.0, 1.0) * (0.55 + 0.45 * sin(Time.get_ticks_msec() / 110.0))
		draw_rect(screen, Color(1.0, 0.85, 0.35, glow), true)
		draw_rect(screen, Color(1.0, 0.85, 0.35, glow * 0.8), false, 1.5)
		draw_rect(screen.grow(3), Color(1.0, 0.85, 0.35, glow * 0.4), false, 1.0)
	else:
		draw_rect(screen, Color("#2a3a4e"), false, 1.5)


func _mult_color(m: int) -> Color:
	# ×2 は従来のまま、×4 銅、×6 銀、×8 金、×16 は虹色（時間で色相が回る）。
	match m:
		4:
			return Color("#c8814a")
		6:
			return Color("#c9d6e2")
		8:
			return Color("#ffd166")
		16:
			return Color.from_hsv(fposmod(Time.get_ticks_msec() / 900.0, 1.0), 0.70, 1.0)
		_:
			return Color("#7fd4ff")


func _draw_slots(font: Font) -> void:
	if cells.is_empty():
		# 抽選前: 10 等分のマス目の枠だけ敷いて「ここに 10 マス並ぶ」と分からせる。
		var w := cell_width()
		for i in RunState.CELLS:
			var r := _cell_rect(i)
			draw_rect(r, Color(1, 1, 1, 0.03), true)
			draw_rect(Rect2(r.position, Vector2(r.size.x, 2)), Color(0.35, 0.45, 0.58, 0.30), true)
		_ctext(font, SLOT_ROW_Y + SLOT_H + 20, "抽選後 10 格會標上倍率（空格為 ×1／×0.75／×0.5／×0）",
			11, Color("#43566c"))
		return
	var pulse := 0.7 + 0.3 * sin(Time.get_ticks_msec() / 150.0)
	for c in cells:
		var r: Rect2 = c["rect"]
		var m := float(c["mult"])
		var is_m := bool(c["is_mult"])
		draw_rect(r, Color("#0a1220"), true)
		if is_m:
			var col := _mult_color(int(round(maxf(m, 2.0))))
			if m >= 16.0:
				var tsec := Time.get_ticks_msec() / 900.0
				for g in 3:
					var hc := Color.from_hsv(fposmod(tsec + float(g) * 0.14, 1.0), 0.8, 1.0)
					draw_rect(r.grow(3.0 + float(g) * 4.0), Color(hc.r, hc.g, hc.b, 0.14 - 0.03 * float(g)), false, 3)
				var segs := 6
				for s in segs:
					var sc := Color.from_hsv(fposmod(tsec + float(s) * 0.12, 1.0), 0.8, 1.0)
					var sa := r.position.x + r.size.x * float(s) / float(segs)
					var sb := r.position.x + r.size.x * float(s + 1) / float(segs)
					draw_rect(Rect2(sa, r.position.y, sb - sa + 1.0, 4), sc, true)
				draw_rect(Rect2(r.position.x, r.position.y, 3, r.size.y),
					Color.from_hsv(fposmod(tsec + 0.3, 1.0), 0.8, 1.0), true)
				draw_rect(Rect2(r.end.x - 3, r.position.y, 3, r.size.y),
					Color.from_hsv(fposmod(tsec + 0.6, 1.0), 0.8, 1.0), true)
			else:
				draw_line(r.position, Vector2(r.end.x, r.position.y), Color(col.r, col.g, col.b, pulse), 3)
				draw_rect(r, Color(col.r, col.g, col.b, 0.40), false, 1)
			var tc := col if m < 16.0 else Color.from_hsv(fposmod(Time.get_ticks_msec() / 700.0, 1.0), 0.55, 1.0)
			# 入賞口の幅（口の外はアウト穴）
			var win_w: float = float(c.get("win", r.size.x))
			if win_w < r.size.x - 0.5:
				var mouth := Rect2(r.get_center().x - win_w * 0.5, r.position.y + 6.0,
					win_w, r.size.y - 14.0)
				draw_rect(mouth, Color(col.r, col.g, col.b, 0.10), true)
				draw_rect(mouth, Color(col.r, col.g, col.b, 0.55), false, 1)
				# 口の外側は奈落（アウト）
				draw_rect(Rect2(r.position.x + 2, r.end.y - 8.0, mouth.position.x - r.position.x - 3, 6.0),
					Color(0, 0, 0, 0.45), true)
				draw_rect(Rect2(mouth.end.x + 1, r.end.y - 8.0, r.end.x - mouth.end.x - 3, 6.0),
					Color(0, 0, 0, 0.45), true)
			_ctext_at(font, r.get_center().x, r.get_center().y + 10.0, "×%s" % _fmt_mult(m), 24, tc)
			_ctext_at(font, r.get_center().x, r.end.y - 9.0, "%d" % int(round(float(stake) * m * run.payout())), 10,
				Color(col.r, col.g, col.b, 0.75))
		else:
			# 空きマス: ×1 / ×0.75 / ×0.5 / ×0
			var lc := Color("#8fa6bd")
			var label := "×%s" % _fmt_mult(m)
			if m <= 0.0:
				lc = Color("#5a6d80")
				label = "×0"
			elif m < 1.0:
				lc = Color("#7f9ec0")
			else:
				lc = Color("#9fb6cc")
			draw_rect(Rect2(r.position, Vector2(r.size.x, 2)), Color(lc.r, lc.g, lc.b, 0.45), true)
			draw_rect(r, Color(lc.r, lc.g, lc.b, 0.18), false, 1)
			_ctext_at(font, r.get_center().x, r.get_center().y + 9.0, label, 18, lc)


func _draw_hud(font: Font) -> void:
	if game_state == "select" or game_state == "over" or game_state == "clear":
		return
	draw_string(font, Vector2(48, 27), "PACHINKO ROGUELIKE  /  v1.3 STAGE-RUN",
		HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color("#dce7f2"))
	draw_string(font, Vector2(492, 27), "%s　第 %d 投　目標 %d" % [
		String(RunState.LEVELS[run.level]["name"]).replace("　", "・"), round_no, goal_tray],
		HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color("#7d93a8"))
	# 目標までの進捗バー（ここに届けばクリア）
	var goal_f := clampf(float(held_balls) / float(goal_tray), 0.0, 1.0)
	var gbar := Rect2(48, 32, 624, 6)
	draw_rect(gbar, Color(1, 1, 1, 0.08), true)
	if goal_f > 0.0:
		draw_rect(Rect2(gbar.position, Vector2(gbar.size.x * goal_f, gbar.size.y)),
			Color("#8ee6c8") if goal_f >= 1.0 else Color("#ffd166"), true)
	# 開局の持玉（300/400 = 75%）に印を付けて「あとどれだけ」を見せる
	var start_x := gbar.position.x + gbar.size.x * clampf(float(run.level_start())
		/ float(goal_tray), 0.0, 1.0)
	draw_line(Vector2(start_x, gbar.position.y - 2.0), Vector2(start_x, gbar.end.y + 2.0),
		Color(1, 1, 1, 0.45), 1.0)
	draw_string(font, Vector2(50, 64), "籌碼 %04d" % held_balls, HORIZONTAL_ALIGNMENT_LEFT, -1, 24, Color("#ffffff"))
	draw_string(font, Vector2(214, 64), "下注 %03d" % stake, HORIZONTAL_ALIGNMENT_LEFT, -1, 18,
		Color("#ffe19a") if stake > 0 else Color("#7d93a8"))
	if drawn_mult > 0:
		var mc := _mult_color(drawn_mult)
		draw_string(font, Vector2(330, 66), "×%d" % drawn_mult, HORIZONTAL_ALIGNMENT_LEFT, -1, 24, mc)
		draw_string(font, Vector2(390, 64), "%d 格" % slot_rects.size(), HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color("#9fb6cc"))
	_draw_chips(font)
	_draw_combo_badge(font)
	if message != "":
		draw_rect(Rect2(100, 1060, 520, 24), Color(0, 0, 0, 0.45), true)
		draw_string(font, Vector2(110, 1077), message, HORIZONTAL_ALIGNMENT_CENTER, 500, 13, Color("#ffe19a"))


# 右上角連擊徽章: 連擊越多字越大、越艷，10 連開始冒火。
func _draw_combo_badge(font: Font) -> void:
	if combo < 2:
		return
	var t := Time.get_ticks_msec() / 1000.0
	var grow := clampf(float(combo) / 30.0, 0.0, 1.0)
	var sz := int(round(22.0 + 32.0 * grow))
	var cx := 552.0
	var cy := 152.0
	var hot := combo >= 10
	var col := Color("#ffe9b0")
	if combo >= 10:
		col = Color("#ff8a1f")
	if combo >= 25:
		col = Color("#ff3b30")
	var pulse := 0.72 + 0.28 * sin(t * 9.0)
	draw_circle(Vector2(cx, cy - float(sz) * 0.30), float(sz) * 0.95 + 8.0 * sin(t * 5.0),
		Color(col.r, col.g, col.b, 0.10 + 0.14 * grow * pulse))
	if hot:
		# 火舌: 由徽章底部往上竄，越熱越高越粗。
		for k in 3:
			var spread := float(sz) * (0.95 + 0.25 * float(k))
			draw_circle(Vector2(cx, cy + float(sz) * 0.10), spread,
				Color(1.0, 0.34, 0.05, 0.10 + 0.05 * pulse + 0.05 * float(k)))
		for i in 11:
			var ph := t * 7.0 + float(i) * 0.77
			var fx := cx + sin(ph * 0.83) * float(sz) * 0.72
			var base_y := cy + float(sz) * 0.34
			var fy := base_y - fmod(t * 62.0 + float(i) * 13.0, float(sz) * 1.15)
			var r := (5.0 + 10.0 * grow) * (0.5 + 0.5 * sin(ph * 1.7))
			var h := 0.34 + 0.10 * float(i % 3)
			draw_circle(Vector2(fx, fy), maxf(r, 1.0), Color(1.0, h, 0.06, 0.62))
			draw_circle(Vector2(fx, fy), maxf(r * 0.45, 1.0), Color(1.0, 0.88, 0.42, 0.55))
		draw_circle(Vector2(cx, cy + float(sz) * 0.24), float(sz) * 0.72,
			Color(1.0, 0.46, 0.08, 0.20))
	var label := "連擊 %d" % combo
	var tw := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, sz).x
	var pos := Vector2(cx - tw * 0.5, cy)
	draw_string(font, pos + Vector2(2, 2), label, HORIZONTAL_ALIGNMENT_LEFT, -1, sz,
		Color(0, 0, 0, 0.55))
	draw_string(font, pos, label, HORIZONTAL_ALIGNMENT_LEFT, -1, sz, col)
	_ctext_at(font, cx, cy + float(sz) * 0.78, "×%.2f" % run.combo_mult(combo),
		maxi(11, int(float(sz) * 0.34)), Color(1.0, 0.86, 0.55, 0.9))


func _draw_chips(font: Font) -> void:
	var items: Array = []
	var cn := String(run.char_def()["name"])
	items.append({"t": cn.substr(cn.find("・") + 1), "c": Color(run.char_def()["color"])})
	items.append({"t": String(run.ball_def()["name"]), "c": Color("#8ee6c8")})
	var x := 64.0
	for it in items:
		var label := String(it["t"])
		var w := clampf(16.0 + 9.0 * float(label.length()), 56.0, 130.0)
		var c: Color = it["c"]
		draw_rect(Rect2(x, 82, w, 16), Color(0.05, 0.07, 0.11, 0.9), true)
		draw_rect(Rect2(x, 82, w, 16), Color(c.r, c.g, c.b, 0.52), false, 1)
		draw_string(font, Vector2(x + 5, 94), label, HORIZONTAL_ALIGNMENT_LEFT, w - 8, 9, c.lightened(0.4))
		x += w + 6.0
	# 彈倉: 拉把左邊一整排，最右邊是下一顆要打的珠，往左依序排隊。
	var n := ammo.size()
	if n > 0:
		var spacing := 30.0
		var right_x := 640.0
		var row_y := 1116.0
		var rad := 13.0
		# 托盤
		var tray_w := spacing * float(n - 1) + rad * 2.0 + 12.0
		draw_rect(Rect2(right_x - tray_w + rad + 2.0, row_y - rad - 6.0, tray_w, rad * 2.0 + 12.0),
			Color(0.04, 0.06, 0.09, 0.72), true)
		draw_rect(Rect2(right_x - tray_w + rad + 2.0, row_y - rad - 6.0, tray_w, rad * 2.0 + 12.0),
			Color(0.36, 0.48, 0.60, 0.55), false, 1)
		for i in n:
			var bid := String(ammo[(ammo_at + i) % n])
			var bc: Color = RunState.BALLS.get(bid, RunState.BALLS["standard"])["color"]
			var special := bid != "standard"
			var cx := right_x - float(i) * spacing
			if i == 0:
				# 下一顆: 光環 + 上方箭頭
				draw_circle(Vector2(cx, row_y), rad + 7.0, Color(bc.r, bc.g, bc.b, 0.16))
				draw_arc(Vector2(cx, row_y), rad + 4.0, 0, TAU, 28,
					Color(1.0, 0.88, 0.45, 0.65 + 0.25 * sin(Time.get_ticks_msec() / 180.0)), 2)
				draw_circle(Vector2(cx, row_y), rad, Color(bc.r, bc.g, bc.b, 0.99))
				draw_circle(Vector2(cx - rad * 0.35, row_y - rad * 0.35), rad * 0.32, Color(1, 1, 1, 0.9))
				var ay := row_y - rad - 9.0
				draw_colored_polygon(PackedVector2Array([
					Vector2(cx, ay + 6.0), Vector2(cx - 6.0, ay), Vector2(cx + 6.0, ay)]),
					Color(1.0, 0.88, 0.45, 0.9))
			else:
				draw_circle(Vector2(cx, row_y), rad, Color(bc.r, bc.g, bc.b, 0.62 if special else 0.34))
				draw_circle(Vector2(cx, row_y), rad, Color(bc.r, bc.g, bc.b, 0.55 if special else 0.28), false, 1.5)
				draw_circle(Vector2(cx - rad * 0.35, row_y - rad * 0.35), rad * 0.28, Color(1, 1, 1, 0.55))
		draw_string(font, Vector2(right_x - tray_w - 106.0, row_y + 4.0),
			"彈倉 %d 顆（專用 %d）" % [n, RunState.SPECIAL_COUNT],
			HORIZONTAL_ALIGNMENT_RIGHT, 100, 10, Color(0.66, 0.78, 0.90, 0.9))


func _draw_deck(font: Font) -> void:
	if game_state == "select" or game_state == "over" or game_state == "clear":
		return
	# 右の玉レーン脇に拉把（レバー）を縦置き。デッキはその分だけ左に縮める。
	_draw_lever(font)
	draw_rect(Rect2(26, 1140, 628, 128), Color("#151d29"), true)
	draw_rect(Rect2(26, 1140, 628, 128), Color("#2f4256"), false, 1)
	# --- row A: 投注 / 抽選・停止・発射 ---
	draw_string(font, Vector2(46, 1174), "下注", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color("#9fb6cc"))
	draw_string(font, Vector2(92, 1178), "%d" % bet, HORIZONTAL_ALIGNMENT_LEFT, -1, 22, Color("#ffffff"))
	if free_round and stake > 0:
		draw_string(font, Vector2(150, 1174), "免費投", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color("#8ee6c8"))
	_button(font, BTN_MINUS, "−", game_state == "bet")
	_button(font, BTN_PLUS, "跟" if game_state == "add" else "+", game_state == "bet" or (game_state == "add" and held_balls >= maxi(1, stake)))
	var main_label := "開始抽選"
	var main_on := game_state == "bet"
	if game_state == "add":
		main_label = "發射  (%d%%)" % int(round(power * 100.0))
		main_on = true
	elif game_state == "draw":
		main_label = "停止！" if not reel_locking else "…"
		main_on = not reel_locking
	elif game_state == "live" or game_state == "resolve":
		main_label = "…"
		main_on = false
	_button_wide(font, BTN_MAIN, main_label, main_on)
	# --- row B: 力道ゲージ + 状態 ---
	draw_string(font, Vector2(46, 1206), "力道 %d%%" % int(round(power * 100.0)),
		HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color("#c3d2e0"))
	draw_rect(GAUGE_BAR, Color("#39485b"), true)
	var gp := clampf((power - POWER_LO) / (POWER_HI - POWER_LO), 0.0, 1.0)
	draw_rect(Rect2(GAUGE_BAR.position, Vector2(GAUGE_BAR.size.x * gp, GAUGE_BAR.size.y)),
		Color("#e6a83d"), true)
	# 狙い目: 実測で入賞口の真上に落ちる帯。ここに合わせるのが基本。
	var aim_a := GAUGE_BAR.position.x + GAUGE_BAR.size.x * clampf((AIM_LO - POWER_LO) / (POWER_HI - POWER_LO), 0.0, 1.0)
	var aim_b := GAUGE_BAR.position.x + GAUGE_BAR.size.x * clampf((AIM_HI - POWER_LO) / (POWER_HI - POWER_LO), 0.0, 1.0)
	draw_rect(Rect2(aim_a, GAUGE_BAR.position.y, aim_b - aim_a, GAUGE_BAR.size.y),
		Color(0.55, 0.9, 0.6, 0.35), true)
	draw_line(Vector2(aim_a, GAUGE_BAR.position.y - 4), Vector2(aim_a, GAUGE_BAR.end.y + 4), Color("#7ee29a"), 1)
	draw_line(Vector2(aim_b, GAUGE_BAR.position.y - 4), Vector2(aim_b, GAUGE_BAR.end.y + 4), Color("#7ee29a"), 1)
	# 弧を越えられない下限。
	var need := clampf((ARC_CLEAR_POWER - POWER_LO) / (POWER_HI - POWER_LO), 0.0, 1.0)
	draw_line(Vector2(GAUGE_BAR.position.x + GAUGE_BAR.size.x * need, GAUGE_BAR.position.y - 3),
		Vector2(GAUGE_BAR.position.x + GAUGE_BAR.size.x * need, GAUGE_BAR.end.y + 3),
		Color("#ff8a5c"), 2)
	draw_string(font, Vector2(46, 1250), "綠帶＝好球帶／配當 %d%%／比這更弱鋼珠會滑回（賭注也退回）" % int(round(run.payout() * 100.0)),
		HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color("#7ee29a"))
	draw_string(font, Vector2(432, 1206), "格 %d  /  倍率 ×%d" % [slot_rects.size(), drawn_mult],
		HORIZONTAL_ALIGNMENT_LEFT, -1, 12, _mult_color(drawn_mult))
	draw_string(font, Vector2(432, 1230), "最高 %d" % best_pay, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color("#ffd166"))
	draw_string(font, Vector2(432, 1254), "命中 %d  /  落球 %d" % [slot_hits, misses],
		HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color("#7d93a8"))


# 右レーン脇の縦拉把。引いた量＝チャージ量をトラックの塗りで見せる。
func _draw_lever(font: Font) -> void:
	var ky := LEVER_REST_Y + lever_vis * LEVER_TRAVEL
	var top := LEVER_TRACK_TOP
	var bot := LEVER_REST_Y + LEVER_TRAVEL + 28.0
	_ctext_at(font, LEVER_X, top - 10.0, "拉把", 12, Color("#9fb6cc"))
	# 台座
	draw_rect(Rect2(LEVER_X - 17, top - 2, 34, bot - top + 6), Color("#101925"), true)
	draw_rect(Rect2(LEVER_X - 17, top - 2, 34, bot - top + 6), Color("#31445a"), false, 1)
	# レール
	draw_rect(Rect2(LEVER_X - 9, top, 18, bot - top), Color("#1b2430"), true)
	draw_rect(Rect2(LEVER_X - 9, top, 18, bot - top), Color("#3b4d63"), false, 1)
	# パワー帯（ゲージと同じ狙い目を縦にも表示）
	var span := bot - top
	var ya := top + span * (1.0 - clampf((AIM_HI - POWER_LO) / (POWER_HI - POWER_LO), 0.0, 1.0))
	var yb := top + span * (1.0 - clampf((AIM_LO - POWER_LO) / (POWER_HI - POWER_LO), 0.0, 1.0))
	draw_rect(Rect2(LEVER_X - 9, ya, 18, yb - ya), Color(0.55, 0.9, 0.6, 0.30), true)
	draw_line(Vector2(LEVER_X - 9, ya), Vector2(LEVER_X + 9, ya), Color(0.49, 0.89, 0.60, 0.7), 1)
	draw_line(Vector2(LEVER_X - 9, yb), Vector2(LEVER_X + 9, yb), Color(0.49, 0.89, 0.60, 0.7), 1)
	# チャージ（下から引いた分だけ伸びる）
	var ch := clampf(lever_vis, 0.0, 1.0)
	if ch > 0.002:
		var h := (bot - top) * ch
		draw_rect(Rect2(LEVER_X - 7, bot - h, 14, h), Color("#e6a83d"), true)
	# スプリング（ノブとトラック上端をつなぐ）
	var prev := Vector2(LEVER_X, top + 4.0)
	var segs := 8
	for i in range(1, segs + 1):
		var ty := lerpf(top + 4.0, ky - LEVER_KNOB_R - 2.0, float(i) / float(segs))
		var px := LEVER_X + (6.5 if i % 2 == 0 else -6.5)
		var pt := Vector2(px, ty)
		draw_line(prev, pt, Color("#8fb4d8"), 2)
		prev = pt
	draw_line(prev, Vector2(LEVER_X, ky - LEVER_KNOB_R + 2.0), Color("#8fb4d8"), 2)
	# ノブ（大きめ）
	draw_circle(Vector2(LEVER_X, ky), LEVER_KNOB_R + 3.0, Color("#0b121b"))
	draw_circle(Vector2(LEVER_X, ky), LEVER_KNOB_R, Color("#cfdae4"))
	draw_circle(Vector2(LEVER_X, ky), LEVER_KNOB_R - 3.0, Color("#e8f1f8"))
	draw_circle(Vector2(LEVER_X - 7, ky - 7), 6, Color(1, 1, 1, 0.9))
	draw_arc(Vector2(LEVER_X, ky), LEVER_KNOB_R + 7.0, 0, TAU, 28,
		Color(1.0, 0.85, 0.35, 0.30 + 0.45 * ch), 2)
	# 縦書きの「拉下放開」（右端で切れないよう回転して描く）
	draw_set_transform(Vector2(LEVER_X - 16.0, 1244.0), -PI * 0.5, Vector2.ONE)
	_ctext_at(font, 0.0, 0.0, "拉下放開", 9, Color("#63798f"))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _button(font: Font, r: Rect2, label: String, enabled: bool) -> void:
	var base := Color("#2c3b4f") if enabled else Color("#1c2531")
	draw_rect(r, base, true)
	draw_rect(r, Color("#4c6076") if enabled else Color("#2b3646"), false, 1)
	draw_string(font, Vector2(r.position.x, r.position.y + 23), label, HORIZONTAL_ALIGNMENT_CENTER,
		r.size.x, 18, Color("#e8f0f8") if enabled else Color("#5d738a"))


func _button_wide(font: Font, r: Rect2, label: String, enabled: bool) -> void:
	var base := Color("#7a5220") if enabled else Color("#1c2531")
	draw_rect(r, base, true)
	draw_rect(r, Color("#e6a83d") if enabled else Color("#2b3646"), false, 1)
	draw_string(font, Vector2(r.position.x, r.position.y + 23), label, HORIZONTAL_ALIGNMENT_CENTER,
		r.size.x, 16, Color("#ffe9c2") if enabled else Color("#5d738a"))


func _draw_reel(font: Font) -> void:
	var box := Rect2(190, 356, 340, 204)
	draw_rect(box.grow(12), Color(0.02, 0.03, 0.06, 0.72), true)
	draw_rect(box, Color("#141c28"), true)
	var frame_col := Color("#ffd166") if drawn_mult == 0 else _mult_color(drawn_mult)
	draw_rect(box, frame_col, false, 2)
	_ctext(font, box.position.y + 24, "抽　選", 14, Color("#9fb6cc"))
	# 3 段のリール。端数ぶんを縦にずらして「回っている」ことを見せる。
	var row_h := 44.0
	var win_top := box.position.y + 40.0
	var win_h := 112.0
	var cy := win_top + win_h * 0.5
	var n := RunState.MULTS.size()
	var base := int(floor(reel_pos))
	var frac: float = reel_pos - floor(reel_pos)
	# 止まった瞬間のフラッシュ。文字より先に描いて、出目を隠さないようにする。
	if drawn_mult != 0:
		var fk := clampf(1.0 - draw_t / 0.28, 0.0, 1.0)
		if fk > 0.0:
			var fcol := _mult_color(drawn_mult)
			draw_rect(Rect2(box.position.x + 10, cy - 34, box.size.x - 20, 68),
				Color(fcol.r, fcol.g, fcol.b, 0.30 * fk), true)
	for k in range(-1, 2):
		var idx := posmod(base + k, n)
		var m := int(RunState.MULTS[idx])
		var y: float = cy + (float(k) - frac) * row_h
		var dist: float = absf(float(k) - frac)
		if drawn_mult != 0:
			if m != drawn_mult:
				continue
			else:
				dist = 0.0
		var a := clampf(1.1 - dist * 0.9, 0.10, 1.0)
		var c := _mult_color(m)
		if m >= 16:
			c = Color.from_hsv(fposmod(Time.get_ticks_msec() / 700.0, 1.0), 0.62, 1.0)
		var sz := 40 if dist < 0.5 else 21
		if drawn_mult != 0:
			a = 0.85 + 0.15 * sin(Time.get_ticks_msec() / 70.0)
			sz = 46
			c = c.lerp(Color.WHITE, 0.22)   # 止まった出目は少し明るく
		_ctext_at(font, box.get_center().x, y + float(sz) * 0.36, "×%d" % m, sz, Color(c.r, c.g, c.b, a))
	# 上下のフェード（リール窓の縁をぼかす）
	var fade_n := 5
	for i in fade_n:
		var fa := 0.55 * (1.0 - float(i) / float(fade_n))
		var hh := 5.0
		draw_rect(Rect2(box.position.x + 4, win_top + float(i) * hh, box.size.x - 8, hh),
			Color(0.08, 0.11, 0.16, fa), true)
		draw_rect(Rect2(box.position.x + 4, win_top + win_h - float(i + 1) * hh, box.size.x - 8, hh),
			Color(0.08, 0.11, 0.16, fa), true)
	# 中央の指針
	draw_line(Vector2(box.position.x + 12, cy + row_h * 0.5), Vector2(box.end.x - 12, cy + row_h * 0.5),
		Color(frame_col.r, frame_col.g, frame_col.b, 0.30), 1)
	draw_line(Vector2(box.position.x + 12, cy - row_h * 0.5), Vector2(box.end.x - 12, cy - row_h * 0.5),
		Color(frame_col.r, frame_col.g, frame_col.b, 0.30), 1)
	if drawn_mult != 0:
		var col := _mult_color(drawn_mult)
		_ctext(font, box.end.y - 12, "倍率格 %d/10（其餘 ×1・×0.75・×0.5・×0）" % run.slot_count(drawn_mult), 13, col)
	elif not reel_locking:
		_ctext(font, box.end.y - 12, "按一下停止", 12,
			Color(1, 0.88, 0.6, 0.55 + 0.45 * sin(Time.get_ticks_msec() / 220.0)))


func _draw_result(font: Font) -> void:
	var box := Rect2(150, 596, 420, 116)
	draw_rect(box.grow(8), Color(0.02, 0.03, 0.06, 0.6), true)
	draw_rect(box, Color("#141c28"), true)
	var col := Color("#ffd166") if result_hit else Color("#7d93a8")
	draw_rect(box, col, false, 2)
	_ctext(font, box.position.y + 56, last_result, 26 if result_hit else 20, col)
	if result_hit:
		_ctext(font, box.position.y + 88, "籌碼 %d   （下注 %d × 命中格）" % [held_balls, stake],
			12, Color("#c3d2e0"))


func _draw_select(font: Font) -> void:
	draw_rect(Rect2(-24, -24, 768, 1328), Color("#0a0f17"), true)
	draw_rect(Rect2(0, 0, 720, 1280), Color("#0a0f17"), true)
	draw_rect(Rect2(0, 246, 720, 300), Color(0.12, 0.16, 0.24, 0.45), true)
	draw_line(Vector2(150, 246), Vector2(570, 246), Color(0.5, 0.62, 0.75, 0.35), 1)
	
	_ctext(font, 318, "PACHINKO ROGUELIKE", 30, Color("#ffe19a"))
	_ctext(font, 350, "夜市打彈珠玩法  —  下注 → 抽選 → 跟注 → 拉把發射 1 顆（鋼珠會回來）", 13, Color("#9fb6cc"))
	_ctext(font, 386, "選擇角色　（點卡片或按 1・2・3）", 13, Color("#dce7f2"))
	char_rects.clear()
	var w := 196.0
	var gap := 18.0
	var x0 := 360.0 - (w * 3.0 + gap * 2.0) * 0.5
	for i in RunState.CHARS.size():
		var c: Dictionary = RunState.CHARS[i]
		var r := Rect2(x0 + float(i) * (w + gap), 416, w, 238)
		char_rects.append(r)
		var col: Color = c["color"]
		draw_rect(r, Color("#141c28"), true)
		draw_rect(Rect2(r.position, Vector2(r.size.x, 4)), col, true)
		draw_rect(r, Color(col.r, col.g, col.b, 0.42), false, 1)
		draw_string(font, Vector2(r.position.x + 14, r.position.y + 40), String(c["name"]),
			HORIZONTAL_ALIGNMENT_LEFT, w - 62, 16, Color("#ffffff"))
		draw_string(font, Vector2(r.end.x - 34, r.position.y + 40), "[%d]" % (i + 1),
			HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(col.r, col.g, col.b, 0.85))
		draw_rect(Rect2(r.position.x + 14, r.position.y + 50, 46, 17), Color(col.r, col.g, col.b, 0.2), true)
		draw_string(font, Vector2(r.position.x + 16, r.position.y + 63), String(c["tag"]),
			HORIZONTAL_ALIGNMENT_LEFT, 44, 10, col.lightened(0.3))
		draw_multiline_string(font, Vector2(r.position.x + 14, r.position.y + 92), String(c["desc"]),
			HORIZONTAL_ALIGNMENT_LEFT, w - 24, 10, 4, Color("#c3d2e0"))
		draw_string(font, Vector2(r.position.x + 14, r.position.y + 172), "籌碼 %d ／ 目標 %d" % [int(RunState.LEVELS[0]["start"]), int(RunState.LEVELS[0]["goal"])],
			HORIZONTAL_ALIGNMENT_LEFT, w - 28, 13, Color("#ffe19a"))
		var info := ""
		var free_n := int(c["free"])
		var luck := float(c["luck"])
		if free_n > 0:
			info = "免下注 1/%d" % free_n
		elif luck > 1.05:
			info = "抽選上偏 ×%.2f" % sqrt(luck)
		else:
			info = "發射精度 −%d%%" % int(round((1.0 - float(c["jitter"])) * 100.0))
		draw_string(font, Vector2(r.position.x + 14, r.position.y + 196), info,
			HORIZONTAL_ALIGNMENT_LEFT, w - 28, 11, Color("#9fb6cc"))
		var bdef: Dictionary = RunState.BALLS[String(c.get("ball", "standard"))]
		draw_string(font, Vector2(r.position.x + 14, r.position.y + 220), "專用珠 %s" % String(bdef["name"]),
			HORIZONTAL_ALIGNMENT_LEFT, w - 28, 11, Color("#8ee6c8"))
	_ctext(font, 692, "倍率格數：×2 五格、×4 四格、×6 三格、×8 兩格、×16 一格", 12, Color("#63798f"))
	# 關卡一覽（目標籌碼會一關一關往上拉）
	var stage_line := ""
	for i in RunState.LEVELS.size():
		if i > 0:
			stage_line += "  →  "
		stage_line += "%s %d（起 %d）" % [String(RunState.LEVELS[i]["name"]).split("　")[0],
			int(RunState.LEVELS[i]["goal"]), int(RunState.LEVELS[i]["start"])]
	_ctext(font, 714, "五關挑戰（目標／起始籌碼）：%s" % stage_line, 10, Color("#7d93a8"))
	# --- 遊び方（3 ステップ）---
	var steps := [
		["①", "決定下注", "每次 10（− ／ ＋）"],
		["②", "抽選倍率", "×2 / ×4 / ×6 / ×8 / ×16"],
		["③", "拉把發射", "10 格倍率 × 下注"],
	]
	var sy := 742.0
	for i in steps.size():
		var s: Array = steps[i]
		draw_rect(Rect2(70, sy + i * 54.0, 580, 46), Color(1, 1, 1, 0.035), true)
		draw_string(font, Vector2(86, sy + i * 54.0 + 30), String(s[0]), HORIZONTAL_ALIGNMENT_LEFT, -1, 16,
			Color("#ffd166"))
		draw_string(font, Vector2(120, sy + i * 54.0 + 30), String(s[1]), HORIZONTAL_ALIGNMENT_LEFT, -1, 14,
			Color("#e8f0f8"))
		draw_string(font, Vector2(300, sy + i * 54.0 + 30), String(s[2]), HORIZONTAL_ALIGNMENT_LEFT, -1, 12,
			Color("#9fb6cc"))
	_ctext(font, 946, "籌碼到目標就進下一關（掉到 5 以下結束）", 12, Color("#8899aa"))
	_ctext(font, 976, "抽選後還能跟注（賭注變 2 倍）／鋼珠射出後會回到彈倉", 12, Color("#63798f"))


func _draw_over(font: Font, cleared: bool) -> void:
	draw_rect(Rect2(Vector2.ZERO, VIEW), Color(0.03, 0.04, 0.07, 0.97), true)
	draw_rect(Rect2(60, 440, 600, 320), Color(0, 0, 0, 0.55), true)
	draw_rect(Rect2(60, 440, 600, 320), Color("#ffd166") if cleared else Color("#7d93a8"), false, 2)
	if cleared:
		var pulse := 0.72 + 0.28 * sin(Time.get_ticks_msec() / 160.0)
		_ctext(font, 486, "全 部 過 關 ！", 34, Color(1.0, 0.92, 1.0, pulse).lerp(Color("#ffd166"), 0.4))
		_ctext(font, 520, "五關全破　籌碼 %d" % held_balls, 16, Color("#ffe19a"))
	else:
		_ctext(font, 488, "籌碼用盡", 28, Color("#a8b8c8"))
		_ctext(font, 520, "倒在第 %d 關　距離目標 %d 還差 %d" % [run.level + 1, goal_tray,
			maxi(0, goal_tray - held_balls)], 14, Color("#9fb6cc"))
	_ctext(font, 556, "%s ／ %s" % [String(run.char_def()["name"]), String(run.ball_def()["name"])], 14,
		Color("#c3d2e0"))
	var rate := 0.0
	if staked_total > 0:
		rate = 100.0 * float(total_paid) / float(staked_total)
	_ctext(font, 592, "投 %d 次　命中 %d　落球 %d" % [rounds_played, slot_hits, misses], 15,
		Color("#dce7f2"))
	_ctext(font, 620, "總獲得 %d　回收率 %d%%　最高單發 %d" % [won_balls, int(round(rate)), best_pay], 15,
		Color("#ffd166"))
	_ctext(font, 648, "最大倍率 ×%d　最高籌碼 %d　最高連擊 %d" % [best_mult, best_held, combo_best], 13,
		Color("#9fb6cc"))
	_ctext(font, 690, "按 R 重新開始", 16, Color.WHITE)


func _ctext(font: Font, y: float, text: String, size: int, color: Color) -> void:
	var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	draw_string(font, Vector2(360.0 - w * 0.5, y), text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, color)


func _ctext_at(font: Font, cx: float, y: float, text: String, size: int, color: Color) -> void:
	var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	draw_string(font, Vector2(cx - w * 0.5, y), text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, color)


class BallVisual extends Node2D:
	# 連鎖 heat: the sphere runs white -> red as its own chain grows and catches
	# fire at 10. Per-ball, like the chain itself.
	const HEAT_CHAIN := 10.0
	var radius := 12.0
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
			for i in 3:
				var ph := t * 11.0 + float(i) * 2.09
				var lift := -radius - 2.0 - (0.5 + 0.5 * sin(ph)) * 7.0
				var side := sin(ph * 0.7) * 3.2
				var s := radius * (0.62 - 0.13 * float(i)) * (0.75 + 0.25 * sin(ph * 1.9))
				draw_circle(Vector2(side, lift), s,
					Color(1.0, 0.42 + 0.18 * float(i), 0.08, 0.55 - 0.10 * float(i)))
			draw_circle(Vector2.ZERO, radius * 1.5, Color(1.0, 0.45, 0.10, 0.22))
			draw_circle(Vector2.ZERO, radius * 0.62, Color(1.0, 0.95, 0.72, 0.95))


class ReturnShot extends Node2D:
	# 下段からレーンへ転がって戻る玉（弾倉に並び直る演出）
	const DUR := 0.85
	var from := Vector2.ZERO
	var to := Vector2.ZERO
	var color := Color.WHITE
	var t := 0.0

	func _ready() -> void:
		position = from

	func _process(delta: float) -> void:
		t += delta / DUR
		if t >= 1.0:
			queue_free()
			return
		var p := from.lerp(to, t)
		p.y -= sin(t * PI) * 120.0
		position = p
		queue_redraw()

	func _draw() -> void:
		draw_circle(Vector2.ZERO, 10.0, Color(color.r, color.g, color.b, 0.95))
		draw_circle(Vector2(-3.0, -3.0), 3.2, Color(1, 1, 1, 0.85))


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