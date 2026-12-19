extends RefCounted

# =====================================================================
# 零件（動物）資料庫（資料驅動，新增動物只要在這裡加一筆）
#
# 區域 region：盤面依列分成 空 sky／陸 land／海 sea（分界見 geom.gd 的 REGION_*），
#   動物的佔格必須完全落在自己的區域裡；any＝場地石頭，哪裡都行。
#
# 本體 layer（跟區域無關，同一格可以疊不同 layer）：
#   L_TOP   ＝光環：不碰撞，磁力／聚光燈強化與它重疊的實體
#   L_MID   ＝實體：唯一會跟彈珠碰撞的本體
#   L_BOTTOM＝穿過：彈珠穿過時給加速／倍率，或是結算洞口
#
# 每一筆動物描述：
#   shape  形狀（＝碰撞剪影） circle｜rect｜poly｜arc｜badge｜field｜zone｜rotor
#   w,h    尺寸（設計格）    r 半徑｜bar_r 桿厚｜poly 輪廓點｜arc 圓弧參數
#   eff    行為             score｜kick｜rotor｜swing｜wheel｜mult｜split｜portal｜leap
#                           magnet｜focus｜accel｜decel｜boost｜pocket｜pocket_copy｜pocket_chain
#   look   外觀特徵         眼睛、嘴喙、耳朵、刺、殼…（由 animal_art.gd 繪製）
#   wild   場地物件         不是卡片：不進商店、圖鑑、牌庫
# 形狀→碰撞體與外框都交給 PartGeom 算，外觀交給 AnimalArt，所以加一筆資料就能多一種動物。
# =====================================================================

const L_BOTTOM := 0
const L_MID := 1
const L_TOP := 2
const G = preload("res://scripts/v4/geom.gd")

# 本體種類的名稱（懸浮說明用）
const LAYER_NAME := ["穿過", "實體", "光環"]

# 空／陸／海三區：名稱、簡稱、顏色（平塗用）
const REGIONS := {
	"sky": {"name": "天空", "short": "空", "color": Color("#9fd4ff")},
	"land": {"name": "陸地", "short": "陸", "color": Color("#9fd67a")},
	"sea": {"name": "海洋", "short": "海", "color": Color("#4f9fe0")},
	"any": {"name": "場地", "short": "地", "color": Color("#a9b8cd")},
}
const REGION_ORDER := ["sky", "land", "sea"]

# 分類（給懸浮說明用）
const CAT_FIXED := "固定碰撞件"
const CAT_BUMPER := "主動彈射件"
const CAT_MACHINE := "機械裝置"
const CAT_SCORE := "得分裝置"
const CAT_SPECIAL := "特殊裝置"
const CAT_AUX := "輔助裝置"
const CAT_POCKET := "洞口裝置"
const CAT_FIELD := "經過效果"

const PARTS := {
	# ================= 空：鳥類與飛行動物（第 0..9 列） =================
	"sparrow": {
		"name": "麻雀", "tag": "雀", "cat": CAT_FIXED, "region": "sky", "layer": 1, "w": 1, "h": 1, "shape": "circle",
		"r": 19.0, "bounce": 0.72, "pts": 5, "combo": 1, "eff": "score", "p": 1.0,
		"rarity": "common", "cost": 40,
		"color": Color("#c99a6b"),
		"look": {"eyes": "dot", "beak": "short", "wings": true},
		"desc": "成群的小麻雀，空區最便宜的碰撞件。撞一次 +5 分、連擊 +1，鋪得越密撞得越多。",
	},
	"parrot": {
		"name": "鸚鵡", "tag": "鸚", "cat": CAT_SCORE, "region": "sky", "layer": 1, "w": 2, "h": 2, "shape": "badge",
		"r": 40.0, "bounce": 0.7, "pts": 5, "combo": 3, "eff": "score", "p": 1.0,
		"rarity": "rare", "cost": 150,
		"color": Color("#4fd17a"),
		"look": {"eyes": "dot", "beak": "hook", "crest": Color("#ff5a5a")},
		"desc": "愛學舌的鸚鵡：一撞連擊 +3。連擊倍率是全局的，越早撞到越划算。",
	},
	"woodpecker": {
		"name": "啄木鳥", "tag": "啄", "cat": CAT_BUMPER, "region": "sky", "layer": 1, "w": 1, "h": 1, "shape": "badge",
		"r": 19.0, "bounce": 0.55, "kick": 430.0, "pts": 6, "combo": 2, "eff": "kick", "p": 1.0,
		"rarity": "rare", "cost": 170,
		"color": Color("#3d3a52"),
		"look": {"eyes": "dot", "beak": "long", "crest": Color("#ff4d4d")},
		"desc": "叩叩叩！啄木鳥把撞上來的球用力啄開（額外推力），連擊 +2，適合塞在狹縫把球踢回盤面。",
	},
	"hummingbird": {
		"name": "蜂鳥", "tag": "蜂", "cat": CAT_MACHINE, "region": "sky", "layer": 1, "w": 3, "h": 1, "shape": "rotor",
		"bar_r": 19.0, "r": 0.0, "bounce": 0.52, "pts": 7, "combo": 2, "eff": "rotor", "p": 1.0,
		"spin": 1.0, "rarity": "rare", "cost": 160,
		"color": Color("#46c7b8"),
		"look": {"eyes": "dot", "beak": "long"},
		"desc": "翅膀拍得太快變成一圈殘影的蜂鳥（3 格長、持續旋轉）。撞到連擊 +2，並把球往切線方向甩出去。",
	},
	"peacock": {
		"name": "孔雀", "tag": "雀屏", "cat": CAT_SCORE, "region": "sky", "layer": 1, "w": 2, "h": 2, "shape": "badge",
		"r": 40.0, "bounce": 0.55, "pts": 3, "combo": 1, "eff": "mult", "p": 1.0,
		"mult_step": 1.18,
		"rarity": "rare", "cost": 180,
		"color": Color("#3f7fd9"),
		"look": {"eyes": "dot", "beak": "short", "fan": true},
		"desc": "孔雀開屏：撞到後這顆球的總分 ×1.18（同一隻對同一顆球只算一次，倍率上限 ×2.2）。",
	},
	"bat": {
		"name": "蝙蝠", "tag": "蝠", "cat": CAT_FIXED, "region": "sky", "layer": 1, "w": 2, "h": 2, "shape": "poly",
		"poly": [Vector2(0, -1), Vector2(1, 1), Vector2(-1, 1)],
		"r": 0.0, "bounce": 1.0, "pts": 9, "combo": 2, "eff": "score", "p": 1.0,
		"rarity": "rare", "cost": 140,
		"color": Color("#6b5a8e"),
		"look": {"eyes": "dot", "ears": "pointy"},
		"desc": "張開雙翼的蝙蝠，像一座三角尖：把球分向左右兩側，連擊 +2，適合擺在球道分流口。",
	},
	"eagle": {
		"name": "老鷹", "tag": "鷹", "cat": CAT_SPECIAL, "region": "sky", "layer": 2, "w": 3, "h": 3, "shape": "field",
		"r": 118.0, "bounce": 0.0, "pts": 0, "combo": 0, "eff": "magnet", "p": 1500.0,
		"rarity": "rare", "cost": 200,
		"color": Color("#a0703c"),
		"look": {"eyes": "dot", "beak": "hook", "wings": true},
		"desc": "在空中盤旋的老鷹（光環，不碰撞）：附近的球會被牠吸過去，整條球路都被拉彎。",
	},
	"owl": {
		"name": "貓頭鷹", "tag": "鴞", "cat": CAT_AUX, "region": "sky", "layer": 2, "w": 3, "h": 3, "shape": "field",
		"r": 0.0, "bounce": 0.0, "pts": 0, "combo": 0, "eff": "focus", "p": 1.8,
		"rarity": "rare", "cost": 220,
		"color": Color("#c3a0ff"),
		"look": {"eyes": "big", "ears": "tuft", "beak": "short"},
		"desc": "夜視的貓頭鷹（光環）：被牠盯住、與牠重疊的動物分數 ×1.8。蓋在鸚鵡或孔雀上最強。",
	},
	"geese": {
		"name": "雁群", "tag": "雁", "cat": CAT_FIELD, "region": "sky", "layer": 0, "w": 3, "h": 1, "shape": "field",
		"r": 0.0, "bounce": 0.0, "pts": 0, "combo": 2, "eff": "accel", "p": 1.0,
		"rarity": "common", "cost": 90,
		"color": Color("#63e6ff"),
		"look": {"flock": 3, "beak": "short"},
		"desc": "排成人字的雁群帶起順風：球穿過時往下加速、連擊 +2。",
	},

	# ================= 陸：陸地動物（第 10..27 列） =================
	"hedgehog": {
		"name": "刺蝟", "tag": "蝟", "cat": CAT_FIXED, "region": "land", "layer": 1, "w": 1, "h": 1, "shape": "circle",
		"r": 19.0, "bounce": 0.72, "pts": 5, "combo": 1, "eff": "score", "p": 1.0,
		"rarity": "common", "cost": 40,
		"color": Color("#b08a64"),
		"look": {"eyes": "dot", "spikes": 9},
		"desc": "縮成刺球的刺蝟，陸區最便宜的碰撞件。撞一次 +5 分、連擊 +1。",
	},
	"armadillo": {
		"name": "犰狳", "tag": "狳", "cat": CAT_FIXED, "region": "land", "layer": 1, "w": 1, "h": 1, "shape": "circle",
		"r": 27.0, "bounce": 0.85, "pts": 13, "combo": 1, "eff": "score", "p": 1.0,
		"rarity": "common", "cost": 60,
		"color": Color("#b9a48a"),
		"look": {"eyes": "dot", "shell": "band"},
		"desc": "縮成一顆硬球的犰狳：又粗又彈，+13 分，球路容易被彈歪。",
	},
	"turtle": {
		"name": "烏龜", "tag": "龜", "cat": CAT_FIXED, "region": "land", "layer": 1, "w": 3, "h": 1, "shape": "rect",
		"bar_r": 13.0, "r": 0.0, "bounce": 0.70, "pts": 9, "combo": 1, "eff": "score", "p": 1.0,
		"rarity": "common", "cost": 60,
		"color": Color("#6fae5a"),
		"look": {"eyes": "dot", "shell": "hex"},
		"desc": "趴得扁扁的烏龜，硬殼像一塊 3 格長的平板。+9 分，擋球兼導流，轉 90° 就變直的。",
	},
	"rhino": {
		"name": "犀牛", "tag": "犀", "cat": CAT_FIXED, "region": "land", "layer": 1, "w": 2, "h": 2, "shape": "poly",
		"poly": [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1)],
		"r": 0.0, "bounce": 0.92, "pts": 6, "combo": 1, "eff": "score", "p": 1.0,
		"rarity": "common", "cost": 70,
		"color": Color("#9aa3b5"),
		"look": {"eyes": "dot", "horn": true},
		"desc": "犀牛的斜角：2×2 直角三角形，把球往單一方向帶，旋轉 90° 就能換方向。",
	},
	"snake": {
		"name": "蛇", "tag": "蛇", "cat": CAT_FIXED, "region": "land", "layer": 1, "w": 2, "h": 2, "shape": "arc",
		"arc": {"r0": 0.52, "r1": 1.0, "deg": 150.0},
		"r": 0.0, "bounce": 0.96, "pts": 8, "combo": 2, "eff": "score", "p": 1.0,
		"rarity": "rare", "cost": 150,
		"color": Color("#8cc63f"),
		"look": {"eyes": "dot", "scales": true},
		"desc": "盤成一彎的蛇：凹面把球順著弧線甩出去，旋轉決定往哪邊掃。",
	},
	"kangaroo": {
		"name": "袋鼠", "tag": "袋", "cat": CAT_BUMPER, "region": "land", "layer": 1, "w": 2, "h": 1, "shape": "rect",
		"bar_r": 14.0, "r": 0.0, "bounce": 1.35, "kick": 620.0, "pts": 10, "combo": 1, "eff": "kick", "p": 1.0,
		"rarity": "rare", "cost": 190,
		"color": Color("#d9894a"),
		"look": {"eyes": "dot", "ears": "pointy"},
		"desc": "後腿一蹬的袋鼠：反彈係數最高、還額外彈射，撞一次就被踢很遠，用來把球送進指定區域。",
	},
	"monkey": {
		"name": "猴子", "tag": "猴", "cat": CAT_MACHINE, "region": "land", "layer": 1, "w": 3, "h": 1, "shape": "rotor",
		"bar_r": 13.0, "r": 0.0, "bounce": 0.60, "pts": 9, "combo": 2, "eff": "swing", "p": 1.0,
		"spin": 1.0, "swing_amp": 42.0, "swing_speed": 2.4, "rarity": "epic", "cost": 210,
		"color": Color("#a8703f"),
		"look": {"eyes": "dot", "ears": "round", "tail": "curl"},
		"desc": "抓著藤蔓盪來盪去的猴子（3 格長）。擺動時把球掃向兩側，撞到額外彈射並 +9 分。",
	},
	"hamster": {
		"name": "倉鼠", "tag": "鼠", "cat": CAT_MACHINE, "region": "land", "layer": 1, "w": 2, "h": 2, "shape": "rotor",
		"bar_r": 15.0, "blades": 2, "r": 0.0, "bounce": 0.70, "pts": 8, "combo": 2, "eff": "wheel", "p": 1.0,
		"spin": 1.0, "rarity": "epic", "cost": 200,
		"color": Color("#f2b36b"),
		"look": {"eyes": "dot", "ears": "round", "whiskers": true},
		"desc": "拚命跑滾輪的倉鼠（2×2）。十字滾輪持續轉，撞到 +8 分、連擊 +2，還會沿切線帶球。",
	},
	"lion": {
		"name": "獅子", "tag": "獅", "cat": CAT_SCORE, "region": "land", "layer": 1, "w": 2, "h": 2, "shape": "badge",
		"r": 38.0, "bounce": 0.62, "pts": 18, "combo": 1, "eff": "score", "p": 1.0,
		"rarity": "rare", "cost": 180,
		"color": Color("#f0b23c"),
		"look": {"eyes": "dot", "mane": true, "ears": "round"},
		"desc": "萬獸之王：撞一次 +18 分。擺在球路交會處，一顆球能撞好幾次。",
	},
	"rabbit": {
		"name": "兔子", "tag": "兔", "cat": CAT_SPECIAL, "region": "land", "layer": 1, "w": 2, "h": 2, "shape": "badge",
		"r": 40.0, "bounce": 0.72, "pts": 10, "combo": 1, "eff": "split", "p": 0.6,
		"rarity": "epic", "cost": 260,
		"color": Color("#f4eee4"),
		"look": {"eyes": "dot", "ears": "long", "whiskers": true},
		"desc": "一窩接一窩生的兔子：撞到時 60% 機率分裂出分身球（分身最多再分 2 層，場上最多 6 顆）。",
	},
	"mole": {
		"name": "鼴鼠", "tag": "鼴", "cat": CAT_SPECIAL, "region": "land", "layer": 1, "w": 2, "h": 2, "shape": "badge",
		"r": 36.0, "bounce": 0.30, "pts": 12, "combo": 2, "eff": "portal", "p": 1.0,
		"rarity": "legend", "cost": 320,
		"color": Color("#5b4a5e"),
		"look": {"eyes": "sleepy", "whiskers": true, "claws": true},
		"desc": "會挖地道的鼴鼠：球撞進洞裡，從另一隻鼴鼠的洞鑽出來（只有一隻時隨機冒出），逃離死角最好用。",
	},
	"snail": {
		"name": "蝸牛", "tag": "蝸", "cat": CAT_FIELD, "region": "land", "layer": 0, "w": 3, "h": 1, "shape": "field",
		"r": 0.0, "bounce": 0.0, "pts": 0, "combo": 0, "eff": "decel", "p": 1.0,
		"rarity": "common", "cost": 90,
		"color": Color("#c9b7ff"),
		"look": {"eyes": "sleepy", "shell": "spiral"},
		"desc": "蝸牛爬過留下的黏液帶：球穿過時速度剩 62%，讓它在這區多撞幾隻動物。",
	},

	# ================= 海：海洋動物（第 28..37 列） =================
	"urchin": {
		"name": "海膽", "tag": "膽", "cat": CAT_FIXED, "region": "sea", "layer": 1, "w": 1, "h": 1, "shape": "circle",
		"r": 19.0, "bounce": 0.72, "pts": 5, "combo": 1, "eff": "score", "p": 1.0,
		"rarity": "common", "cost": 40,
		"color": Color("#7a4fa0"),
		"look": {"eyes": "dot", "spikes": 12},
		"desc": "滿身是刺的海膽，海區最便宜的碰撞件。撞一次 +5 分、連擊 +1。",
	},
	"crab": {
		"name": "螃蟹", "tag": "蟹", "cat": CAT_SCORE, "region": "sea", "layer": 1, "w": 2, "h": 1, "shape": "rect",
		"bar_r": 19.0, "r": 0.0, "bounce": 0.62, "pts": 16, "combo": 1, "eff": "score", "p": 1.0,
		"rarity": "epic", "cost": 220,
		"color": Color("#ff6b4a"),
		"look": {"eyes": "dot", "claws": true},
		"desc": "橫著走的螃蟹，舉著兩隻大螯：一撞 +16 分，橫擺在落點上方最好用。",
	},
	"dolphin": {
		"name": "海豚", "tag": "豚", "cat": CAT_BUMPER, "region": "sea", "layer": 1, "w": 2, "h": 2, "shape": "badge",
		"r": 34.0, "bounce": 0.6, "pts": 8, "combo": 2, "eff": "leap", "p": 1.0,
		"leap": 780.0,
		"rarity": "epic", "cost": 220,
		"color": Color("#5fa8d3"),
		"look": {"eyes": "dot", "fins": true},
		"desc": "躍出水面的海豚：撞到時把球往上拋回陸區（同一隻對同一顆球只拋一次），讓快落地的球再撞一輪。",
	},
	"sardine": {
		"name": "沙丁魚群", "tag": "魚", "cat": CAT_FIELD, "region": "sea", "layer": 0, "w": 2, "h": 1, "shape": "field",
		"r": 0.0, "bounce": 0.0, "pts": 0, "combo": 1, "eff": "boost", "p": 1.0,
		"mult_step": 1.10,
		"rarity": "rare", "cost": 170,
		"color": Color("#ffd166"),
		"look": {"flock": 4, "fins": true},
		"desc": "閃閃發亮的沙丁魚群：球穿過時這顆球的總分 ×1.10（上限 ×2.2），不用撞也會生效。",
	},
	"clam": {
		"name": "蛤蜊", "tag": "蛤", "cat": CAT_POCKET, "region": "sea", "layer": 0, "w": 2, "h": 1, "shape": "zone",
		"r": 0.0, "bounce": 0.0, "pts": 90, "combo": 0, "eff": "pocket", "p": 1.0,
		"pocket_mult": 1.0,
		"rarity": "common", "cost": 60,
		"color": Color("#4fd6c0"),
		"look": {"eyes": "dot"},
		"desc": "張開殼的蛤蜊（2 格寬洞口）：球落在這裡額外 +90 分。",
	},
	"starfish": {
		"name": "海星", "tag": "星", "cat": CAT_POCKET, "region": "sea", "layer": 0, "w": 2, "h": 1, "shape": "zone",
		"r": 0.0, "bounce": 0.0, "pts": 60, "combo": 0, "eff": "pocket_copy",
		"pocket_mult": 1.0,
		"rarity": "epic", "cost": 260,
		"color": Color("#ff9e6b"),
		"look": {"eyes": "dot"},
		"desc": "斷了腳還能再長的海星（2 格寬洞口）：球進洞後再生出一顆分身球從上方落下（分身最多 2 層，場上最多 6 顆）。",
	},
	"eel": {
		"name": "電鰻", "tag": "鰻", "cat": CAT_POCKET, "region": "sea", "layer": 0, "w": 2, "h": 1, "shape": "zone",
		"r": 0.0, "bounce": 0.0, "pts": 140, "combo": 0, "eff": "pocket_chain", "p": 1.0,
		"pocket_mult": 1.5,
		"rarity": "rare", "cost": 180,
		"color": Color("#c3a0ff"),
		"look": {"eyes": "dot"},
		"desc": "會放電的電鰻（2 格寬洞口）：+140 分、總分 ×1.5，電流讓連擊 +6 繼續滾倍率。",
	},
	"whale": {
		"name": "鯨魚", "tag": "鯨", "cat": CAT_POCKET, "region": "sea", "layer": 0, "w": 3, "h": 1, "shape": "zone",
		"r": 0.0, "bounce": 0.0, "pts": 160, "combo": 0, "eff": "pocket", "p": 1.0,
		"pocket_mult": 2.0,
		"rarity": "legend", "cost": 320,
		"color": Color("#ffc857"),
		"look": {"eyes": "dot", "fins": true},
		"desc": "張大嘴的鯨魚（3 格寬洞口）：球落進嘴裡，整顆球總分 ×2，再加 160 分。",
	},

	# ================= 場地：不是卡片，每關開局撒在盤面上 =================
	"stone": {
		"name": "石頭", "tag": "石", "cat": CAT_FIXED, "region": "any", "layer": 1, "w": 1, "h": 1, "shape": "circle",
		"r": 19.0, "bounce": 0.72, "pts": 5, "combo": 1, "eff": "score", "p": 1.0,
		"wild": true, "rarity": "common", "cost": 0,
		"color": Color("#a9b8cd"),
		"desc": "場地上的石頭：每關開局撒在盤面，會被撞碎（耐久 4），動物可以直接蓋上去取代它。",
	},
}


# ===== 起始流派（三套起始牌庫；每套都有空／陸／海各一隻便宜碰撞件） =====
const SCHOOLS := [
	{
		"id": "nail", "name": "群獸流", "tag": "密度",
		"desc": "開局是麻雀、刺蝟、海膽各 1 隻＋3 隻犰狳＋2 頭犀牛：靠便宜的小動物鋪密度，用碰撞次數換分。",
		"color": Color("#dbe7f5"),
		"deck": [
			"sparrow", "hedgehog", "urchin",
			"armadillo", "armadillo", "armadillo",
			"rhino", "rhino",
		],
	},
	{
		"id": "split", "name": "繁殖流", "tag": "增殖",
		"desc": "開局是 1 隻兔子＋麻雀、刺蝟、海膽各 1 隻＋1 隻啄木鳥：先把兔子擺在球路交會處，生出分身。",
		"color": Color("#8ee6c8"),
		"deck": [
			"rabbit",
			"sparrow", "hedgehog", "urchin",
			"woodpecker",
		],
	},
	{
		"id": "mult", "name": "王者流", "tag": "倍數",
		"desc": "開局是 2 頭獅子＋2 隻孔雀＋麻雀、刺蝟、海膽各 1 隻：每一分都靠倍率放大，動物少但單次很痛。",
		"color": Color("#ffd166"),
		"deck": [
			"lion", "lion",
			"peacock", "peacock",
			"sparrow", "hedgehog", "urchin",
		],
	},
]


static var _scaled: Dictionary = {}


# 零件資料的 w,h 是以「設計格」為單位；實際盤面用 G.GS 倍密度，
# 這裡統一把 w,h 乘上密度，其他模組照舊用 d["w"], d["h"] 就好。
static func def(id: String) -> Dictionary:
	if G.GS <= 1:
		return PARTS.get(id, PARTS["stone"])
	if _scaled.is_empty():
		for k in PARTS.keys():
			var src: Dictionary = PARTS[k]
			var d := src.duplicate(true)
			d["w"] = maxi(1, int(src.get("w", 1)) * G.GS)
			d["h"] = maxi(1, int(src.get("h", 1)) * G.GS)
			_scaled[k] = d
	return _scaled.get(id, _scaled["stone"])


static func layer_of(id: String) -> int:
	return int(def(id)["layer"])


# 區域：資料沒填就當 any
static func region_of(id: String) -> String:
	return String(def(id).get("region", "any"))


static func region_info(region: String) -> Dictionary:
	return REGIONS.get(region, REGIONS["any"])


static func region_color(id: String) -> Color:
	return region_info(region_of(id))["color"]


# 區域可以放的列範圍 [r0, r1)（實際列）
static func region_rows_of(region: String) -> Vector2i:
	match region:
		"sky":
			return Vector2i(0, G.REGION_SKY_END * G.GS)
		"land":
			return Vector2i(G.REGION_SKY_END * G.GS, G.REGION_SEA_START * G.GS)
		"sea":
			return Vector2i(G.REGION_SEA_START * G.GS, G.ROWS)
	return Vector2i(0, G.ROWS)


static func region_rows(id: String) -> Vector2i:
	return region_rows_of(region_of(id))


# 佔格的列範圍 [cy, cy+h) 是否完全落在這隻動物的區域裡
static func region_fits(id: String, cy: int, h: int) -> bool:
	var rr := region_rows(id)
	return cy >= rr.x and cy + h <= rr.y


# 列 cy 屬於哪一區
static func region_at_row(cy: int) -> String:
	for rg in REGION_ORDER:
		var rr := region_rows_of(String(rg))
		if cy >= rr.x and cy < rr.y:
			return String(rg)
	return "any"


# 可以當卡片的動物（排除場地石頭），商店與圖鑑用
static func card_ids() -> Array:
	var out: Array = []
	for k in PARTS.keys():
		if not bool(PARTS[k].get("wild", false)):
			out.append(String(k))
	return out


static func pocket_mult(id: String) -> float:
	return float(def(id).get("pocket_mult", 1.0))


static func deck_for(school_id: String) -> Array:
	for s in SCHOOLS:
		if String(s["id"]) == school_id:
			return (s["deck"] as Array).duplicate()
	return (SCHOOLS[0]["deck"] as Array).duplicate()
static func school_def(school_id: String) -> Dictionary:
	for s in SCHOOLS:
		if String(s["id"]) == school_id:
			return s
	return SCHOOLS[0]