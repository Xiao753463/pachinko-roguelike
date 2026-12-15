extends RefCounted
class_name RunState

# 夜市式（台灣彈珠台）一輪：投注 → 抽倍率 → 追加投注 → 拉把発射 → 結算。
# This file is data + derived numbers only. main.gd owns physics and drawing.
#
# v1.0 変更点: ステージ／ドラフト／道具／機台改造を廃止し、1 投ごとの
# 「投注 × 倍率」に置き換えた。残っているのは角色・専用玉・連鎖倍率だけ。

const START_TRAY := 300          # 開局籌碼
const GOAL_TRAY := 500           # 單關卡的預設目標（實際以 LEVELS 為準）
const BET_MIN := 10              # 最低下注
const BET_STEP := 10
const BET_DEFAULT := 30

# 玉の手持ち（弾倉）。発射した玉は下から転がって列の最後尾に戻るので、
# 常に 10 個。うち 2 個がその角色の専用玉（＝10 投に 2 投だけ特殊効果）。
const BALL_COUNT := 10
const SPECIAL_COUNT := 2

# 下段は 10 等分の固定マス。抽選した倍率マスの「以外」はランダムで
# ×1 / ×0.75 / ×0.5 / ×0 が入る（×0 はアウト、×1 は引き分け）。
const CELLS := 10
const SMALL_MULTS := [1.0, 0.75, 0.5, 0.0]
const SMALL_WEIGHTS := [6.0, 10.0, 24.0, 60.0]
# 倍率マスの「入賞口」の幅（セル幅に対する %）。マス数が増えるほど口は狭くして、
# どの倍率を引いても期待値がほぼ同じになるようにしてある。
const WINDOW_FRAC := {}
# 配当率。マス数（×2＝5 マス … ×16＝1 マス）だけで決まると理論値は約 137% になるので、
# ここで 0.75 を掛けて実測 100% 前後に落としている。実機の「出玉率」と同じ考え方。
const PAYOUT_RATE := 0.78

# 關卡。每關有自己的起始籌碼與目標；過關後「結餘的 25%（上限 80）」帶進下一關，
# 所以前一關打得好，下一關起步就寬一點（但不會滾成無限大）。
# payout 是入賞倍率的配當係數：實測整台回収率 ≈ 1.96 × payout（×1.0 時約 196%）。
# 0.52 → 約 102%（稍偏玩家），0.49 → 約 96%（稍偏庄）。目標值是用
# tests/sim 的實戰球路 + 蒙地卡羅（bet=10、角色平均）反推的：
#   第一關 81%、第二關 68%、第三關 60%、第四關 42%、最終關 27%
const LEVELS := [
	{
		"name": "第一關　夜市攤位", "start": 300, "goal": 430, "payout": 0.52, "mills": 4,
		"accent": Color("#e0a84f"), "goal_pct": 80,
	},
	{
		"name": "第二關　霓虹橫丁", "start": 320, "goal": 450, "payout": 0.51, "mills": 4,
		"accent": Color("#7fd4ff"), "goal_pct": 68,
	},
	{
		"name": "第三關　地下賭窟", "start": 340, "goal": 480, "payout": 0.505, "mills": 4,
		"accent": Color("#c3a0ff"), "goal_pct": 60,
	},
	{
		"name": "第四關　雷電塔", "start": 360, "goal": 500, "payout": 0.495, "mills": 6,
		"accent": Color("#ff9f6b"), "goal_pct": 42,
	},
	{
		"name": "最終關　天井", "start": 380, "goal": 530, "payout": 0.49, "mills": 8,
		"accent": Color("#ff6b9d"), "goal_pct": 27,
	},
]

# 抽選倍率. The reel cycles these; `luck()` bends the weights toward the top end.
const MULTS := [2, 4, 6, 8, 16]
const MULT_BASE := [44.0, 28.0, 16.0, 9.0, 3.0]
# 倍率ごとの入賞口の数（×2 は 5 格、×16 は 1 格だけ）。格の幅は固定なので、
# 高倍率ほど的にする面積が小さくなる = 当てるのが難しい。
const SLOT_COUNTS := [5, 4, 3, 2, 1]
# 1 格の幅。倍率が上がるほど口を狭くしてある。こうしないと「×4 は 4 格」が
# 「×2 は 5 格」とほぼ同じ面積になり、掛け金 × 倍率の期待値が 1.2 倍を
# 超えて破綻する（実測で確認済み）。値は sim の着地点分布で調整したもの。
const SLOT_W_BY_MULT := {2: 93.0, 4: 51.0, 6: 44.0, 8: 47.0, 16: 54.0}
# 入賞口の列の中心。盤面の中央 360 ではなく 330 に置いてある。玉は右のレーン
# から弧を回って入るので、実測の着地点は「左〜中央の帯（110〜480、約 6 割）」
# と「右端（600〜660、約 4 割 = 壁沿いのアウト）」に分かれる。右端は入賞口を
# 置いても壁沿いに転がるだけなので、列は左〜中央の帯に合わせる。
const SLOT_CENTER_X := 330.0

const CHARS := [
	{
		"id": "sayo", "name": "鋼珠匠・小夜", "tag": "精準",
		"desc": "發射誤差 −55%。同樣的拉法幾乎打在同一點。專用珠「靜謐珠」。",
		"jitter": 0.45, "speed": 1.0, "luck": 1.0, "free": 0,
		"ball": "shizuka",
		"color": Color("#7fd4ff"),
	},
	{
		"id": "tetsuo", "name": "暴走・鐵雄", "tag": "火力",
		"desc": "發射速度 +10%，每 4 投有 1 投免下注。專用珠「暴走珠」。",
		"jitter": 1.0, "speed": 1.10, "luck": 1.0, "free": 4,
		"ball": "bousou",
		"color": Color("#ff9f6b"),
	},
	{
		"id": "ren", "name": "賭徒・阿蓮", "tag": "抽選",
		"desc": "抽選出目偏大（×8／×16 較常出現）。專用珠「賭博珠」。",
		"jitter": 0.8, "speed": 1.0, "luck": 1.7, "free": 0,
		"ball": "bakuchi",
		"color": Color("#ffd166"),
	},
]

const BALLS := {
	"standard": {
		"name": "標準珠", "tag": "鋼珠",
		"desc": "沒有特殊習性的標準鋼珠。",
		"color": Color("#e8edf2"),
	},
	# --- 角色專用珠（用該角色開局才會拿到）---
	"shizuka": {
		"name": "靜謐珠", "tag": "專用",
		"desc": "小夜的專用珠。發射誤差 −60%，每撞一釘有 4% 機率 +1 籌碼。",
		"color": Color("#a8e6ff"), "jitter": 0.4, "peg_yield": 0.04,
	},
	"bousou": {
		"name": "暴走珠", "tag": "專用",
		"desc": "鐵雄的專用珠。每撞一釘連擊 +2（連擊倍率漲得快）。",
		"color": Color("#ffb08a"), "chain_step": 2,
	},
	"bakuchi": {
		"name": "賭博珠", "tag": "專用",
		"desc": "阿蓮的專用珠。抽選出目再往大的一邊偏。",
		"color": Color("#ffe08a"), "luck": 1.25,
	},
}

var char_id := "sayo"
var ball_id := "shizuka"
var pending_ball := ""     # 這顆要打出去的珠（影響抽選權重）
var level := 0             # 目前關卡索引（0 起算）


func level_def() -> Dictionary:
	return LEVELS[clampi(level, 0, LEVELS.size() - 1)]


func level_goal() -> int:
	return int(level_def()["goal"])


func level_start() -> int:
	return int(level_def().get("start", START_TRAY))


func payout() -> float:
	return float(level_def()["payout"])


func next_level() -> bool:
	if level + 1 >= LEVELS.size():
		return false
	level += 1
	return true


func set_char(id: String) -> void:
	for c in CHARS.size():
		if String(CHARS[c]["id"]) == id:
			char_id = id
			ball_id = String(CHARS[c].get("ball", "standard"))
			return
	char_id = String(CHARS[0]["id"])
	ball_id = String(CHARS[0].get("ball", "standard"))


func char_def() -> Dictionary:
	for c in CHARS:
		if String(c["id"]) == char_id:
			return c
	return CHARS[0]


func ball_def() -> Dictionary:
	return BALLS.get(ball_id, BALLS["standard"])


# 弾倉の中身（専用玉 2 + 普通玉 8）。順番は毎回シャッフルする。
func make_ammo() -> Array:
	var out: Array = []
	for i in BALL_COUNT:
		out.append(ball_id if i < SPECIAL_COUNT else "standard")
	out.shuffle()
	return out


func def_of(ball: String) -> Dictionary:
	return BALLS.get(ball, BALLS["standard"])


# 玉ごとの発射ばらつき（専用玉はキャラの jitter に玉側の係数を掛ける）
func ball_jitter(ball: String) -> float:
	return float(char_def()["jitter"]) * float(def_of(ball).get("jitter", 1.0))


func start_balls() -> int:
	return START_TRAY


func jitter_mul() -> float:
	return float(char_def()["jitter"]) * float(ball_def().get("jitter", 1.0))


func speed_mul() -> float:
	return float(char_def()["speed"])


# 抽選の偏り. 阿蓮 (luck 1.7) と賭博玉 (luck 1.25) はここに効く。
func luck() -> float:
	return sqrt(float(char_def()["luck"])) * float(def_of(pending_ball).get("luck", 1.0))


func mult_weights() -> Array:
	var f := luck()
	var out: Array = []
	for i in MULTS.size():
		out.append(float(MULT_BASE[i]) * pow(f, float(i)))
	return out


func draw_mult() -> int:
	var w := mult_weights()
	var total := 0.0
	for v in w:
		total += float(v)
	var roll := randf() * total
	for i in w.size():
		roll -= float(w[i])
		if roll <= 0.0:
			return int(MULTS[i])
	return int(MULTS[MULTS.size() - 1])


func slot_count(mult: int) -> int:
	var idx := MULTS.find(mult)
	if idx < 0:
		return int(SLOT_COUNTS[0])
	return int(SLOT_COUNTS[idx])


func slot_width(mult: int) -> float:
	return float(SLOT_W_BY_MULT.get(mult, 50.0))


# 連鎖は入賞倍率に乗る（1 + 2%/連鎖、上限 +100%）。1 投に 1 球なので、
# 連鎖は「その 1 球が何個の釘を叩いたか」= 运气の見える化になった。
# 2%/連鎖に戻したぶん出玉率が上がるので、配当率はそのまま・過關條件を上げて調整する。
func combo_mult(chain: int) -> float:
	return 1.0 + 0.02 * float(mini(chain, 50))