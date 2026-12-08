class_name MiniSfx
extends RefCounted
## Общий набор звуков мини-игр (#131): пять звуков, которыми обходятся все двадцать игр, выбраны
## на слух 2026-11-14 из пяти вариантов каждого (сцена `debug/scenes/sounds_test`).
## `tap` тык: нейтральное действие (шаг, переворот карточки, прыжок, нажатие), деревянный брусок.
## `hit` попал: засчитанное действие (блок встал, нота взята, пара сошлась), маримба, часто
## лесенкой по высоте. `miss` мимо: ошибка и промах, тон сползает вниз. `win` готово: раунд или
## вся мини-игра сделаны, две ноты квинтой. `squish` шлёп: мягкое тело коснулось мягкого (упало,
## ткнулось, сплющилось), упругий «батут»; он про физику, а не про результат, поэтому кладётся
## под «попал» или «мимо», а не вместо них, и его высота это вес: ниже тяжелее.
## Каждая функция отдаёт готовый плеер на шине звуков; `freq` высота (0: своя), `pitch` множитель
## высоты без нового синтеза: лесенка это один звук с разными `pitch`.

enum Kind { TAP, HIT, MISS, WIN, SQUISH }

const RATE := Sfx.MIX_RATE
const KIND_NAMES: Array[String] = ["Тык", "Попал", "Мимо", "Готово", "Шлёп"]  # i18n: skip
const KIND_USE: Array[String] = [
	"нейтральное действие: шаг, прыжок, переворот карточки, нажатие",
	"засчитано: блок встал, нота взята, пара сошлась; идёт лесенкой вверх",
	"ошибка: промах, неверная клавиша, фальстарт",
	"раунд или вся мини-игра сделаны",
	"мармелад коснулся мармелада: упал, ткнулся в стену, сплющился; ниже значит тяжелее"]  # i18n: skip
const KIND_FREQ: Array[float] = [520.0, 196.0, 220.0, 523.0, 90.0]

static var _cache: Dictionary[int, AudioStreamWAV] = {}
static var _terminal_load: AudioStreamWAV


static func tap(freq := 0.0, volume_db := 0.0, pitch := 1.0) -> AudioStreamPlayer:
	return player(Kind.TAP, freq, volume_db, pitch)


static func hit(freq := 0.0, volume_db := 0.0, pitch := 1.0) -> AudioStreamPlayer:
	return player(Kind.HIT, freq, volume_db, pitch)


static func miss(freq := 0.0, volume_db := 0.0, pitch := 1.0) -> AudioStreamPlayer:
	return player(Kind.MISS, freq, volume_db, pitch)


static func win(freq := 0.0, volume_db := 0.0, pitch := 1.0) -> AudioStreamPlayer:
	return player(Kind.WIN, freq, volume_db, pitch)


static func squish(freq := 0.0, volume_db := 0.0, pitch := 1.0) -> AudioStreamPlayer:
	return player(Kind.SQUISH, freq, volume_db, pitch)


static func terminal_load() -> AudioStreamPlayer:
	if _terminal_load == null:
		var samples := _buf(0.11)
		_pulse(samples, 0.0, 440.0, 0.18, 68.0)
		_pulse(samples, 0.024, 660.0, 0.14, 72.0)
		_terminal_load = Sfx._wav(samples)
	return Sfx.player(_terminal_load, -8.0)


static func player(kind: Kind, freq := 0.0, volume_db := 0.0, pitch := 1.0) -> AudioStreamPlayer:
	var p := Sfx.player(make(kind, freq, Style.terminal()), volume_db)
	p.pitch_scale = pitch
	return p


## Звук вида `kind` высотой `freq` (0: своя высота вида). Синтез один раз на вид и высоту.
static func make(kind: Kind, freq := 0.0, terminal := false) -> AudioStreamWAV:
	var f := freq if freq > 0.0 else KIND_FREQ[kind]
	var key := int(kind) * 100000 + int(round(f * 10.0))
	if terminal:
		key = -key - 1
	if _cache.has(key):
		return _cache[key]
	var out := _terminal_sound(kind, f) if terminal else _soft_sound(kind, f)
	# Хвост без щелчка.
	var n := out.size()
	var tail := int(0.02 * RATE)
	for i in mini(tail, n):
		out[n - 1 - i] *= float(i) / tail
	var wav := Sfx._wav(out)
	_cache[key] = wav
	return wav


static func _soft_sound(kind: Kind, f: float) -> PackedFloat32Array:
	var out: PackedFloat32Array
	match kind:
		Kind.TAP:  # Деревяшка: тон с негармоничным призвуком, как брусок маримбы.
			out = _buf(0.12)
			_tone(out, 0.0, f, f, 1.0, 0.42, 48.0)
			_tone(out, 0.0, f * 2.76, f * 2.76, 1.0, 0.16, 90.0)
		Kind.HIT:  # Маримба: тёплый брусок на октаву выше высоты.
			out = _buf(0.42)
			_tone(out, 0.0, f * 2.0, f * 2.0, 1.0, 0.5, 13.0)
			_tone(out, 0.0, f * 8.0, f * 8.0, 1.0, 0.12, 60.0)
			_tone(out, 0.0, f, f, 1.0, 0.2, 18.0)
		Kind.MISS:  # Съезд вниз: тон уныло сползает.
			out = _buf(0.45)
			_tone(out, 0.0, f * 1.4, f * 0.42, 5.5, 0.5, 6.0, 0.15, 0.01)
		Kind.WIN:  # Две ноты: квинта вверх, мягкие бруски.
			out = _buf(0.75)
			_bar(out, 0.0, f, 0.4)
			_bar(out, 0.11, f * 1.5, 0.45)
		_:  # Батут: сначала проседает под весом, потом выталкивает вверх.
			out = _buf(0.32)
			_tone(out, 0.0, f * 2.4, f * 1.2, 40.0, 0.5, 30.0, 0.0, 0.004)
			_tone(out, 0.06, f * 1.2, f * 3.2, 16.0, 0.45, 15.0, 0.0, 0.015)
	return out


## Короткие сигналы терминала. Каждое действие различимо по ритму и направлению нот.
static func _terminal_sound(kind: Kind, f: float) -> PackedFloat32Array:
	var out: PackedFloat32Array
	match kind:
		Kind.TAP:
			out = _buf(0.045)
			_pulse(out, 0.0, f * 1.6, 0.26, 105.0)
		Kind.HIT:
			out = _buf(0.13)
			_pulse(out, 0.0, f * 2.0, 0.32, 55.0)
			_pulse(out, 0.028, f * 3.0, 0.22, 38.0)
		Kind.MISS:
			out = _buf(0.16)
			_pulse(out, 0.0, f * 1.27, 0.27, 47.0)
			_pulse(out, 0.052, f * 0.92, 0.29, 42.0)
		Kind.WIN:
			out = _buf(0.28)
			_pulse(out, 0.0, f, 0.27, 42.0)
			_pulse(out, 0.052, f * 1.5, 0.25, 38.0)
			_pulse(out, 0.106, f * 2.0, 0.26, 28.0)
		_:
			out = _buf(0.10)
			_pulse(out, 0.0, f * 3.0, 0.28, 72.0)
			_pulse(out, 0.02, f * 1.5, 0.24, 53.0)
	return out


## Полосоограниченный прямоугольный импульс с мягкой атакой.
static func _pulse(out: PackedFloat32Array, start: float, freq: float, vol: float, decay: float) -> void:
	for harmonic in [1.0, 3.0, 5.0]:
		var f := freq * float(harmonic)
		if f >= RATE / 2.0:
			break
		_tone(out, start, f, f, 1.0, vol / float(harmonic), decay)


# --- Синтез ------------------------------------------------------------------------------------

static func _buf(seconds: float) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(int(seconds * RATE))
	return out


## Синус с `start` секунды: высота от `f0` к `f1` со скоростью `glide`, громкость `vol`,
## затухание `decay`, доля второй гармоники `harm`, атака `attack` секунд.
static func _tone(out: PackedFloat32Array, start: float, f0: float, f1: float, glide: float, vol: float,
		decay: float, harm := 0.0, attack := 0.002) -> void:
	var from := int(start * RATE)
	var phase := 0.0
	for i in out.size() - from:
		var tm := float(i) / RATE
		phase += TAU * (f1 + (f0 - f1) * exp(-tm * glide)) / RATE
		var env := minf(1.0, tm / attack) * exp(-tm * decay)
		out[from + i] += (sin(phase) + harm * sin(phase * 2.0)) * env * vol


## Мягкий брусок: нота с тихим верхним призвуком, для мелодии «готово».
static func _bar(out: PackedFloat32Array, start: float, f: float, vol: float) -> void:
	_tone(out, start, f, f, 1.0, vol, 8.0, 0.0, 0.003)
	_tone(out, start, f * 4.0, f * 4.0, 1.0, vol * 0.2, 40.0, 0.0, 0.003)
