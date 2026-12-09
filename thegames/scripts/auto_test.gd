extends Node
## Автотест. Запуск:
##   Godot --path thegames -- --auto-test [--frames=N] [--screenshot=debug/playtest/x.png] [--time-scale=4]
## Прогоняет N кадров с ботом (`bot_mode = WIN`), пишет скриншот, печатает `END ok`
## или `END fail: причины` и выходит с кодом 0 или 1. Относительный путь скриншота
## считается от корня проекта (`res://`). Обёртка с проверкой вывода: `tools/autotest.sh`.
## Не зависит от дебаг-меню: меню только переключает `bot_mode` отсюда.
## Ввод по кадрам (#82): `--input=30:move=960x900,40:click=960x900,60:wheel=3@300x500,
## 70:pan=-2@300x500,80:key=space` подаёт движение мыши, клик, колесо (знак: вниз +),
## жест тачпада и клавишу (space, esc, up, down, left, right, r, ctrl) в корневой вьюпорт в
## координатах экрана 1920×1080, как от игрока. Обычно с `--bot=off`. `press=XxY` и
## `release=XxY` жмут и отпускают левую кнопку по отдельности (перетаскивание, #80): `move`
## между ними идёт с зажатой кнопкой.

## Бот вместо игрока. Системы читают при принятии решений: WIN проходит мини-игры,
## LOSE проваливает, OFF играет человек.
enum BotMode { OFF, WIN, LOSE }

const DEFAULT_FRAMES := 120

var enabled := false
var bot_mode := BotMode.OFF
var frames_left := 0
var screenshot_path := ""
## `--hands=0.75`: «руки» бота для сверки модели (#72), доля выигранных спринтов. Исходы
## раскладываются без случайности: спринт выигран, когда растёт `floor(n × hands)`.
var hands := -1.0
var _hand_n := 0
var failures: PackedStringArray = []
var _required: PackedStringArray = []
var _inputs: Dictionary[int, PackedStringArray] = {}
var _frame := 0
## Левая кнопка зажата `press` и ещё не отпущена `release`.
var _held := false


func _ready() -> void:
	# Считает кадры и при паузе дерева (открытое дебаг-меню), иначе прогон не закончится.
	process_mode = Node.PROCESS_MODE_ALWAYS
	var args := parse_args(OS.get_cmdline_user_args())
	enabled = args.has("auto-test")
	if not enabled:
		set_process(false)
		return
	bot_mode = BotMode.WIN
	# `--bot=off|lose`: без бота (ввод из `--input`) или проигрывающий бот.
	match str(args.get("bot", "win")):
		"off":
			bot_mode = BotMode.OFF
		"lose":
			bot_mode = BotMode.LOSE
	# Прогоны молчат: звук в автотесте только мешает за соседним столом.
	if Engine.get_write_movie_path().is_empty():
		AudioServer.set_bus_mute(0, true)
	hands = float(str(args.get("hands", "-1")))
	frames_left = int(args.get("frames", str(DEFAULT_FRAMES)))
	screenshot_path = str(args.get("screenshot", ""))
	# `--time-scale=4`: игровое время быстрее, чтобы длинные прогоны ботом укладывались в кадры.
	Engine.time_scale = float(args.get("time-scale", "1"))
	for part in str(args.get("input", "")).split(",", false):
		var at := part.find(":")
		if at > 0:
			var f := int(part.substr(0, at))
			if not _inputs.has(f):
				_inputs[f] = PackedStringArray()
			_inputs[f].append(part.substr(at + 1))
	print("AUTO-TEST start: frames=%d screenshot=%s" % [frames_left, screenshot_path])


## Перед попыткой спринта: с `--hands` бот на эту попытку выигрывающий или проигрывающий.
func next_hand() -> void:
	if hands < 0.0 or bot_mode == BotMode.OFF:
		return
	var win := floori((_hand_n + 1) * hands + 0.0001) > floori(_hand_n * hands + 0.0001)
	_hand_n += 1
	bot_mode = BotMode.WIN if win else BotMode.LOSE


## После попытки: остальная оболочка снова под выигрывающим ботом (покупки, вставки).
func end_hand() -> void:
	if hands >= 0.0 and bot_mode != BotMode.OFF:
		bot_mode = BotMode.WIN


func bot_active() -> bool:
	return bot_mode != BotMode.OFF


## Любая система может записать провал; автотест тогда закончится `END fail`.
func fail(reason: String) -> void:
	failures.append(reason)
	push_error("AUTO-TEST fail: " + reason)


## Объявить обязательную отметку: если к концу прогона её не сняли `fulfill`, это провал.
## Так незавершившиеся проверки не проходят молча.
func require(tag: String) -> void:
	if not _required.has(tag):
		_required.append(tag)


func fulfill(tag: String) -> void:
	var i := _required.find(tag)
	if i >= 0:
		_required.remove_at(i)


## Заметка в лог прогона, для чтения глазами.
func note(text: String) -> void:
	print("AUTO-TEST note: " + text)


func _process(_delta: float) -> void:
	_frame += 1
	if _inputs.has(_frame):
		for what in _inputs[_frame]:
			_inject(what)
	frames_left -= 1
	if frames_left > 0:
		return
	set_process(false)
	_finish()


func _finish() -> void:
	print("AUTO-TEST finishing")
	var headless := DisplayServer.get_name() == "headless"
	# Не ждём frame_post_draw: под нагрузкой он иногда не приходит и прогон висит. Два кадра
	# процесса дают отрисованный кадр для скриншота.
	await get_tree().process_frame
	await get_tree().process_frame
	for tag in _required:
		failures.append("не дождались: " + tag)
	if screenshot_path != "" and not headless:
		var err := Screenshot.save(get_viewport(), screenshot_path)
		if err != OK:
			fail("screenshot: " + error_string(err))
		else:
			print("AUTO-TEST screenshot: " + Screenshot.absolute(screenshot_path))
	if Lang.english():
		_russian_on_screen()
	if failures.is_empty():
		print("END ok")
	else:
		print("END fail: " + "; ".join(failures))
	# Музыка из файлов (#87): играющий плеер на выходе держит дорожку, Godot пишет ошибку.
	Music.closing = true
	for node in get_tree().root.find_children("*", "AudioStreamPlayer", true, false):
		(node as AudioStreamPlayer).stop()
	# Звуковой поток живёт по настоящим часам, а кадры под `--fixed-fps` нет: ждём его.
	await get_tree().process_frame
	OS.delay_msec(250)
	await get_tree().process_frame
	get_tree().quit(0 if failures.is_empty() else 1)


func _inject(what: String) -> void:
	var kv := what.split("=", true, 1)
	var kind := kv[0]
	var arg := kv[1] if kv.size() > 1 else ""
	var amount := 1.0
	if arg.contains("@"):
		amount = float(arg.get_slice("@", 0))
		arg = arg.get_slice("@", 1)
	var pos := Vector2(float(arg.get_slice("x", 0)), float(arg.get_slice("x", 1))) if arg.contains("x") else Vector2.ZERO
	var vp := get_tree().root
	match kind:
		"move":
			var m := InputEventMouseMotion.new()
			m.position = pos
			m.global_position = pos
			# Мармелад и линза читают настоящий курсор, не события: двигаем и его.
			Input.warp_mouse(vp.get_final_transform() * pos)
			if _held:
				m.button_mask = MOUSE_BUTTON_MASK_LEFT
			vp.push_input(m, true)
		"press", "release":
			_held = kind == "press"
			var pb := InputEventMouseButton.new()
			pb.button_index = MOUSE_BUTTON_LEFT
			pb.pressed = _held
			pb.button_mask = MOUSE_BUTTON_MASK_LEFT if _held else 0
			pb.position = pos
			pb.global_position = pos
			vp.push_input(pb, true)
		"click":
			for pressed in [true, false]:
				var b := InputEventMouseButton.new()
				b.button_index = MOUSE_BUTTON_LEFT
				b.pressed = pressed
				b.position = pos
				b.global_position = pos
				vp.push_input(b, true)
		"wheel":
			for i in absi(int(amount)):
				var w := InputEventMouseButton.new()
				w.button_index = MOUSE_BUTTON_WHEEL_DOWN if amount > 0 else MOUSE_BUTTON_WHEEL_UP
				w.pressed = true
				w.factor = 1.0
				w.position = pos
				w.global_position = pos
				vp.push_input(w, true)
		"look":
			# Движение захваченной мыши: `look=DXxDY` в пикселях, без места на экране (#109).
			var lm := InputEventMouseMotion.new()
			lm.relative = pos
			lm.screen_relative = pos
			vp.push_input(lm, true)
		"pan":
			var g := InputEventPanGesture.new()
			g.delta = Vector2(0, amount)
			g.position = pos
			vp.push_input(g, true)
		"key":
			var codes := {"space": KEY_SPACE, "esc": KEY_ESCAPE, "up": KEY_UP, "down": KEY_DOWN, "left": KEY_LEFT,
					"right": KEY_RIGHT, "r": KEY_R, "ctrl": KEY_CTRL, "enter": KEY_ENTER, "del": KEY_DELETE}
			for pressed in [true, false]:
				var k := InputEventKey.new()
				k.keycode = codes.get(arg, KEY_SPACE)
				k.physical_keycode = k.keycode
				k.pressed = pressed
				Input.parse_input_event(k)
	var hov := vp.gui_get_hovered_control()
	note("input %d: %s%s" % [_frame, what, (" · под курсором %s" % hov.get_path()) if hov != null else ""])


## `--auto-test --frames=90` -> {"auto-test": "", "frames": "90"}.
static func parse_args(list: PackedStringArray) -> Dictionary:
	var out := {}
	for raw in list:
		var arg := raw.trim_prefix("--")
		var eq := arg.find("=")
		if eq < 0:
			out[arg] = ""
		else:
			out[arg.substr(0, eq)] = arg.substr(eq + 1)
	return out


## Перевод (2026-11-18): под `--lang=en` подписи на экране с кириллицей в заметку
## «i18n: русский на экране». Видит только ноды с `text` (не `draw_string`).
func _russian_on_screen() -> void:
	var cyr := RegEx.create_from_string("[А-Яа-яЁё]")
	var seen: Array[String] = []
	for node in get_tree().root.find_children("*", "Control", true, false):
		var c := node as Control
		if not c.is_visible_in_tree() or not ("text" in c):
			continue
		var shown := c.atr(str(c.get("text")))
		if cyr.search(shown) != null and not seen.has(shown):
			seen.append(shown)
	if not seen.is_empty():
		note("i18n: русский на экране (%d): %s" % [seen.size(), " | ".join(seen.slice(0, 30))])
