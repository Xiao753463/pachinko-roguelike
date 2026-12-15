extends RefCounted
class_name RunState

# 夜市式（台灣彈珠台）一輪：投注 → 抽倍率 → 追加投注 → 拉把発射 → 結算。
# This file is data + derived numbers only. main.gd owns physics and drawing.
#
# v1.0 変更点: ステージ／ドラフト／道具／機台改造を廃止し、1 投ごとの
# 「投注 × 倍率」に置き換えた。残っているのは角色・専用玉・連鎖倍率だけ。

const START_TRAY := 300          # 開局籌碼
const GOAL_TRAY := 500           # 過關条件：籌碼がここに届いたらクリア（v1.2c で 400→500）
const BET_MIN := 5               # 最低下注
const BET_STEP := 5
const BET_DEFAULT := 10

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
		"id": "sayo", "name": "玉職人・小夜", "tag": "精密",
		"desc": "発射ばらつき −55%。同じ引き方ならほぼ同じ所へ。専用玉「静謐玉」。",
		"jitter": 0.45, "speed": 1.0, "luck": 1.0, "free": 0,
		"ball": "shizuka",
		"color": Color("#7fd4ff"),
	},
	{
		"id": "tetsuo", "name": "暴走・鐵雄", "tag": "火力",
		"desc": "発射速度 +10%、4 投に 1 投は投注がタダ。専用玉「暴走玉」。",
		"jitter": 1.0, "speed": 1.10, "luck": 1.0, "free": 4,
		"ball": "bousou",
		"color": Color("#ff9f6b"),
	},
	{
		"id": "ren", "name": "賭徒・阿蓮", "tag": "抽選",
		"desc": "抽選の出目が大きい方へ寄る（×8 / ×16 が出やすい）。専用玉「賭博玉」。",
		"jitter": 0.8, "speed": 1.0, "luck": 1.7, "free": 0,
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
	# --- 角色専用玉（その角色で開始した時だけ手に入る）---
	"shizuka": {
		"name": "静謐玉", "tag": "専用",
		"desc": "小夜の専用玉。発射ばらつき −60%、釘に当たるたび 4% で +1 玉。",
		"color": Color("#a8e6ff"), "jitter": 0.4, "peg_yield": 0.04,
	},
	"bousou": {
		"name": "暴走玉", "tag": "専用",
		"desc": "鐵雄の専用玉。釘に当たるたび連鎖が 2 進む（連鎖倍率が伸びやすい）。",
		"color": Color("#ffb08a"), "chain_step": 2,
	},
	"bakuchi": {
		"name": "賭博玉", "tag": "専用",
		"desc": "阿蓮の専用玉。抽選の出目がさらに大きい方へ寄る。",
		"color": Color("#ffe08a"), "luck": 1.25,
	},
}

var char_id := "sayo"
var ball_id := "shizuka"
var pending_ball := ""     # これから撃つ玉（抽選の重みに効く）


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