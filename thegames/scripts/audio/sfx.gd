class_name Sfx
extends RefCounted
## Синтез коротких звуков оболочки без ассетов: синус с затуханием в `AudioStreamWAV`.
## Пока не появятся настоящие звуки (#17), мини-игры берут отсюда щелчки и попадания.

const MIX_RATE := 44100


## Короткий тон: частота в герцах, длительность, громкость 0..1, `decay` скорость затухания.
static func blip(freq: float, seconds: float, volume := 0.5, decay := 18.0) -> AudioStreamWAV:
	var n := int(seconds * MIX_RATE)
	var data := PackedByteArray()
	data.resize(n * 2)
	for i in n:
		var tm := float(i) / MIX_RATE
		var env := exp(-decay * tm) * minf(1.0, tm * 400.0)
		var v := sin(TAU * freq * tm) * env * volume
		var s := int(clampf(v, -1.0, 1.0) * 32767.0)
		data.encode_s16(i * 2, s)
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = MIX_RATE
	wav.stereo = false
	wav.data = data
	return wav


## Глухой короткий стук для промаха: шум с быстрым затуханием.
static func thud(seconds := 0.12, volume := 0.4) -> AudioStreamWAV:
	var n := int(seconds * MIX_RATE)
	var data := PackedByteArray()
	data.resize(n * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var last := 0.0
	for i in n:
		var tm := float(i) / MIX_RATE
		var env := exp(-30.0 * tm)
		# Фильтрованный шум: низкий, без шипения.
		last = lerpf(last, rng.randf_range(-1.0, 1.0), 0.08)
		var s := int(clampf(last * env * volume * 3.0, -1.0, 1.0) * 32767.0)
		data.encode_s16(i * 2, s)
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = MIX_RATE
	wav.stereo = false
	wav.data = data
	return wav


## Мягкое приземление (плейтест 2026-11-15, #132): низкий тон, который съезжает вниз, с плавной
## атакой и хвостом до нуля, и чуть глухого шума. Без щелчка в начале и обрыва в конце, как у `thud`.
static func pat(seconds := 0.14, volume := 0.3) -> AudioStreamWAV:
	var n := int(seconds * MIX_RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var last := 0.0
	var phase := 0.0
	for i in n:
		var tm := float(i) / MIX_RATE
		var env := minf(1.0, tm * 120.0) * exp(-26.0 * tm) * minf(1.0, (seconds - tm) * 40.0)
		phase += TAU * lerpf(130.0, 70.0, tm / seconds) / MIX_RATE
		last = lerpf(last, rng.randf_range(-1.0, 1.0), 0.03)
		out[i] = (sin(phase) * 0.8 + last * 1.2) * env * volume
	return _wav(out)


## Чиптюн-петля на три голоса: квадратная мелодия, квадратный бас октавой ниже, шумовой хэт.
## Ноты как полутоны от A4 (0), пауза null. Петля зациклена, подходит как музыка демки 8-bit.
static func chiptune_loop(melody: Array, bass: Array, bpm := 140.0, volume := 0.35) -> AudioStreamWAV:
	var step := 60.0 / bpm / 2.0
	var steps := melody.size()
	var n := int(steps * step * MIX_RATE)
	var data := PackedByteArray()
	data.resize(n * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	for i in n:
		var tm := float(i) / MIX_RATE
		var si := int(tm / step) % steps
		var local := tm - si * step
		var env := exp(-4.0 * local) * 0.6 + 0.4
		var v := 0.0
		if melody[si] != null:
			var f := 440.0 * pow(2.0, float(melody[si]) / 12.0)
			v += (1.0 if fmod(tm * f, 1.0) < 0.5 else -1.0) * 0.5 * env
		var bi := int(tm / (step * 2.0)) % bass.size()
		if bass[bi] != null:
			var fb := 220.0 * pow(2.0, float(bass[bi]) / 12.0)
			v += (1.0 if fmod(tm * fb, 1.0) < 0.5 else -1.0) * 0.3
		if si % 2 == 0 and local < 0.03:
			v += rng.randf_range(-1.0, 1.0) * 0.25 * (1.0 - local / 0.03)
		data.encode_s16(i * 2, int(clampf(v * volume, -1.0, 1.0) * 32767.0))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = MIX_RATE
	wav.stereo = false
	wav.data = data
	wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
	wav.loop_begin = 0
	wav.loop_end = n
	return wav


## Трекер демок 16/32-bit (#95): восемь голосов из той же темы, что у чиптюна. Ведущий пульсом
## с вибрато, колокольчик октавой выше, треугольный бас, арпеджио аккорда от баса, тихий пэд
## квинтой, бочка, малый и хэт; на всё эхо. Частота 22050 Гц, как у сэмплов того времени.
## Ноты как полутоны от A4 (0), пауза null; бас меняется раз в два шага.
static func tracker_loop(melody: Array, bass: Array, bpm := 132.0, volume := 0.3) -> AudioStreamWAV:
	var rate := 22050
	var step := 60.0 / bpm / 2.0
	var steps := melody.size()
	var n := int(steps * step * rate)
	var mix := PackedFloat32Array()
	mix.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var chord: Array[float] = [1.0, pow(2.0, 4.0 / 12.0), pow(2.0, 7.0 / 12.0), 2.0]
	for i in n:
		var tm := float(i) / rate
		var si := int(tm / step) % steps
		var local := tm - int(tm / step) * step
		var v := 0.0
		if melody[si] != null:
			var f := 440.0 * pow(2.0, float(melody[si]) / 12.0)
			var env := exp(-3.0 * local) * 0.5 + 0.5
			var ph := fmod(tm * f * (1.0 + 0.006 * sin(TAU * 5.5 * tm)), 1.0)
			v += (1.0 if ph < 0.25 else -0.333) * 0.22 * env
			v += sin(TAU * tm * f * 2.0) * 0.06 * env
		var bn: Variant = bass[int(tm / (step * 2.0)) % bass.size()]
		if bn != null:
			var fb := 110.0 * pow(2.0, float(bn) / 12.0)
			v += (4.0 * absf(fmod(tm * fb, 1.0) - 0.5) - 1.0) * 0.3
			var fa := fb * 4.0 * chord[int(tm / (step / 2.0)) % 4]
			v += (1.0 if fmod(tm * fa, 1.0) < 0.5 else -1.0) * 0.06
			v += (fmod(tm * fb * 3.0, 1.0) * 2.0 - 1.0) * 0.05
		var beat := si % 4
		if beat == 0 and local < 0.12:
			v += sin(TAU * (55.0 + 90.0 * exp(-local * 30.0)) * local) * 0.5 * (1.0 - local / 0.12)
		if beat == 2 and local < 0.1:
			v += rng.randf_range(-1.0, 1.0) * 0.3 * (1.0 - local / 0.1)
		if local < 0.02:
			v += rng.randf_range(-1.0, 1.0) * 0.12 * (1.0 - local / 0.02)
		mix[i] = v
	# Эхо на три четверти шага назад, по кругу, чтобы петля сходилась.
	var delay := int(step * 0.75 * rate)
	var data := PackedByteArray()
	data.resize(n * 2)
	for i in n:
		var v := mix[i] + 0.3 * mix[(i - delay + n) % n]
		data.encode_s16(i * 2, int(clampf(v * volume, -1.0, 1.0) * 32767.0))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = rate
	wav.stereo = false
	wav.data = data
	wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
	wav.loop_begin = 0
	wav.loop_end = n
	return wav


## Пищалка векторных демок (#88): один голос, чистый квадрат без огибающей, как динамик PC; частота
## скользит от `freq` к `to_freq` (0: без скольжения).
static func beep(freq: float, seconds: float, volume := 0.3, to_freq := 0.0) -> AudioStreamWAV:
	var n := int(seconds * MIX_RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var phase := 0.0
	for i in n:
		var t := float(i) / n
		var f := lerpf(freq, to_freq, t) if to_freq > 0.0 else freq
		phase = fmod(phase + f / MIX_RATE, 1.0)
		# Без огибающей, только щелчок срезан на краях в 2 мс.
		var edge := minf(1.0, minf(float(i), float(n - i)) / (0.002 * MIX_RATE))
		out[i] = (volume if phase < 0.5 else -volume) * edge
	return _wav(out)


## Музыка пищалкой: одна мелодия без баса и шума, ноты полутонами от ля (null пауза), между
## нотами короткий разрыв, как у динамика PC.
static func beeper_loop(melody: Array, bpm := 150.0, volume := 0.22) -> AudioStreamWAV:
	var step := 60.0 / bpm / 2.0
	var n := int(melody.size() * step * MIX_RATE)
	var data := PackedByteArray()
	data.resize(n * 2)
	var phase := 0.0
	for i in n:
		var tm := float(i) / MIX_RATE
		var si := int(tm / step) % melody.size()
		var local := tm - si * step
		var v := 0.0
		if melody[si] != null and local < step * 0.85:
			var f := 440.0 * pow(2.0, float(melody[si]) / 12.0)
			phase = fmod(phase + f / MIX_RATE, 1.0)
			v = volume if phase < 0.5 else -volume
		data.encode_s16(i * 2, int(clampf(v, -1.0, 1.0) * 32767.0))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = MIX_RATE
	wav.stereo = false
	wav.data = data
	wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
	wav.loop_begin = 0
	wav.loop_end = n
	return wav


## «Бульк» кулера в студии (#80): два коротких всплеска синуса, частота скользит вверх, как
## пузырь в бутыли.
static func bulp(volume := 0.32) -> AudioStreamWAV:
	var parts := [[0.0, 210.0, 520.0, 0.09], [0.12, 300.0, 780.0, 0.075]]
	var n := int(0.21 * MIX_RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	for part: Array in parts:
		var start := int(float(part[0]) * MIX_RATE)
		var count := int(float(part[3]) * MIX_RATE)
		var phase := 0.0
		for i in mini(count, n - start):
			var u := float(i) / count
			var freq := float(part[1]) * pow(float(part[2]) / float(part[1]), u)
			phase += TAU * freq / MIX_RATE
			out[start + i] += sin(phase) * sin(PI * u) * (1.0 - 0.5 * u) * volume
	return _wav(out)


## Шипение помех телевизора в студии (#80): белый шум без самых низов, редкий треск, мягкие
## начало и конец.
static func hiss(seconds := 0.6, volume := 0.16) -> AudioStreamWAV:
	var n := int(seconds * MIX_RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var last := 0.0
	for i in n:
		var tm := float(i) / MIX_RATE
		var env := minf(1.0, tm * 80.0) * minf(1.0, (seconds - tm) * 10.0)
		var white := rng.randf_range(-1.0, 1.0)
		var v := white - last * 0.7
		last = white
		if rng.randf() < 0.0015:
			v += rng.randf_range(-2.0, 2.0)
		out[i] = v * env * volume
	return _wav(out)


## Стрёкот часов в студии (#80): щелчки, чаще к середине прокрутки и реже к концу.
static func whirr(seconds := 0.8, volume := 0.22) -> AudioStreamWAV:
	var n := int(seconds * MIX_RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var tm := 0.0
	while tm < seconds - 0.01:
		var start := int(tm * MIX_RATE)
		for i in mini(int(0.008 * MIX_RATE), n - start):
			var lt := float(i) / MIX_RATE
			out[start + i] += sin(TAU * 1700.0 * lt) * exp(-600.0 * lt) * volume
		tm += lerpf(0.075, 0.03, sin(PI * tm / seconds))
	return _wav(out)


## Мягкий «шух» сдвига: шум через резонанс, который плавно уезжает вверх, нарастает и гаснет
## без удара. Нейтральный: не похож ни на успех, ни на промах.
static func swish(volume := 0.2, seconds := 0.2) -> AudioStreamWAV:
	var n := int(seconds * MIX_RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = 29
	var low := 0.0
	var band := 0.0
	for i in n:
		var u := float(i) / n
		var k := 2.0 * sin(PI * lerpf(700.0, 2600.0, u) / MIX_RATE)
		var high := rng.randf_range(-1.0, 1.0) - low - 0.9 * band
		band += k * high
		low += k * band
		# Горб огибающей ближе к началу: звук приезжает и тает.
		out[i] = band * pow(sin(PI * pow(u, 0.7)), 2.0) * volume
	return _wav(out)


## Петля поскрипывания шин в повороте: узкая полоса шума около 1,6 кГц с дрожью, без тона
## сирены. Зациклена без шва; громкость ведёт демка.
static func squeal_loop(seconds := 0.8, volume := 1.4) -> AudioStreamWAV:
	var n := int(seconds * MIX_RATE)
	var fade := int(0.1 * MIX_RATE)
	var raw := PackedFloat32Array()
	raw.resize(n + fade)
	var rng := RandomNumberGenerator.new()
	rng.seed = 43
	var low := 0.0
	var band := 0.0
	for i in n + fade:
		var u := float(i) / n
		var k := 2.0 * sin(PI * (1600.0 + 90.0 * sin(TAU * 5.0 * u)) / MIX_RATE)
		var high := rng.randf_range(-1.0, 1.0) - low - 0.12 * band
		band += k * high
		low += k * band
		raw[i] = band * 0.12 * (0.75 + 0.25 * sin(TAU * 11.0 * u)) * volume
	var out := PackedFloat32Array()
	out.resize(n)
	for i in n:
		var f := float(i) / fade
		out[i] = raw[i] if i >= fade else raw[i] * f + raw[n + i] * (1.0 - f)
	return _loop(out)


## Петля шороха песка под доской (плейтест 2026-11-15, #132): ровный шум без низов и без
## треска, зациклен без шва и без провалов громкости; громкость и высоту ведёт демка.
static func sand_loop(seconds := 1.6, volume := 0.2) -> AudioStreamWAV:
	var n := int(seconds * MIX_RATE)
	var fade := int(0.15 * MIX_RATE)
	var raw := PackedFloat32Array()
	raw.resize(n + fade)
	var rng := RandomNumberGenerator.new()
	rng.seed = 89
	var last := 0.0
	var soft := 0.0
	for i in n + fade:
		var white := rng.randf_range(-1.0, 1.0)
		soft = lerpf(soft, white - last * 0.7, 0.6)
		last = white
		raw[i] = soft * volume
	var out := PackedFloat32Array()
	out.resize(n)
	for i in n:
		# Равномощный переход хвоста в начало: шум не проседает на шве.
		var f := float(i) / fade
		out[i] = raw[i] if i >= fade else raw[i] * sqrt(f) + raw[n + i] * sqrt(1.0 - f)
	return _loop(out)


static func _loop(samples: PackedFloat32Array) -> AudioStreamWAV:
	var wav := _wav(samples)
	wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
	wav.loop_end = samples.size()
	return wav


## Стук костей идущего скелета (плейтест 2026-11-15, #132): три сухих щелчка разной высоты.
static func rattle(volume := 0.4) -> AudioStreamWAV:
	var n := int(0.16 * MIX_RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var clicks := [[0.0, 950.0], [0.045, 1240.0], [0.085, 820.0]]
	for c: Array in clicks:
		var start := int(float(c[0]) * MIX_RATE)
		for i in mini(int(0.06 * MIX_RATE), n - start):
			var lt := float(i) / MIX_RATE
			out[start + i] += sin(TAU * float(c[1]) * lt) * exp(-90.0 * lt) * minf(1.0, lt * 900.0) * volume
	return _wav(out)


## Прыжок героя в демках (плейтест 2026-11-15, #132): мягкий «хоп», тон плавно едет от `from`
## к `to` с округлой огибающей и каплей воздуха, без писка `blip`.
static func hop(from := 240.0, to := 430.0, seconds := 0.13, volume := 0.32) -> AudioStreamWAV:
	var n := int(seconds * MIX_RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = 83
	var phase := 0.0
	var air := 0.0
	for i in n:
		var u := float(i) / n
		phase += TAU * lerpf(from, to, u * u * (3.0 - 2.0 * u)) / MIX_RATE
		air = lerpf(air, rng.randf_range(-1.0, 1.0), 0.2)
		var env := pow(sin(PI * pow(u, 0.6)), 1.5)
		out[i] = (sin(phase) * 0.8 + sin(phase * 2.0) * 0.12 + air * 0.18) * env * volume
	return _wav(out)


## Тихий гул-петля (заряд ускорения в заносе, #132): мягкий тон с обертоном и медленным
## дрожанием. Целое число периодов, шва нет; высоту ведёт демка через `pitch_scale`.
static func hum_loop(freq := 200.0, volume := 0.4) -> AudioStreamWAV:
	var n := int(roundf(MIX_RATE / freq) * 40.0)
	var out := PackedFloat32Array()
	out.resize(n)
	for i in n:
		var u := float(i) / n
		var ph := TAU * 40.0 * u
		out[i] = (sin(ph) * 0.7 + sin(ph * 2.0) * 0.2 + sin(ph * 3.0) * 0.08) * (0.8 + 0.2 * sin(TAU * 2.0 * u)) * volume
	return _loop(out)


# --- Футбол (плейтест 2026-11-15, #132): свои звуки демки, не из мини-игр ----------------------

## Свисток судьи: два близких тона дают биение, горошина дрожит трелью, сверху немного шума.
static func whistle(seconds := 0.35, volume := 0.3) -> AudioStreamWAV:
	var n := int(seconds * MIX_RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = 51
	for i in n:
		var tm := float(i) / MIX_RATE
		var env := minf(1.0, tm * 90.0) * minf(1.0, (seconds - tm) * 30.0)
		var trill := 0.72 + 0.28 * sin(TAU * 27.0 * tm)
		var tone := sin(TAU * 2140.0 * tm) * 0.6 + sin(TAU * 2260.0 * tm) * 0.4
		out[i] = (tone * trill + rng.randf_range(-0.12, 0.12)) * env * volume
	return _wav(out)


## Несколько свистков подряд: финальный свисток матча.
static func whistles(count := 3, seconds := 0.3, gap := 0.12, last := 0.7, volume := 0.3) -> AudioStreamWAV:
	var data := PackedByteArray()
	for k in count:
		data.append_array(whistle(last if k == count - 1 else seconds, volume).data)
		if k < count - 1:
			var pause := PackedByteArray()
			pause.resize(int(gap * MIX_RATE) * 2)
			data.append_array(pause)
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = MIX_RATE
	wav.stereo = false
	wav.data = data
	return wav


## Удар по мячу: глухой хлопок кожи, тон быстро съезжает вниз, в начале короткий щелчок. `hard`
## 0..1: слабый отскок или сильный удар.
static func ball_kick(hard := 1.0, volume := 0.5) -> AudioStreamWAV:
	var seconds := lerpf(0.07, 0.14, hard)
	var n := int(seconds * MIX_RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = 53
	var phase := 0.0
	var last := 0.0
	for i in n:
		var tm := float(i) / MIX_RATE
		var u := tm / seconds
		phase += TAU * lerpf(lerpf(240.0, 190.0, hard), 70.0, sqrt(u)) / MIX_RATE
		last = lerpf(last, rng.randf_range(-1.0, 1.0), 0.25)
		var click := last * exp(-260.0 * tm) * 0.9
		out[i] = (sin(phase) * exp(-22.0 * tm) + click) * minf(1.0, tm * 1500.0) * minf(1.0, (seconds - tm) * 200.0) * volume
	return _wav(out)


## Мяч в сетке: мягкий шорох верёвок, который быстро глохнет, и глухой толчок.
static func net(volume := 0.4) -> AudioStreamWAV:
	var seconds := 0.38
	var n := int(seconds * MIX_RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = 57
	var low := 0.0
	var band := 0.0
	for i in n:
		var tm := float(i) / MIX_RATE
		var u := tm / seconds
		var k := 2.0 * sin(PI * lerpf(2400.0, 700.0, sqrt(u)) / MIX_RATE)
		var high := rng.randf_range(-1.0, 1.0) - low - 0.8 * band
		band += k * high
		low += k * band
		var rope := band * exp(-9.0 * tm) * (0.7 + 0.3 * sin(TAU * 38.0 * tm))
		var thump := sin(TAU * 95.0 * tm) * exp(-30.0 * tm) * 0.8
		out[i] = (rope * 0.7 + thump) * minf(1.0, tm * 300.0) * minf(1.0, (seconds - tm) * 40.0) * volume
	return _wav(out)


## Трибуны после гола: гул голосов нарастает и медленно спадает.
static func cheer(seconds := 1.6, volume := 0.35) -> AudioStreamWAV:
	var n := int(seconds * MIX_RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = 59
	var low := [0.0, 0.0]
	var band := [0.0, 0.0]
	for i in n:
		var tm := float(i) / MIX_RATE
		var u := tm / seconds
		var v := 0.0
		for j in 2:
			var f := (700.0 if j == 0 else 1500.0) * (1.0 + 0.08 * sin(TAU * (0.9 + j) * tm))
			var k := 2.0 * sin(PI * f / MIX_RATE)
			var high := rng.randf_range(-1.0, 1.0) - float(low[j]) - 0.5 * float(band[j])
			band[j] = float(band[j]) + k * high
			low[j] = float(low[j]) + k * float(band[j])
			v += float(band[j]) * (0.6 if j == 0 else 0.35)
		var env := minf(1.0, tm * 5.0) * pow(1.0 - u, 1.5)
		out[i] = v * env * (0.8 + 0.2 * sin(TAU * 6.0 * tm)) * volume * 0.5
	return _wav(out)


## Вратарь поймал или отбил: шлепок перчаток.
static func glove(volume := 0.45) -> AudioStreamWAV:
	var seconds := 0.1
	var n := int(seconds * MIX_RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = 61
	var last := 0.0
	for i in n:
		var tm := float(i) / MIX_RATE
		last = lerpf(last, rng.randf_range(-1.0, 1.0), 0.4)
		out[i] = (last * exp(-70.0 * tm) + sin(TAU * 140.0 * tm) * exp(-40.0 * tm) * 0.6) * minf(1.0, tm * 1200.0) \
				* minf(1.0, (seconds - tm) * 150.0) * volume
	return _wav(out)


## Подкат: короткий шорох по траве или песку.
static func scrape(volume := 0.3) -> AudioStreamWAV:
	var seconds := 0.24
	var n := int(seconds * MIX_RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = 67
	var low := 0.0
	var band := 0.0
	for i in n:
		var u := float(i) / n
		var k := 2.0 * sin(PI * lerpf(3000.0, 1200.0, u) / MIX_RATE)
		var high := rng.randf_range(-1.0, 1.0) - low - 1.2 * band
		band += k * high
		low += k * band
		out[i] = band * sin(PI * pow(u, 0.5)) * (1.0 - u) * volume
	return _wav(out)


# --- Битемап (плейтест 2026-11-15, #132): свои звуки ударов -------------------------------------

## Удар кулаком или ногой по телу: резкий шлепок (шум с быстрым спадом) и глухой толчок, тон
## которого падает. `hard` 0..1: джеб или тяжёлый удар (ниже, дольше, с хрустом в начале).
static func punch(hard := 0.0, volume := 0.55) -> AudioStreamWAV:
	var seconds := lerpf(0.11, 0.24, hard)
	var n := int(seconds * MIX_RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = 71 + int(hard * 10.0)
	var phase := 0.0
	var smack := 0.0
	var body := 0.0
	for i in n:
		var tm := float(i) / MIX_RATE
		var u := tm / seconds
		var white := rng.randf_range(-1.0, 1.0)
		smack = lerpf(smack, white, lerpf(0.55, 0.35, hard))
		body = lerpf(body, white, 0.06)
		phase += TAU * lerpf(lerpf(190.0, 130.0, hard), lerpf(80.0, 45.0, hard), sqrt(u)) / MIX_RATE
		var v := smack * exp(-lerpf(95.0, 55.0, hard) * tm) * 0.9
		v += sin(phase) * exp(-lerpf(34.0, 16.0, hard) * tm) * lerpf(0.8, 1.1, hard)
		v += body * exp(-lerpf(40.0, 18.0, hard) * tm) * 1.6 * hard
		out[i] = clampf(v * minf(1.0, tm * 2500.0) * minf(1.0, (seconds - tm) * 120.0) * volume, -1.0, 1.0)
	return _wav(out)


## Взмах: короткий «вжух» мимо уха, выше и короче для руки, ниже и длиннее для тяжёлого удара.
static func whoosh(seconds := 0.12, volume := 0.22, from := 900.0, to := 2400.0) -> AudioStreamWAV:
	var n := int(seconds * MIX_RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = 73
	var low := 0.0
	var band := 0.0
	for i in n:
		var u := float(i) / n
		var k := 2.0 * sin(PI * lerpf(from, to, sin(PI * u)) / MIX_RATE)
		var high := rng.randf_range(-1.0, 1.0) - low - 0.7 * band
		band += k * high
		low += k * band
		out[i] = band * pow(sin(PI * u), 1.5) * volume
	return _wav(out)


## Тело упало на доски: тяжёлый глухой удар и короткий дребезг.
static func body_fall(volume := 0.5) -> AudioStreamWAV:
	var seconds := 0.3
	var n := int(seconds * MIX_RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = 79
	var last := 0.0
	var phase := 0.0
	for i in n:
		var tm := float(i) / MIX_RATE
		phase += TAU * lerpf(110.0, 48.0, sqrt(tm / seconds)) / MIX_RATE
		last = lerpf(last, rng.randf_range(-1.0, 1.0), 0.1)
		var second := sin(TAU * 70.0 * (tm - 0.09)) * exp(-30.0 * (tm - 0.09)) * 0.5 if tm > 0.09 else 0.0
		out[i] = (sin(phase) * exp(-15.0 * tm) + last * exp(-28.0 * tm) * 1.4 + second) * minf(1.0, tm * 1500.0) \
				* minf(1.0, (seconds - tm) * 60.0) * volume
	return _wav(out)


# --- Тир (плейтест 2026-11-15, #132): попадание в противника --------------------------------------

## Пуля вошла в цель, «бдж»: щелчок в самом начале, перегруженная пила с падающим тоном (она и
## жужжит) и мокрый шлепок шумом, полоса которого съезжает вниз. `hard` 0..1: ранение или
## добивание (ниже, дольше, с глухим толчком под конец).
static func splat(hard := 0.0, volume := 0.5) -> AudioStreamWAV:
	var seconds := lerpf(0.14, 0.26, hard)
	var n := int(seconds * MIX_RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = 83 + int(hard * 10.0)
	var phase := 0.0
	var sub := 0.0
	var low := 0.0
	var band := 0.0
	for i in n:
		var tm := float(i) / MIX_RATE
		var u := tm / seconds
		var white := rng.randf_range(-1.0, 1.0)
		# Жужжащая основа: пила, перегруженная до почти прямоугольника, тон падает.
		phase = fmod(phase + lerpf(lerpf(260.0, 190.0, hard), lerpf(90.0, 55.0, hard), sqrt(u)) / MIX_RATE, 1.0)
		var buzz := tanh((phase * 2.0 - 1.0) * 6.0) * exp(-lerpf(26.0, 15.0, hard) * tm)
		# Мокрый шлепок: шум через полосовой фильтр, полоса съезжает с 2600 до 500 Гц.
		var k := 2.0 * sin(PI * lerpf(2600.0, 500.0, sqrt(u)) / MIX_RATE)
		var high := white - low - 0.5 * band
		band += k * high
		low += k * band
		var wet := band * exp(-lerpf(34.0, 20.0, hard) * tm) * 0.9
		# Щелчок входа и толчок снизу.
		var crack := white * exp(-420.0 * tm) * 0.9
		sub += TAU * lerpf(120.0, 46.0, sqrt(u)) / MIX_RATE
		var thump := sin(sub) * exp(-lerpf(30.0, 14.0, hard) * tm) * lerpf(0.5, 1.0, hard)
		var v := tanh((buzz * 0.75 + wet + crack + thump) * 1.6)
		out[i] = v * minf(1.0, tm * 3000.0) * minf(1.0, (seconds - tm) * 120.0) * volume
	return _wav(out)


## Отсчёты -1..1 в моно 16 бит.
## Гул погружения (вход в разработку релиза, 2026-12-07): низкий тон с дрожью и шумом
## нарастает почти всю длину и обрывается глухим ударом.
static func rumble(seconds := 2.6, volume := 0.5) -> AudioStreamWAV:
	var n := int(seconds * MIX_RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var last := 0.0
	var phase := 0.0
	var hit := seconds * Style.FOCUS_DIVE_HIT
	for i in n:
		var tm := float(i) / MIX_RATE
		var k := tm / seconds
		var swell := pow(tm / hit, 1.8) if tm < hit else exp(-8.0 * (tm - hit))
		phase += TAU * lerpf(52.0, 78.0, k) / MIX_RATE
		last = lerpf(last, rng.randf_range(-1.0, 1.0), 0.02)
		# Дрожь ускоряется к удару.
		var wobble := 0.6 + 0.4 * sin(TAU * lerpf(7.0, 16.0, k) * tm)
		var v := (sin(phase) * 0.6 + sin(phase * 2.0) * 0.25 + sin(phase * 3.0) * 0.1 + last * 1.6) * swell * wobble
		if tm >= hit:
			v += sin(TAU * 60.0 * (tm - hit)) * exp(-9.0 * (tm - hit)) * 0.9
		out[i] = v * volume
	return _wav(out)


static func _wav(samples: PackedFloat32Array) -> AudioStreamWAV:
	var data := PackedByteArray()
	data.resize(samples.size() * 2)
	for i in samples.size():
		data.encode_s16(i * 2, int(clampf(samples[i], -1.0, 1.0) * 32767.0))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = MIX_RATE
	wav.stereo = false
	wav.data = data
	return wav


## Плеер с готовым потоком, добавить в дерево и звать `play()`. Шина звуков (#81).
static func player(stream: AudioStream, volume_db := 0.0) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.stream = stream
	p.volume_db = volume_db
	p.bus = Options.SFX_BUS
	return p


## Плеер музыки демки: шина музыки (#81).
static func music(stream: AudioStream, volume_db := 0.0) -> AudioStreamPlayer:
	var p := player(stream, volume_db)
	p.bus = Options.MUSIC_BUS
	return p
