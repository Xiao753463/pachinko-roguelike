class_name PartsDB
extends RefCounted

# ===== v3 BUILD-RUN 零件資料 =====
# 三層規則（本作核心）:
#   L_BOTTOM 下層: 不碰撞，彈珠穿過；只在「落下結算」時生效（加分帶／倍率台／連擊保留）
#   L_MID    中層: 會碰撞；每撞一次給分 + 連擊，並可能觸發效果（分裂／變大／加速…）
#   L_TOP    上層: 不碰撞；光環，會強化「與它重疊的下／中層零件」
# 同層的零件互相卡位（同一格只能有一個），跨層可以疊，疊出來的組合就是 build 的核心。

const L_BOTTOM := 0
const L_MID := 1
const L_TOP := 2

const LAYER_NAME := ["下層", "中層", "上層"]
const LAYER_COLOR := [Color("#4fd6c0"), Color("#cfe0f2"), Color("#c3a0ff")]

# shape: "circle" 用 r；"rect" 用整格寬高（w×h）
const PARTS := {
	# ---------- 中層（碰撞） ----------
	"peg": {
		"name": "釘子", "tag": "釘", "layer": 1, "w": 1, "h": 1, "shape": "circle",
		"r": 7.5, "bounce": 0.62, "pts": 4, "combo": 1, "eff": "", "p": 1.0,
		"color": Color("#cfe0f2"), "desc": "基本釘。撞一次 +3 分、連擊 +1。",
	},
	"peg_big": {
		"name": "大釘", "tag": "大", "layer": 1, "w": 1, "h": 1, "shape": "circle",
		"r": 13.0, "bounce": 0.82, "pts": 8, "combo": 1, "eff": "", "p": 1.0,
		"color": Color("#b9cde3"), "desc": "又粗又彈。+8 分，反彈力強，球路容易亂跳。",
	},
	"gold_peg": {
		"name": "金釘", "tag": "金", "layer": 1, "w": 1, "h": 1, "shape": "circle",
		"r": 7.0, "bounce": 0.60, "pts": 26, "combo": 1, "eff": "", "p": 1.0,
		"color": Color("#ffd166"), "desc": "一次 +26 分。小顆但值錢，放在球路交會點最划算。",
	},
	"bumper": {
		"name": "彈力壁", "tag": "壁", "layer": 1, "w": 1, "h": 1, "shape": "circle",
		"r": 16.0, "bounce": 1.28, "pts": 12, "combo": 1, "eff": "", "p": 1.0,
		"color": Color("#ff9f6b"), "desc": "高反彈，球會被彈很遠。+12 分，適合把球送去更高分區。",
	},
	"mill": {
		"name": "風車", "tag": "風", "layer": 1, "w": 2, "h": 2, "shape": "circle",
		"r": 15.0, "bounce": 0.95, "pts": 15, "combo": 1, "eff": "", "p": 1.0,
		"color": Color("#7fd4ff"), "desc": "2×2 大零件。+15 分，會把球推向側邊，改變整條球路。",
	},
	"flipper": {
		"name": "斜板", "tag": "斜", "layer": 1, "w": 2, "h": 1, "shape": "rect",
		"r": 0.0, "bounce": 1.40, "pts": 10, "combo": 1, "eff": "", "p": 1.0,
		"color": Color("#9fb6cc"), "desc": "2×1 斜板。彈力最高，可以把落下的球打回上方。",
	},
	"splitter": {
		"name": "分裂器", "tag": "分", "layer": 1, "w": 1, "h": 1, "shape": "circle",
		"r": 12.0, "bounce": 0.72, "pts": 8, "combo": 1, "eff": "split", "p": 0.55,
		"color": Color("#8ee6c8"), "desc": "撞到時 55% 機率分裂出一顆分身球（每投最多 +2 顆）。",
	},
	"grower": {
		"name": "膨張環", "tag": "脹", "layer": 1, "w": 1, "h": 1, "shape": "circle",
		"r": 12.0, "bounce": 0.60, "pts": 6, "combo": 1, "eff": "grow", "p": 0.75,
		"color": Color("#b0f0ff"), "desc": "75% 機率讓這顆球變大 40%（更好撞到東西、分數也更高）。",
	},
	"booster": {
		"name": "加速器", "tag": "速", "layer": 1, "w": 1, "h": 1, "shape": "circle",
		"r": 11.0, "bounce": 0.45, "pts": 6, "combo": 2, "eff": "speed", "p": 1.0,
		"color": Color("#ff8fb1"), "desc": "通過時往下加速 35%，連擊 +2。球會被帶進下層。",
	},
	"glue": {
		"name": "黏膠", "tag": "黏", "layer": 1, "w": 1, "h": 1, "shape": "circle",
		"r": 13.0, "bounce": 0.10, "pts": 20, "combo": 1, "eff": "slow", "p": 1.0,
		"color": Color("#a9b8c8"), "desc": "幾乎不反彈，但一撞 +20 分。把球留在盤面上多撞幾顆。",
	},
	"mult_ring": {
		"name": "倍率環", "tag": "倍", "layer": 1, "w": 1, "h": 1, "shape": "circle",
		"r": 13.0, "bounce": 0.68, "pts": 4, "combo": 1, "eff": "mult", "p": 0.6,
		"color": Color("#ffd166"), "desc": "60% 機率讓這顆球的最終得分 ×1.5（可疊）。",
	},
	"hole": {
		"name": "高倍洞", "tag": "洞", "layer": 1, "w": 1, "h": 1, "shape": "circle",
		"r": 14.0, "bounce": 0.02, "pts": 160, "combo": 4, "eff": "hole", "p": 0.34,
		"color": Color("#ff6b9d"), "desc": "34% 機率把球吞進去：直接 +160 分並結束這顆球。稀有零件。",
	},
	"battery": {
		"name": "連擊電池", "tag": "電", "layer": 1, "w": 1, "h": 1, "shape": "circle",
		"r": 12.0, "bounce": 0.62, "pts": 5, "combo": 5, "eff": "", "p": 1.0,
		"color": Color("#ffe19a"), "desc": "一撞連擊 +5。連擊倍率是全局的，越早撞越划算。",
	},

	# ---------- 下層（不碰撞，落下時生效） ----------
	"band": {
		"name": "加分帶", "tag": "+帶", "layer": 0, "w": 2, "h": 2, "shape": "zone",
		"r": 0.0, "bounce": 0.0, "pts": 60, "combo": 0, "eff": "lpts", "p": 1.0,
		"color": Color("#4fd6c0"), "desc": "球落在它上方的落點格 → 額外 +60 分。",
	},
	"pad": {
		"name": "倍率台", "tag": "×2台", "layer": 0, "w": 2, "h": 2, "shape": "zone",
		"r": 0.0, "bounce": 0.0, "pts": 2, "combo": 0, "eff": "lmult", "p": 1.0,
		"color": Color("#ffd166"), "desc": "球落在它上方的落點格 → 這顆球總分 ×2。",
	},
	"safe": {
		"name": "收入槽", "tag": "槽", "layer": 0, "w": 3, "h": 1, "shape": "zone",
		"r": 0.0, "bounce": 0.0, "pts": 120, "combo": 0, "eff": "lpts", "p": 1.0,
		"color": Color("#8ee6c8"), "desc": "3×1 寬口。球落在它上方 → 額外 +120 分。",
	},
	"carry": {
		"name": "連擊保留", "tag": "留", "layer": 0, "w": 2, "h": 2, "shape": "zone",
		"r": 0.0, "bounce": 0.0, "pts": 0, "combo": 0, "eff": "keep", "p": 1.0,
		"color": Color("#a0ffd8"), "desc": "球落在它上方 → 這顆球的連擊 50% 留給下一顆。",
	},

	# ---------- 上層（光環，不碰撞） ----------
	"amp": {
		"name": "增幅器", "tag": "增", "layer": 2, "w": 2, "h": 2, "shape": "aura",
		"r": 0.0, "bounce": 0.0, "pts": 0, "combo": 0, "eff": "aura_pts", "p": 0.60,
		"color": Color("#c3a0ff"), "desc": "與它重疊的下／中層零件 +60% 分數。",
	},
	"aura_mult": {
		"name": "倍率光環", "tag": "光", "layer": 2, "w": 2, "h": 2, "shape": "aura",
		"r": 0.0, "bounce": 0.0, "pts": 0, "combo": 0, "eff": "aura_mult", "p": 1.80,
		"color": Color("#ffd166"), "desc": "與它重疊的零件「分數 ×1.8」（對中層撞擊分與下層落點分都有效）。",
	},
	"aura_combo": {
		"name": "連擊放大器", "tag": "連", "layer": 2, "w": 2, "h": 2, "shape": "aura",
		"r": 0.0, "bounce": 0.0, "pts": 0, "combo": 2, "eff": "aura_combo", "p": 1.0,
		"color": Color("#7fd4ff"), "desc": "與它重疊的中層零件，每撞一次額外 +2 連擊。",
	},
	"luck": {
		"name": "幸運光環", "tag": "運", "layer": 2, "w": 3, "h": 3, "shape": "aura",
		"r": 0.0, "bounce": 0.0, "pts": 0, "combo": 0, "eff": "aura_all", "p": 0.10,
		"color": Color("#ff8fb1"), "desc": "3×3 大光環：全盤總分 +10%（每多一個再 +10%）。",
	},
}


# ===== 流派 =====
const SCHOOLS := [
	{
		"id": "nail", "name": "釘子流", "tag": "密度",
		"desc": "零件多、面積小。用釘子林把盤面鋪滿，靠撞擊次數與連擊堆分。",
		"color": Color("#cfe0f2"),
		"deck": [
			"peg", "peg", "peg", "peg", "peg", "peg", "peg", "peg",
			"peg_big", "peg_big", "peg_big", "peg_big",
			"gold_peg", "gold_peg", "gold_peg",
			"battery", "battery", "battery",
			"bumper", "bumper",
			"flipper", "flipper",
			"band", "band",
			"amp", "amp",
		],
	},
	{
		"id": "split", "name": "分裂流", "tag": "增殖",
		"desc": "球越打越多。分裂器＋膨張環把球灌滿盤面，靠分身球多打幾輪。",
		"color": Color("#8ee6c8"),
		"deck": [
			"splitter", "splitter", "splitter", "splitter", "splitter",
			"grower", "grower", "grower", "grower",
			"peg", "peg", "peg", "peg",
			"glue", "glue", "glue",
			"booster", "booster", "booster",
			"mill", "mill",
			"band", "band", "band",
			"carry", "carry",
		],
	},
	{
		"id": "multi", "name": "倍率流", "tag": "倍數",
		"desc": "撞得不多，但每一分都被放大。倍率環＋倍率台＋光環疊起來吃大倍數。",
		"color": Color("#ffd166"),
		"deck": [
			"mult_ring", "mult_ring", "mult_ring", "mult_ring", "mult_ring",
			"hole", "hole",
			"pad", "pad", "pad",
			"aura_mult", "aura_mult", "aura_mult",
			"luck", "luck",
			"glue", "glue", "glue", "glue",
			"bumper", "bumper", "bumper",
			"peg", "peg", "peg",
			"amp",
		],
	},
]


static func def(id: String) -> Dictionary:
	return PARTS.get(id, PARTS["peg"])


static func layer_of(id: String) -> int:
	return int(def(id)["layer"])


static func deck_for(school_id: String) -> Array:
	for s in SCHOOLS:
		if String(s["id"]) == school_id:
			var out: Array = []
			out.append_array(s["deck"])
			return out
	return (SCHOOLS[0]["deck"] as Array).duplicate()


static func school_def(school_id: String) -> Dictionary:
	for s in SCHOOLS:
		if String(s["id"]) == school_id:
			return s
	return SCHOOLS[0]