extends Node2D

# 把結算排程合成成一條 WAV（音色與遊戲內完全相同，tally_sfx.gd 同一份程式）
#   godot --headless --path . res://tests/tally_wav.tscn -- beats=8 start=7.917 out=shots/x.wav

const TSfx = preload("res://scripts/v4/tally_sfx.gd")


func _ready() -> void:
	var beats := 8
	var start := 0.0
	var out := "user://tally.wav"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("beats="):
			beats = int(a.substr(6))
		elif a.begins_with("start="):
			start = float(a.substr(6))
		elif a.begins_with("out="):
			out = a.substr(4)

	var steps: Array = []
	for i in beats:
		steps.append({"kind": "normal"})
	steps.append({"kind": "pocket"})
	steps.append({"kind": "mult"})
	var sched: Array = TSfx.build_schedule(steps)

	var events: Array = []
	var t := start + 0.26
	for i in beats:
		events.append({"t": t, "tone": "beat", "pitch": float(sched[i]["pitch"])})
		print("EV beat %d t=%.3f pitch=%.3f" % [i, t, float(sched[i]["pitch"])])
		t += float(sched[i]["delay"])
	t += 0.25                      # 跟遊戲一致：連擊播完先停 0.25 秒才落地
	events.append({"t": t, "tone": "land", "pitch": 1.0})
	print("EV land t=%.3f" % t)
	t += float(sched[beats]["delay"])
	events.append({"t": t, "tone": "mult", "pitch": 1.6})
	print("EV mult t=%.3f" % t)
	t += maxf(0.22, float(sched[beats + 1]["delay"]))
	events.append({"t": t, "tone": "big", "pitch": 1.0})
	print("EV big t=%.3f" % t)
	print("EV total=%.3f" % (t + 0.62))

	TSfx.render_preview(out, events)
	print("WAV %s" % out)
	get_tree().quit()
