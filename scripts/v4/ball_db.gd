extends RefCounted

# =====================================================================
# 球種資料庫（資料驅動，新增球種只要在這裡加一筆）
#
# 每顆球除了基本物理，還帶一個「球種」：
#   r     半徑（大肥珠特別大，會卡在窄縫限制走位）
#   mass  質量（越重越不容易被彈開）
#   mat_bounce  自訂物理彈性（大肥珠很悶、彈簧珠超彈）
#   gain_mul    撞擊分倍率（金幣珠、倍率珠的撞擊分比較低）
#   settle_mul  落地結算倍率（金幣珠靠這條賺）
#   eff   行為：oil／fat／blade／spider／hive／rubber／ember／mult／coin／fuse／lucky
#   color 球體顏色、tag 單字標記（畫在 HUD 的球數列上）
# =====================================================================

const BASIC := "basic"
const OIL := "oil"
const FAT := "fat"
const BLADE := "blade"
const SPIDER := "spider"
const HIVE := "hive"
const RUBBER := "rubber"
const EMBER := "ember"
const MULT := "mult"
const COIN := "coin"
const FUSE := "fuse"
const LUCKY := "lucky"

const SPECIALS := [OIL, FAT, BLADE, SPIDER, HIVE, RUBBER, EMBER, MULT, COIN, FUSE, LUCKY]

const TYPES := {
	"basic": {
		"name": "基本珠", "tag": "基", "color": Color("#d9e6f8"),
		"r": 24.0, "mass": 0.45, "mat_bounce": 1.0, "eff": "",
		"desc": "標準彈珠。物理參數與彈簧珠相同（半徑 24、質量 0.45、彈性 1.0），但沒有額外的球種能力。",
	},
	"oil": {
		"name": "油膩珠", "tag": "油", "color": Color("#ffd45e"),
		"r": 25.0, "mass": 0.85, "eff": "oil",
		"desc": "沿路滴油：油痕讓後面的球更滑（速度 +8%），低機率亂彈一次，踩過就消失。",
	},
	"fat": {
		"name": "大肥珠", "tag": "肥", "color": Color("#ff9ec2"),
		"r": 40.0, "mass": 2.6, "mat_bounce": 0.2, "eff": "fat",
		"desc": "半徑 40 的重球。反彈被吃掉、撞不開，容易卡在窄縫裡限制走位。",
	},
	"blade": {
		"name": "刀珠", "tag": "刀", "color": Color("#9fe8ff"),
		"r": 26.0, "mass": 0.9, "chip": 3, "eff": "blade",
		"desc": "帶刀輪：撞到路障一次削 3 點耐久（一般球只削 1），路障爆掉還會給分。",
	},
	"spider": {
		"name": "蜘蛛珠", "tag": "蛛", "color": Color("#c9a6ff"),
		"r": 22.0, "mass": 0.7, "eff": "spider",
		"desc": "飛行中可以指定一次方向，射出蜘蛛絲把球拉過去——救球、改路線用。",
	},
	"hive": {
		"name": "蜂巢珠", "tag": "巢", "color": Color("#e6a34a"),
		"r": 24.0, "mass": 0.8, "eff": "hive", "split_p": 0.45,
		"desc": "撞到零件有 45% 機率分裂出一顆分身（最多兩層），適合鋪大量碰撞。",
	},
	"rubber": {
		"name": "彈簧珠", "tag": "彈", "color": Color("#4fd98a"),
		"r": 24.0, "mass": 0.45, "mat_bounce": 1.0, "eff": "rubber",
		"desc": "彈性 1.0、質量超輕：撞一下自己再竄出去，專門堆連擊數。",
	},
	"ember": {
		"name": "火焰珠", "tag": "火", "color": Color("#ff8a3d"),
		"r": 25.0, "mass": 0.8, "eff": "ember",
		"desc": "沿路留火痕：後面的球壓到就 +2 連擊、速度 +12%（火痕 8 秒）。",
	},
	"mult": {
		"name": "倍率珠", "tag": "倍", "color": Color("#fff0a0"),
		"r": 24.0, "mass": 0.8, "gain_mul": 0.7, "eff": "mult",
		"desc": "每次撞擊讓彈珠倍率 ×1.06（上限 ×2.2），但撞擊分只有 70%——靠量滾倍率。",
	},
	"coin": {
		"name": "金幣珠", "tag": "幣", "color": Color("#ffcf3a"),
		"r": 25.0, "mass": 0.85, "gain_mul": 0.6, "settle_mul": 2.0, "eff": "coin",
		"desc": "撞擊分只有 60%，但落地結算 ×2.0、吃到金幣還雙倍：專門用來掃金幣存商店。",
	},
	"fuse": {
		"name": "炸藥珠", "tag": "炸", "color": Color("#ff6b5a"),
		"r": 26.0, "mass": 0.9, "eff": "fuse",
		"desc": "飛 1.6 秒自爆，把球炸向盤面上方亂飛一次，常常直接改寫整條路線。",
	},
	"lucky": {
		"name": "幸運珠", "tag": "運", "color": Color("#cfff7a"),
		"r": 23.0, "mass": 0.75, "eff": "lucky",
		"desc": "每次撞擊 10% 觸發隨機好運：+60 分／+3 連擊／倍率 ×1.05。",
	},
}


static func def(id: String) -> Dictionary:
	return TYPES.get(id, TYPES["basic"])


static func radius(id: String) -> float:
	return float(def(id).get("r", 25.0))


static func eff(id: String) -> String:
	return String(def(id).get("eff", ""))


static func tint(id: String) -> Color:
	return (def(id).get("color", Color("#d9e6f8")) as Color)


static func gain_mul(id: String) -> float:
	return float(def(id).get("gain_mul", 1.0))


static func settle_mul(id: String) -> float:
	return float(def(id).get("settle_mul", 1.0))
