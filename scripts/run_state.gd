class_name RunState
extends RefCounted

# =====================================================================
# Roguelike run state: characters, ball types, relics (道具) and cabinet
# mods (機台改造). This file owns *content and numbers*; main.gd owns the
# physics and asks this object what the current numbers are.
#
# Design: four axes the player can combine —
#   角色 char      : base stats (jitter / speed / odds / free shots)
#   鋼珠 ball      : the ball you fire, changes collision behaviour
#   道具 relic     : stackable passives, mostly triggered by 連鎖 (combo)
#   機台 cabinet   : physically rebuilds the board (pegs/mills/pockets)
# =====================================================================

# ステージ目標 = **持玉**（手元の玉数）がこの値に届けばクリア。
# v0.9.2: goal switched from 出玉 (won this stage) to 持玉 (tray in hand), so the
# goal and the thing you can lose are now the same number. Targets must sit above
# the 50-ball starting tray (see CHARS), and every stage keeps the tray you built
# plus STAGE_BONUS, so the curve is absolute, not per-stage.
const STAGE_TARGETS := [65, 95, 130, 170, 220, 280]
const STAGE_BONUS := 15          # 玉 awarded when a stage is cleared
const STAGE_COUNT := 6
const START_BALLS := 50          # 開局持玉: 50 顆（各角色同額，差異在專屬鋼珠與體質）

const CHARS := [
	{
		"id": "sayo", "name": "玉職人・小夜", "tag": "精密",
		"desc": "発射ばらつき −55%。専用玉「静謐玉」はさらに精度が高い。",
		"start": 50, "jitter": 0.45, "speed": 1.0, "odds": 1.0, "free": 0,
		"ball": "shizuka",
		"color": Color("#7fd4ff"),
	},
	{
		"id": "tetsuo", "name": "暴走・鐵雄", "tag": "火力",
		"desc": "発射速度 +10%、4 発に 1 発は玉を消費しない。専用玉「暴走玉」。",
		"start": 50, "jitter": 1.0, "speed": 1.10, "odds": 1.0, "free": 4,
		"ball": "bousou",
		"color": Color("#ff9f6b"),
	},
	{
		"id": "ren", "name": "賭徒・阿蓮", "tag": "抽選",
		"desc": "始動抽選が約 1.7 倍当たりやすい。専用玉「賭博玉」。",
		"start": 50, "jitter": 0.8, "speed": 1.0, "odds": 1.7, "free": 0,
		"ball": "bakuchi",
		"color": Color("#ffd166"),
	},
]

const BALLS := {
	"standard": {
		"name": "標準玉", "tag": "鋼珠",
		"desc": "クセのない標準的な鋼球。",
		"color": Color("#e8edf2"),
	},
	"split": {
		"name": "分裂玉", "tag": "鋼珠",
		"desc": "釘に当たるたび 14% で小玉が分裂（1 個あたり 2.5 秒）。",
		"color": Color("#8ee6c8"),
	},
	"bouncy": {
		"name": "弾性玉", "tag": "鋼珠",
		"desc": "反発係数 0.9。釘の間を跳ね回り、連鎖が伸びやすい。",
		"color": Color("#ffb3d9"),
	},
	"recycle": {
		"name": "回収玉", "tag": "鋼珠",
		"desc": "アウト口に落ちた時 20% で手元に戻る。",
		"color": Color("#b9c8ff"),
	},
	# --- 角色専用玉（draft には出ない。その角色で開始した時だけ手に入る）---
	"shizuka": {
		"name": "静謐玉", "tag": "専用", "exclusive": true,
		"desc": "小夜の専用玉。発射ばらつき −60%、釘に当たるたび 4% で +1 玉。",
		"color": Color("#a8e6ff"), "jitter": 0.4, "peg_yield": 0.04,
	},
	"bousou": {
		"name": "暴走玉", "tag": "専用", "exclusive": true,
		"desc": "鐵雄の専用玉。釘に当たるたび連鎖が 2 進む（10 連鎖の発火が 2 倍早い）。",
		"color": Color("#ffb08a"), "chain_step": 2,
	},
	"bakuchi": {
		"name": "賭博玉", "tag": "専用", "exclusive": true,
		"desc": "阿蓮の専用玉。ヘソ入賞の抽選が 1.4 倍当たりやすい。",
		"color": Color("#ffe08a"), "odds": 0.7,
	},
}

# max = stack cap. kind decides the draft card colour / grouping.
const RELICS := {
	"chain_core": {
		"name": "連鎖核心", "tag": "道具", "max": 3,
		"desc": "連鎖 10 到達ごとに +1 玉（重ね掛け可）。",
	},
	"combo_amp": {
		"name": "連鎖共鳴", "tag": "道具", "max": 3,
		"desc": "入賞の連鎖倍率 +0.2 / 枚。",
	},
	"crit": {
		"name": "一撃", "tag": "道具", "max": 3,
		"desc": "釘に当たるたび 9% / 枚 で +1 玉。",
	},
	"start_boost": {
		"name": "ヘソ増幅", "tag": "道具", "max": 3,
		"desc": "始動抽選の分母 ×0.85 / 枚。",
	},
	"big_pocket": {
		"name": "大入賞口拡張", "tag": "道具", "max": 3,
		"desc": "大入賞口の開放 +3 秒、上限 +2 球 / 枚。",
	},
	"pay_up": {
		"name": "出玉増幅", "tag": "道具", "max": 3,
		"desc": "一般入賞口とヘソの払い出し +1 玉 / 枚。",
	},
	"extra_shot": {
		"name": "連射機構", "tag": "道具", "max": 3,
		"desc": "発射間隔 ×0.85 / 枚。",
	},
	"field_cap": {
		"name": "増槽", "tag": "道具", "max": 3,
		"desc": "場に出せる玉 +4 / 枚。",
	},
	"mill_boost": {
		"name": "風車加速", "tag": "道具", "max": 2,
		"desc": "風車に当たった玉の速度 +8% / 枚。",
	},
	"free_ball": {
		"name": "玉貸し", "tag": "道具", "max": 3,
		"desc": "ステージ開始時 +45 玉 / 枚。",
	},
	"rail_boost": {
		"name": "天レール加速", "tag": "道具", "max": 2,
		"desc": "発射速度 +7% / 枚（届く範囲が広がる）。",
	},
	"peg_clean": {
		"name": "盤面整理", "tag": "道具", "max": 3,
		"desc": "ステージ開始ごとに釘を 7 本撤去 / 枚。",
	},
}

const CABINETS := {
	"add_mills": {
		"name": "風車増設", "tag": "機台",
		"desc": "盤面中段に風車を 2 基増設。跳ね返りが増える。",
	},
	"wide_yori": {
		"name": "寄り拡幅", "tag": "機台",
		"desc": "寄りレールを外へ広げ、ヘソへの通り道を太くする。",
	},
	"extra_pockets": {
		"name": "入賞口増設", "tag": "機台",
		"desc": "一般入賞口を 2 個増設。",
	},
	"peg_spread": {
		"name": "釘間隔拡張", "tag": "機台",
		"desc": "釘の列間隔を 48 → 54 に広げ、落下が素直になる。",
	},
}

var char_id := ""
var ball_id := "standard"
var relics := {}
var cabinets := {}
var stage := 1
var run_won := 0                 # 累計出玉（ラン全体）
var stage_won := 0               # このステージの出玉


func char_def() -> Dictionary:
	for c in CHARS:
		if String(c["id"]) == char_id:
			return c
	return CHARS[0]


func set_char(id: String) -> void:
	for c in CHARS.size():
		if String(CHARS[c]["id"]) == id:
			char_id = id
			# 各角色は専用玉で開局する（draft では手に入らない）。
			ball_id = String(CHARS[c].get("ball", "standard"))
			return
	char_id = String(CHARS[0]["id"])
	ball_id = String(CHARS[0].get("ball", "standard"))


func count(id: String) -> int:
	return int(relics.get(id, 0))


func has_cabinet(id: String) -> bool:
	return cabinets.has(id)


func stage_target() -> int:
	var i := clampi(stage - 1, 0, STAGE_TARGETS.size() - 1)
	return int(STAGE_TARGETS[i])


# ---------- aggregated numbers ----------

func start_balls() -> int:
	return maxi(int(char_def()["start"]), START_BALLS)


func ball_def() -> Dictionary:
	return BALLS.get(ball_id, BALLS["standard"])


# 専用玉 can bend the launch spread and the lottery on top of the character.
func jitter_mul() -> float:
	return float(char_def()["jitter"]) * float(ball_def().get("jitter", 1.0))


func speed_mul() -> float:
	return float(char_def()["speed"]) * (1.0 + 0.07 * count("rail_boost"))


func odds() -> int:
	var base := 25.0 / float(char_def()["odds"])
	base *= pow(0.85, count("start_boost"))
	base *= float(ball_def().get("odds", 1.0))
	return maxi(3, int(round(base)))


func fire_cooldown() -> float:
	return maxf(0.04, 0.10 * pow(0.85, count("extra_shot")))


# v0.9.2: 30 balls on the table (was 10). The 増槽 card now adds 4 per stack,
# because +2 next to a base of 30 would be invisible.
func max_active() -> int:
	return 30 + 4 * count("field_cap")


# B: 入賞払い出し 3 → 2. At 3 the board returned 96-135 % of every ball fired,
# so 持玉 could never run dry and losing was impossible.
func pay_general() -> int:
	return 2 + count("pay_up")


func pay_start() -> int:
	return 2 + count("pay_up")


func round_seconds() -> float:
	return 12.0 + 3.0 * count("big_pocket")


func round_limit() -> int:
	return 10 + 2 * count("big_pocket")


func peg_removal() -> int:
	return 7 * count("peg_clean")


# 連鎖倍率：入賞払い出しに掛かる。
# The chain is capped at 50 because the combo counter runs continuously once 10+
# balls are on the board: an uncapped linear term turned every pocket into a 10x
# payout (measured: 297 shots -> 2170 玉, ベース 103%). Capped, a 50+ chain is
# worth 2x at base and up to 2.6x with 連鎖共鳴.
func combo_mult(combo: int) -> float:
	return 1.0 + 0.2 * count("combo_amp") + 0.02 * float(mini(combo, 50))


func weighted_pick(n: int) -> Array:
	# Candidates: balls not yet equipped, relics under cap, cabinets not owned.
	var pool: Array = []
	for id in BALLS.keys():
		# 専用玉 are character-locked: never offered in the draft.
		if String(id) == ball_id or bool(BALLS[id].get("exclusive", false)):
			continue
		pool.append({"kind": "ball", "id": String(id), "weight": 1.0})
	for id in RELICS.keys():
		var d: Dictionary = RELICS[id]
		if count(String(id)) < int(d["max"]):
			# Relics already owned come up a bit less often so the pool keeps
			# offering new shapes instead of turning into one stacked stat.
			var w := 1.0 if count(String(id)) == 0 else 0.55
			pool.append({"kind": "relic", "id": String(id), "weight": w})
	for id in CABINETS.keys():
		if not has_cabinet(String(id)):
			pool.append({"kind": "cabinet", "id": String(id), "weight": 0.9})

	var picks: Array = []
	var guard := 0
	while picks.size() < n and pool.size() > 0 and guard < 200:
		guard += 1
		var total := 0.0
		for e in pool:
			total += float(e["weight"])
		var roll := randf() * total
		var idx := 0
		for i in pool.size():
			roll -= float(pool[i]["weight"])
			if roll <= 0.0:
				idx = i
				break
		picks.append(pool[idx])
		pool.remove_at(idx)
	return picks


func card_info(entry: Dictionary) -> Dictionary:
	var kind := String(entry["kind"])
	var id := String(entry["id"])
	match kind:
		"ball":
			var b: Dictionary = BALLS[id]
			return {"kind": "ball", "id": id, "name": String(b["name"]),
				"tag": String(b["tag"]), "desc": String(b["desc"]), "level": ""}
		"relic":
			var r: Dictionary = RELICS[id]
			var lv := "%d/%d" % [count(id) + 1, int(r["max"])]
			return {"kind": "relic", "id": id, "name": String(r["name"]),
				"tag": String(r["tag"]), "desc": String(r["desc"]), "level": lv}
		_:
			var c: Dictionary = CABINETS[id]
			return {"kind": "cabinet", "id": id, "name": String(c["name"]),
				"tag": String(c["tag"]), "desc": String(c["desc"]), "level": "NEW"}


func apply_card(entry: Dictionary) -> void:
	var kind := String(entry["kind"])
	var id := String(entry["id"])
	match kind:
		"ball":
			ball_id = id
		"relic":
			relics[id] = count(id) + 1
		"cabinet":
			cabinets[id] = true