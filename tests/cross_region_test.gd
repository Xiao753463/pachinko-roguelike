extends SceneTree

# v4.70 跨區動物資料檢查：區域清單、可放列範圍、派遣點、價格、效果摘要
# 用法：godot --headless --path . --script res://tests/cross_region_test.gd

const DB = preload("res://scripts/v4/part_db.gd")
const G = preload("res://scripts/v4/geom.gd")

const IDS := ["croc", "frog", "hermit", "kingfisher", "otter", "duck"]


func _init() -> void:
	print("GS=%d  sky_end=%d  sea_start=%d  rows=%d" % [G.GS, G.REGION_SKY_END, G.REGION_SEA_START, G.ROWS])
	var ok := true
	for id in IDS:
		var d: Dictionary = DB.def(id)
		var rg: Array = DB.regions_of(id)
		var h := int(d["h"])
		var fit := {}
		for region in ["sky", "land", "sea"]:
			var rr: Vector2i = DB.region_rows_of(region)
			var cy := rr.x
			fit[region] = DB.region_fits(id, cy, h)
		print("%s｜%s｜%s｜dp=%d｜cost=%d｜%s｜eff=%s｜%dx%d｜fit 空=%s 陸=%s 海=%s" % [
			id, String(d["name"]), DB.region_label(id), DB.dp(id), int(d["cost"]),
			String(d["rarity"]), String(d["eff"]), int(d["w"]), h,
			str(fit["sky"]), str(fit["land"]), str(fit["sea"])])
		# 期望值：regions 清單裡的每一區都要放得下，不在清單裡的都要放不下
		for region in ["sky", "land", "sea"]:
			var want := rg.has(region)
			if bool(fit[region]) != want:
				ok = false
				print("  !! %s 的 %s 可放性錯了（應為 %s）" % [id, region, str(want)])
	# 卡片清單要有這 6 隻（商店、圖鑑自動取得）
	var cards: Array = DB.card_ids()
	for id in IDS:
		if not cards.has(id):
			ok = false
			print("  !! %s 不在 card_ids() 裡" % id)
	print("CARDS %d  SALES ok=%s" % [cards.size(), str(ok)])
	print("CROSS_REGION_TEST %s" % ("PASS" if ok else "FAIL"))
	quit(0 if ok else 1)