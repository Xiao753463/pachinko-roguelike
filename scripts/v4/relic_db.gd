extends RefCounted

# =====================================================================
# 抗爭道具資料庫（v4.65，規格見 PASSIVES_DESIGN.md、故事見 STORY.md 第 11 節）
#
# 整場起義永久生效的被動道具。新增一件＝在 RELICS 加一筆，不寫 id 分支：
#   name／rar（common 普通・uncommon 少見・rare 稀有・legend 傳說）／price（買價，賣出拿一半）
#   mods  數值修正，game.relic_mod(key) 把持有道具的同名數值加總，各系統在原公式上讀：
#         pts_land／pts_sky／pts_sea  該區域夥伴被撞時，夥伴本身聲勢 +N（score_mgr.hit）
#         combo_start   每隻小豬出發時的接力（game._begin_ball）
#         mult_start    每隻小豬的起始倍率 +N（1 → 1+N）
#         split_decay   援軍小豬每層的保留比例 +N（ball_mgr.ball_value，0.45 → 0.45+N）
#         combo_cap     接力加成上限 +N（score_mgr.combo_mul；最多到 COMBO_CAP_LIMIT）
#         no_drain_pts  >0：電擊柵欄不扣聲勢（接力照扣；ball_mgr._hazard_effect）
#         balls         每關小豬 +N（game._roll_boss）
#   on／eff／val／cap  事件型：on 指定掛勾（level_start／land／level_clear），eff 指定效果，依 eff 分派
#         paint_low       開局把倍率最低的一格終點站漆成 val
#         first_land_pts  每關第 1 隻小豬落進終點站 +val 聲勢（算進 ball_value 的 extra）
#         interest        過關時手上每 val 代幣多給 1 代幣，最多 cap
#   pop   觸發時徽章旁的飄字
#   schools 推薦派系（sim bot 與說明視窗用；空＝通用）
#   icon  徽章圖案（relic_art.gd 依它選畫法）、color 徽章底色
#   desc  效果說明、line 阿撿的一句話
# =====================================================================

const SLOTS_START := 4
const SLOTS_MAX := 6
const SHELF_PRICES := [120, 200]      # 第 5、6 格架子的價錢
const SHOP_SLOTS := 2                 # 補給站道具貨架幾格
const SHOP_SEED_BASE := 9300
const SHOP_SEED_STEP := 41
const LOOT_SEED_BASE := 9100
const LOOT_SEED_STEP := 37
const LOOT_N := 3
const COMBO_CAP_LIMIT := 3.0          # 抗議大聲公最多把接力加成上限放寬到這裡

# 稀有度：補給站出現權重（傳說不販售）與魔王戰利品權重
const RARITIES := ["common", "uncommon", "rare", "legend"]
const SHOP_WEIGHT := {"common": 60, "uncommon": 30, "rare": 10}
const LOOT_WEIGHT := {"common": 50, "uncommon": 35, "rare": 15}
const RAR_NAME := {"common": "普通", "uncommon": "少見", "rare": "稀有", "legend": "傳說"}
const RAR_COLOR := {"common": Color("#c9cede"), "uncommon": Color("#4ecb9a"), "rare": Color("#d81b70"), "legend": Color("#ffd23f")}
const SCHOOL_NAME := {"nail": "群獸流", "split": "繁殖流", "mult": "王者流"}

const RELICS := {
	# ---------- 普通 ----------
	"feed_bucket": {
		"name": "飼料桶", "rar": "common", "price": 50, "icon": "bucket", "color": Color("#c98b4a"),
		"mods": {"pts_land": 2}, "pop": "+2", "schools": ["nail"],
		"desc": "陸地夥伴被撞時，夥伴本身聲勢 +2。",
		"line": "「扣扣藏起來的飼料，我全挖出來了。」",
	},
	"sunshade": {
		"name": "拆下來的遮陽棚", "rar": "common", "price": 45, "icon": "awning", "color": Color("#8fd3ff"),
		"mods": {"pts_sky": 3}, "pop": "+3", "schools": ["split", "mult"],
		"desc": "天空夥伴被撞時，夥伴本身聲勢 +3。",
		"line": "「園長拆掉的遮陽棚，鳥兒拿來當彈床。」",
	},
	"fish_net": {
		"name": "水族館撈網", "rar": "common", "price": 45, "icon": "net", "color": Color("#5b8fd8"),
		"mods": {"pts_sea": 3}, "pop": "+3", "schools": [],
		"desc": "海洋夥伴被撞時，夥伴本身聲勢 +3。",
		"line": "「撈過魚，現在撈小豬。」",
	},
	"opening_ribbon": {
		"name": "開幕彩帶", "rar": "common", "price": 40, "icon": "ribbon", "color": Color("#ff7ac8"),
		"on": "land", "eff": "first_land_pts", "val": 40.0, "pop": "+40", "schools": [],
		"desc": "每關第 1 隻小豬落進終點站時 +40 聲勢（再乘倍率）。",
		"line": "「開幕典禮剩下的彩帶，第一棒就給它剪下去。」",
	},
	"piggy_bank": {
		"name": "園區撲滿", "rar": "common", "price": 55, "icon": "piggy", "color": Color("#ff9bb8"),
		"on": "level_clear", "eff": "interest", "val": 20.0, "cap": 5, "pop": "+代幣", "schools": [],
		"desc": "園區解放時，手上每 20 代幣多 1 代幣（最多 +5）",
		"line": "「撲滿上印著園長的臉，動物們很愛搖它。」",
	},
	"rubber_gloves": {
		"name": "絕緣手套", "rar": "common", "price": 40, "icon": "glove", "color": Color("#ffd23f"),
		"mods": {"no_drain_pts": 1}, "pop": "免疫！", "schools": [],
		"desc": "撞到電擊柵欄不扣聲勢（接力照扣）。",
		"line": "「電鰻說：早說嘛，我就不用一直被偷接。」",
	},
	# ---------- 少見 ----------
	"whistle": {
		"name": "沒收的哨子", "rar": "uncommon", "price": 90, "icon": "whistle", "color": Color("#c9cede"),
		"mods": {"combo_start": 3}, "pop": "接力 3", "schools": ["nail"],
		"desc": "每隻小豬出發時，接力就有 3。",
		"line": "「哨子主任的哨子，現在換動物吹。」",
	},
	"incubator": {
		"name": "育嬰室保溫燈", "rar": "uncommon", "price": 95, "icon": "lamp", "color": Color("#ff8a3d"),
		"mods": {"split_decay": 0.10}, "pop": "保溫", "schools": ["split"],
		"desc": "援軍小豬每層的聲勢從 45% 提高到 55%。",
		"line": "「兔媽媽說：保溫燈開著，寶寶都有精神。」",
	},
	"paper_crown": {
		"name": "紙糊皇冠", "rar": "uncommon", "price": 100, "icon": "crown", "color": Color("#ffd166"),
		"mods": {"mult_start": 0.10}, "pop": "×1.1", "schools": ["mult"],
		"desc": "每隻小豬的起始倍率 ×1.1。",
		"line": "「紀念品店的兒童皇冠，戴上去誰都像明星。」",
	},
	"paint_bucket": {
		"name": "油漆桶", "rar": "uncommon", "price": 85, "icon": "paint", "color": Color("#7b4bd8"),
		"on": "level_start", "eff": "paint_low", "val": 1.0, "pop": "刷成 ×1", "schools": [],
		"desc": "每關開局，把倍率最低的一格終點站漆成 ×1。",
		"line": "「園方自己的油漆，刷掉他們的爛格子剛好。」",
	},
	# ---------- 稀有 ----------
	"protest_horn": {
		"name": "抗議大聲公", "rar": "rare", "price": 160, "icon": "horn", "color": Color("#e8273a"),
		"mods": {"combo_cap": 0.4}, "pop": "上限 ×3", "schools": ["nail", "split"],
		"desc": "接力加成上限 ×2.6 → ×3.0（接力 40 以上才吃得到）",
		"line": "「一喊全園都聽得到。」",
	},
	# ---------- 傳說（只在第 6 關魔王三選一） ----------
	"office_key": {
		"name": "園長辦公室鑰匙", "rar": "legend", "price": 240, "icon": "key", "color": Color("#ffd23f"),
		"mods": {"balls": 1}, "pop": "+1 隻", "schools": [],
		"desc": "每關多 1 隻小豬（5 → 6 隻，宵禁 3 → 4 隻）",
		"line": "「猴子偷過一次被沒收，這次搶回來了。」",
	},
}


static func def(id: String) -> Dictionary:
	return RELICS.get(id, {})


static func ids() -> Array:
	return RELICS.keys()


static func rar(id: String) -> String:
	return String(def(id).get("rar", "common"))


static func mod(id: String, key: String) -> float:
	return float((def(id).get("mods", {}) as Dictionary).get(key, 0.0))


static func price(id: String) -> int:
	return int(def(id).get("price", 0))


# 賣回給阿撿：買價的一半（無條件捨去）
static func sell_price(id: String) -> int:
	return price(id) / 2


# 依權重抽稀有度（weights：rar → 權重）
static func roll_rar(rng: RandomNumberGenerator, weights: Dictionary) -> String:
	var total := 0
	for k in weights:
		total += int(weights[k])
	var r := rng.randi_range(1, maxi(1, total))
	for k in RARITIES:
		if not weights.has(k):
			continue
		r -= int(weights[k])
		if r <= 0:
			return String(k)
	return "common"


# 從 pool（id 陣列）中抽一件稀有度為 rr 的；沒有就從 fallback 稀有度清單裡抽（照順序找）
static func pick(rng: RandomNumberGenerator, pool: Array, rr: String, fallback: Array) -> String:
	for want in [rr] + fallback:
		var cand: Array = []
		for id in pool:
			if rar(String(id)) == String(want):
				cand.append(String(id))
		if not cand.is_empty():
			cand.sort()
			return String(cand[rng.randi_range(0, cand.size() - 1)])
	return ""


# 補給站道具貨架：SHOP_SLOTS 件，不重複、不賣已持有的、不賣傳說
static func roll_shop(rng: RandomNumberGenerator, owned: Array) -> Array:
	var pool: Array = []
	for id in RELICS:
		if rar(String(id)) != "legend" and not owned.has(String(id)):
			pool.append(String(id))
	var out: Array = []
	for i in SHOP_SLOTS:
		var id := pick(rng, pool, roll_rar(rng, SHOP_WEIGHT), ["common", "uncommon", "rare"])
		if id == "":
			break
		out.append(id)
		pool.erase(id)
	return out


# 魔王戰利品：LOOT_N 件不重複、排除已持有。
#   第 6 關起（lv >= 2×boss_every）第 1 件保證稀有以上，而且傳說只在這一關出現。
static func roll_loot(lv: int, owned: Array, boss_every: int = 3) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = LOOT_SEED_BASE + lv * LOOT_SEED_STEP
	var late := lv >= 2 * boss_every
	var pool: Array = []
	for id in RELICS:
		var r := rar(String(id))
		if owned.has(String(id)):
			continue
		if r == "legend" and not late:
			continue
		pool.append(String(id))
	var out: Array = []
	if late:
		# 保證 1 件稀有以上：稀有、傳說各半
		var want := "legend" if rng.randf() < 0.5 else "rare"
		var g := pick(rng, pool, want, ["legend", "rare"] if want == "rare" else ["rare"])
		if g != "":
			out.append(g)
			pool.erase(g)
	# 其餘照權重（傳說不靠權重出現，只走上面的保證格）
	var normal: Array = []
	for id in pool:
		if rar(String(id)) != "legend":
			normal.append(String(id))
	while out.size() < LOOT_N and not normal.is_empty():
		var id := pick(rng, normal, roll_rar(rng, LOOT_WEIGHT), ["uncommon", "common", "rare"])
		if id == "":
			break
		out.append(id)
		normal.erase(id)
	return out
