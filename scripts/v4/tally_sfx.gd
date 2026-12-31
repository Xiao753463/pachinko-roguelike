extends RefCounted

# v7.2 結算音效：全部程序合成（不新增任何音檔，Web 匯出也不會變肥）
#   - 每拍「叮」用同一段鐘聲，靠 pitch_scale 爬音（＝音調隨拍數升高）
#   - 落地「咚」、倍率「鏘」、總分爆開「噹——」各有自己的音色
#   - 節奏排程 build_schedule() 依 hit_log 產生 {delay, pitch, play_sfx}

const RATE := 22050            # 取樣率（mono、16-bit；檔案小、Web 也吃得動）

const T0 := 0.35               # 初始間隔（秒）：第一、二隻動物要看得清楚
const DECAY := 0.78            # 每拍加速係數：0.78 才有明顯「前慢後快」
const T_MIN := 0.06            # 單拍最短間隔：再短就會跟音效糊在一起
const MAX_TOTAL := 2.40        # 單顆球純回放總時間上限
const MAX_SEMITONES := 18      # 音調爬升上限（半音）


# ============================ 排程 ============================
## 傳入 hit_log 陣列（每筆可有 kind: normal / special / mult / pocket），回傳每一拍的 {delay, pitch, play_sfx}
static func build_schedule(hit_log: Array) -> Array:
	var n := hit_log.size()
	if n == 0:
		return []

	var raw_delays: Array[float] = []
	var total := 0.0
	for i in range(n):
		var d := maxf(T_MIN, T0 * pow(DECAY, i))
		# 依事件類型加入停頓
		var kind: String = String(hit_log[i].get("kind", "normal"))
		if kind == "mult":
			d += 0.35                   # 洞口倍率：停 0.35 秒，讓數字放大爆開再飛進總分
		elif kind == "special":
			d += 0.03
		elif kind == "pocket":
			d += 0.25                   # 落地基礎分：連擊播完先停 0.25 秒，小計閃一下
		raw_delays.append(d)
		total += d

	# 超過總上限時等比例壓縮
	var scale := 1.0
	if total > MAX_TOTAL:
		scale = MAX_TOTAL / total

	var schedule: Array = []
	for i in range(n):
		var final_delay := raw_delays[i] * scale
		var pitch := pow(2.0, minf(float(i), float(MAX_SEMITONES)) / 12.0)
		# 若壓縮後單拍過短，偶數拍才發聲避免爆音（但第一拍與乘法拍必響）
		var kind: String = String(hit_log[i].get("kind", "normal"))
		var must_sfx := (i == 0 or kind == "mult" or kind == "pocket")
		var play_sfx := must_sfx or final_delay >= 0.03 or (i % 2 == 0)
		schedule.append({
			"delay": final_delay,
			"pitch": pitch,
			"play_sfx": play_sfx,
		})
	return schedule


# ============================ 合成 ============================
static func _wav(samples: PackedFloat32Array) -> AudioStreamWAV:
	var data := PackedByteArray()
	data.resize(samples.size() * 2)
	for i in samples.size():
		var v := clampf(samples[i], -1.0, 1.0)
		data.encode_s16(i * 2, int(round(v * 32000.0)))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = RATE
	w.stereo = false
	w.data = data
	return w


# 鐘聲：基音＋兩個泛音，指數衰減；4ms 淡入避免爆音
static func _bell(freq: float, dur: float, decay: float, amp := 0.8) -> PackedFloat32Array:
	var n := int(dur * RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var atk := maxi(1, int(0.004 * RATE))
	for i in n:
		var t := float(i) / float(RATE)
		var env := pow(2.718281828, -decay * t)
		if i < atk:
			env *= float(i) / float(atk)
		var s := sin(TAU * freq * t)
		s += 0.34 * sin(TAU * freq * 2.01 * t) * pow(2.718281828, -decay * 1.7 * t)
		s += 0.16 * sin(TAU * freq * 3.02 * t) * pow(2.718281828, -decay * 2.4 * t)
		out[i] = s * env * amp * 0.52
	return out


# 低頻「咚」：正弦下滑＋一點沙沙
static func _thud(freq: float, dur: float) -> PackedFloat32Array:
	var n := int(dur * RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var ph := 0.0
	for i in n:
		var t := float(i) / float(RATE)
		var f := freq * (1.0 - 0.55 * clampf(t / dur, 0.0, 1.0))
		ph += TAU * f / RATE
		var env := pow(2.718281828, -9.0 * t)
		var s := sin(ph) * env
		# 極短噪音（用不規則相位近似），只留 30ms
		if t < 0.03:
			s += 0.25 * sin(ph * 7.3 + 1.7) * (1.0 - t / 0.03)
		out[i] = s * 0.60
	return out


# 倍率「鏘」：兩個高音一起亮，帶一點金屬泛音
static func _chime(freq_a: float, freq_b: float, dur: float) -> PackedFloat32Array:
	var n := int(dur * RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var atk := maxi(1, int(0.004 * RATE))
	for i in n:
		var t := float(i) / float(RATE)
		var env := pow(2.718281828, -7.5 * t)
		if i < atk:
			env *= float(i) / float(atk)
		var s := sin(TAU * freq_a * t) * 0.55
		s += sin(TAU * freq_b * t) * 0.45
		s += 0.22 * sin(TAU * (freq_a * 2.7) * t) * pow(2.718281828, -18.0 * t)
		out[i] = s * env * 0.46
	return out


# 倍率「厚實收尾」：低音三和音（C3-G3-C4-G4-C5）＋一點金屬泛音，低頻撐得住
static func _thick(dur: float) -> PackedFloat32Array:
	var n := int(dur * RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var notes := [130.81, 196.0, 261.63, 392.0, 523.25]
	var atk := maxi(1, int(0.006 * RATE))
	for i in n:
		var t := float(i) / float(RATE)
		var env := pow(2.718281828, -3.4 * t)
		if i < atk:
			env *= float(i) / float(atk)
		var s := 0.0
		for k in notes.size():
			var w := 0.34
			var dcy := 1.0
			if k > 0:
				w = 0.22 / float(k)
				dcy = 1.0 + 1.3 * float(k)
			s += sin(TAU * float(notes[k]) * t) * pow(2.718281828, -dcy * t) * w
		s += 0.12 * sin(TAU * 1046.5 * t) * pow(2.718281828, -8.0 * t)
		out[i] = s * env * 0.58
	return out


# 總分爆開：大三和弦往上掃，尾音長
static func _fanfare(dur: float) -> PackedFloat32Array:
	var n := int(dur * RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var notes := [523.25, 659.25, 783.99, 1046.5]
	var atk := maxi(1, int(0.005 * RATE))
	for i in n:
		var t := float(i) / float(RATE)
		var env := pow(2.718281828, -4.2 * t)
		if i < atk:
			env *= float(i) / float(atk)
		var s := 0.0
		for k in notes.size():
			var t0 := 0.045 * float(k)          # 四顆音依序進來（琶音）
			if t < t0:
				continue
			var tt := t - t0
			s += sin(TAU * float(notes[k]) * tt) * pow(2.718281828, -2.0 * tt) * 0.30
		out[i] = s * env * 0.62
	return out


static func beat_stream() -> AudioStreamWAV:
	return _wav(_bell(1046.5, 0.24, 20.0, 0.85))


static func land_stream() -> AudioStreamWAV:
	return _wav(_thud(240.0, 0.26))


static func mult_stream() -> AudioStreamWAV:
	return _wav(_thick(0.55))


static func big_stream() -> AudioStreamWAV:
	return _wav(_fanfare(0.62))


# ============================ 離線試聽 ============================
# 把同一組排程合成成一條 WAV（試聽用；音色與遊戲內完全相同，只是直接算好時間軸）
static func render_preview(path: String, events: Array) -> void:
	# events: [{t: 秒, tone: "beat"/"land"/"mult"/"big", pitch: float}]
	var total_t := 0.0
	for e in events:
		total_t = maxf(total_t, float(e.get("t", 0.0)))
	var n := int((total_t + 1.2) * RATE)
	var buf := PackedFloat32Array()
	buf.resize(n)
	for e in events:
		var start := int(float(e.get("t", 0.0)) * RATE)
		var pitch := float(e.get("pitch", 1.0))
		var tone := String(e.get("tone", "beat"))
		var seg: PackedFloat32Array
		match tone:
			"land":
				seg = _thud(240.0, 0.26)
			"mult":
				seg = _thick(0.55 / pitch)
			"big":
				seg = _fanfare(0.62)
			_:
				# 遊戲內是 pitch_scale 直接重取樣：頻率 ×p、長度與包絡 ÷p，這裡照同一條規則合成
				seg = _bell(1046.5 * pitch, 0.24 / pitch, 20.0 * pitch, 0.85)
		for i in seg.size():
			var j := start + i
			if j >= 0 and j < n:
				buf[j] += seg[i]
	# 正規化到 0.9，寫成 16-bit WAV
	var peak := 0.0001
	for v in buf:
		peak = maxf(peak, absf(v))
	var g := 0.9 / peak
	var data := PackedByteArray()
	data.resize(n * 2)
	for i in n:
		data.encode_s16(i * 2, int(round(clampf(buf[i] * g, -1.0, 1.0) * 32000.0)))
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return
	f.store_buffer("RIFF".to_ascii_buffer())
	var sz := PackedByteArray()
	sz.resize(4)
	sz.encode_u32(0, 36 + data.size())
	f.store_buffer(sz)
	f.store_buffer("WAVEfmt ".to_ascii_buffer())
	var fsz := PackedByteArray()
	fsz.resize(4)
	fsz.encode_u32(0, 16)              # fmt chunk 大小（少了這個，解碼器會把取樣率讀成格式）
	f.store_buffer(fsz)
	var fmt := PackedByteArray()
	fmt.resize(16)
	fmt.encode_u16(0, 1)              # PCM
	fmt.encode_u16(2, 1)              # mono
	fmt.encode_u32(4, RATE)
	fmt.encode_u32(8, RATE * 2)       # byte rate
	fmt.encode_u16(12, 2)             # block align
	fmt.encode_u16(14, 16)            # bits
	f.store_buffer(fmt)
	f.store_buffer("data".to_ascii_buffer())
	var dsz := PackedByteArray()
	dsz.resize(4)
	dsz.encode_u32(0, data.size())
	f.store_buffer(dsz)
	f.store_buffer(data)
	f.close()
