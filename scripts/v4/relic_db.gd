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
#       （v4.67 追加）
#         pts_mul       夥伴被撞時的聲勢 ×(1+N)（score_mgr.hit）
#         mult_cap      倍率上限 BALL_MULT_CAP +N（score.mult_cap）
#         dispatch_start 每關第 1 隻小豬的派遣點 +N；dispatch_cap 派遣點上限 +N
#         slow_resist   吸震墊、黏鼠板的減速只吃 (1-N)（ball_mgr._hazard_effect）
#         chip_add      撞鐵樁、園方設施的耐久傷害 +N（ball_mgr）
#         charge_mul／charge_combo 衝撞類甩出速度 ×(1+N)／接力 +N（ball_mgr）
#         seal_less     魔王關終點站封條少 N 張（game._roll_boss）
#         stone_coins   撞碎鐵樁 +N 代幣；coin_mul 撿到的代幣 ×(1+N)
#         reroll_off    翻垃圾桶便宜 N 代幣；sell_half >0：送走夥伴手續費減半
#   on／eff／val／cap  事件型：on 指定掛勾（level_start／land／level_clear），eff 指定效果，依 eff 分派
#         paint_low       開局把倍率最低的一格終點站漆成 val
#         paint_high      開局把倍率最高的一格終點站 +val
#         land_pts        每隻小豬落進終點站 +val 聲勢（算進 extra，再乘倍率）
#         boss_land_mul   落地倍率 ×(1 + val × 已打倒的魔王數)
#         miss_save       每關 1 次：沒進終點站的小豬改算 ×val 格（ball_mgr._settle 問 host）
#         last_mult       （ball_begin）每關最後 1 隻小豬起始倍率 ×(1+val)
#         combo_mult      （hit）一投的接力達 min 時倍率 ×(1+val)，每投一次
#         crowd_pts       （split）機台上同時有 ≥ min 隻小豬時，每隻 +val 聲勢，每投一次
#         thin_deck_pts   （flat）牌組 ≤ min 張時，夥伴被撞 +val
#         scar_pts        （flat）本場每有 1 隻小豬沒進站，夥伴被撞 +val（最多 cap）
#         herd_pts        （flat）機台上 region 夥伴 ≥ min 隻時，該區夥伴被撞 +val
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
		"on": "land", "eff": "land_pts", "val": 35.0, "pop": "+35", "schools": ["nail", "split"],
		"desc": "每隻小豬落進終點站時 +35 聲勢（再乘倍率）。",
		"line": "「一喊全園都聽得到。」",
	},
	# ---------- 傳說（只在第 6 關魔王三選一） ----------
	"office_key": {
		"name": "園長辦公室鑰匙", "rar": "legend", "price": 240, "icon": "key", "color": Color("#ffd23f"),
		"mods": {"balls": 1}, "pop": "+1 隻", "schools": [],
		"desc": "每關多 1 隻小豬（5 → 6 隻，宵禁 3 → 4 隻）",
		"line": "「猴子偷過一次被沒收，這次搶回來了。」",
	},
	# ---------- 普通（v4.67） ----------
	"lost_found": {
		"name": "失物招領箱", "rar": "common", "price": 45, "icon": "box", "color": Color("#d9a35b"),
		"mods": {"stone_coins": 3}, "pop": "+3 代幣", "schools": ["nail"],
		"desc": "撞碎園方鐵樁時 +3 代幣。",
		"line": "「箱子裡全是遊客掉的零錢。」",
	},
	"nonslip_sock": {
		"name": "止滑襪", "rar": "common", "price": 40, "icon": "sock", "color": Color("#9fe0a8"),
		"mods": {"slow_resist": 0.5}, "pop": "止滑！", "schools": [],
		"desc": "吸震墊、黏鼠板的減速效果只剩一半。",
		"line": "「紀念品店的嬰兒襪，剛好套在小豬腳上。」",
	},
	"small_cage": {
		"name": "拆下來的小籠子", "rar": "common", "price": 45, "icon": "cage", "color": Color("#8c96ad"),
		"on": "flat", "eff": "thin_deck_pts", "min": 8, "val": 2.0, "pop": "+2", "schools": ["mult"],
		"desc": "牌組 8 張以下時，夥伴被撞 +2 聲勢。",
		"line": "「籠子越小越氣，越氣越有力。」",
	},
	"last_ticket": {
		"name": "末班車票", "rar": "common", "price": 45, "icon": "ticket", "color": Color("#ffb347"),
		"on": "ball_begin", "eff": "last_mult", "val": 0.25, "pop": "×1.25", "schools": ["mult"],
		"desc": "每關最後 1 隻小豬的起始倍率 ×1.25。",
		"line": "「末班車，不搭就沒了。」",
	},
	"name_tag": {
		"name": "員工名牌", "rar": "common", "price": 50, "icon": "tag", "color": Color("#5fb0e8"),
		"mods": {"dispatch_start": 1}, "pop": "+1 派遣", "schools": [],
		"desc": "每關第 1 隻小豬的派遣點 +1。",
		"line": "「掛上名牌，冒充飼育員混進後台。」",
	},
	"scar_badge": {
		"name": "傷疤徽章", "rar": "common", "price": 40, "icon": "scar", "color": Color("#e86a6a"),
		"on": "flat", "eff": "scar_pts", "val": 1.0, "cap": 8, "pop": "+傷疤", "schools": [],
		"desc": "這場每有 1 隻小豬沒進終點站，之後夥伴被撞 +1 聲勢（最多 +8）。",
		"line": "「越挫越勇，疤痕就是勳章。」",
	},
	# ---------- 少見（v4.67） ----------
	"relay_baton": {
		"name": "接力棒", "rar": "uncommon", "price": 90, "icon": "baton", "color": Color("#ff6b5a"),
		"on": "hit", "eff": "combo_mult", "min": 12, "val": 0.2, "pop": "×1.2", "schools": ["nail"],
		"desc": "一投的接力達到 12 時，倍率 ×1.2（每投一次）。",
		"line": "「運動會的接力棒，這次傳給小豬。」",
	},
	"herd_flag": {
		"name": "草原旗幟", "rar": "uncommon", "price": 95, "icon": "flag", "color": Color("#7cc96a"),
		"on": "flat", "eff": "herd_pts", "region": "land", "min": 6, "val": 4.0, "pop": "+4", "schools": ["nail"],
		"desc": "機台上陸地夥伴 6 隻以上時，陸地夥伴被撞 +4 聲勢。",
		"line": "「插在草原區的抗爭旗，大家看到就來了。」",
	},
	"hoof_stamp": {
		"name": "象腳印章", "rar": "uncommon", "price": 90, "icon": "stamp", "color": Color("#9aa7b8"),
		"mods": {"charge_mul": 0.15, "charge_combo": 1}, "pop": "衝！", "schools": ["nail"],
		"desc": "大象、犀牛、蝙蝠甩出小豬的速度 ×1.15，並 +1 接力。",
		"line": "「遊客集章本上的大象章，蓋下去就是一腳。」",
	},
	"box_cutter": {
		"name": "美工刀", "rar": "uncommon", "price": 80, "icon": "cutter", "color": Color("#ffd23f"),
		"mods": {"seal_less": 1}, "pop": "割！", "schools": [],
		"desc": "魔王關的終點站封條少 1 張。",
		"line": "「割封條專用，園方的膠帶一劃就開。」",
	},
	"bolt_cutter": {
		"name": "鐵剪", "rar": "uncommon", "price": 85, "icon": "pliers", "color": Color("#e8273a"),
		"mods": {"chip_add": 1}, "pop": "剪！", "schools": [],
		"desc": "撞園方鐵樁、園方設施時多削 1 點耐久。",
		"line": "「維修部的鐵剪，剪過柵欄也剪過園長的領帶。」",
	},
	"member_card": {
		"name": "阿撿的會員卡", "rar": "uncommon", "price": 80, "icon": "card", "color": Color("#b58bff"),
		"mods": {"reroll_off": 10, "sell_half": 1}, "pop": "熟客價", "schools": [],
		"desc": "翻垃圾桶便宜 10 代幣，送走夥伴的手續費減半。",
		"line": "「熟客價，別說出去。」",
	},
	"extra_bowl": {
		"name": "多一個飯碗", "rar": "uncommon", "price": 100, "icon": "bowl", "color": Color("#f0c987"),
		"mods": {"dispatch_cap": 1}, "pop": "+1 上限", "schools": ["split"],
		"desc": "派遣點上限 +1。",
		"line": "「多一個碗，就能多叫一個夥伴來吃飯。」",
	},
	# ---------- 稀有（v4.67） ----------
	"swivel_chair": {
		"name": "園長的旋轉椅", "rar": "rare", "price": 160, "icon": "chair", "color": Color("#7b4bd8"),
		"mods": {"mult_cap": 0.4}, "pop": "上限 ×2.6", "schools": ["mult"],
		"desc": "倍率上限 ×2.2 → ×2.6。",
		"line": "「從辦公室偷出來的，坐上去轉三圈就想當老大。」",
	},
	"family_photo": {
		"name": "全家福", "rar": "rare", "price": 150, "icon": "photo", "color": Color("#8ee6c8"),
		"on": "split", "eff": "crowd_pts", "min": 4, "val": 30.0, "pop": "全家 +30", "schools": ["split"],
		"desc": "機台上同時有 4 隻以上小豬時，每隻 +30 聲勢（每投一次）。",
		"line": "「兔媽媽說：一家人就是要整整齊齊。」",
	},
	"life_ring": {
		"name": "救生圈", "rar": "rare", "price": 150, "icon": "ring", "color": Color("#ff5a4e"),
		"on": "miss", "eff": "miss_save", "val": 0.5, "pop": "救起來！", "schools": [],
		"desc": "每關 1 次：沒進終點站的小豬，改算落在 ×0.5 的格子。",
		"line": "「水族館的救生圈，掉下去也撈得回來。」",
	},
	"wishing_coin": {
		"name": "許願池硬幣", "rar": "rare", "price": 140, "icon": "coin", "color": Color("#ffcf3a"),
		"on": "level_start", "eff": "paint_high", "val": 0.5, "pop": "+0.5", "schools": ["mult"],
		"desc": "每關開局，倍率最高的那格終點站再 +0.5。",
		"line": "「從許願池撈起來的，願望是園長滾蛋。」",
	},
	"petition": {
		"name": "連署書", "rar": "rare", "price": 150, "icon": "scroll", "color": Color("#f6e7c1"),
		"on": "land", "eff": "boss_land_mul", "val": 0.06, "pop": "連署", "schools": [],
		"desc": "每打倒一個魔王，之後小豬落地的聲勢 +6%。",
		"line": "「打倒一個主管就多一頁簽名。」",
	},
	# ---------- 傳說（v4.67） ----------
	"golden_trough": {
		"name": "金飼料盆", "rar": "legend", "price": 240, "icon": "trough", "color": Color("#ffd23f"),
		"mods": {"pts_mul": 0.2}, "pop": "×1.2", "schools": [],
		"desc": "所有夥伴被撞時的聲勢 ×1.2。",
		"line": "「園長拿來裝自己點心的盆子，現在大家一起吃。」",
	},
	"coin_vault": {
		"name": "園長的金庫", "rar": "legend", "price": 240, "icon": "safe", "color": Color("#c9cede"),
		"mods": {"coin_mul": 1}, "pop": "×2 代幣", "schools": [],
		"desc": "機台上撿到的代幣 ×2。",
		"line": "「門票錢全在這裡，現在是大家的了。」",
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
