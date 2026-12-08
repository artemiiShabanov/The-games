class_name Options
extends RefCounted
## Настройки игры (#81), `user://settings.cfg`: громкость общая, музыки и звуков (шины
## `Master`, `Music`, `Sfx`), окно или полный экран, движение интерфейса (мармелад и студия,
## `Jelly.enabled`), подписи клавиш (авто, клавиатура, геймпад), чувствительность обзора мышью и
## правым стиком в демках от первого лица (#109, 0..1, числа в `LookTuning`), палитра смысловых цветов и
## акцентов мини-игр (`Style.PALETTE_IDS`, 2026-11-17), язык (`Lang`, 2026-11-18: пусто, пока
## игрок не выбрал его на первом запуске). Применяются сразу
## (`apply`). Под автотестом файл не читается и не пишется: прогоны идут с умолчаниями и не
## трогают настройки игрока.

const PATH := "user://settings.cfg"
const MUSIC_BUS: StringName = &"Music"
const SFX_BUS: StringName = &"Sfx"

enum Glyphs { AUTO, KEYBOARD, GAMEPAD }

const GLYPH_NAMES: Array[String] = ["авто", "клавиатура", "геймпад"]

static var master := 1.0
static var music := 0.8
static var sfx := 0.9
static var fullscreen := false
static var motion := true
static var glyphs := Glyphs.AUTO
static var mouse_look := 0.5
static var stick_look := 0.5
static var palette: StringName = Style.PALETTE_IDS[0]
static var dev_style := 0
static var terminal_accent := Style.TERMINAL_DEFAULT_ACCENT
## Язык интерфейса (`Lang.IDS`); пустой до выбора на первом запуске, тогда игра на русском.
static var language := ""


## На старте игры: шины, чтение файла, применение.
static func boot() -> void:
	ensure_buses()
	if not _auto_test():
		load_saved()
	# Палитра под автотестом для кадров: `--palette=<id>`.
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--palette="):
			var pal := StringName(arg.trim_prefix("--palette="))
			if Style.PALETTE_IDS.has(pal):
				palette = pal
		# Язык под автотестом: `--lang=en`.
		elif arg.begins_with("--lang=") and Lang.IDS.has(arg.trim_prefix("--lang=")):
			language = arg.trim_prefix("--lang=")
		# Стиль разработки под автотестом: `--dev-style=terminal`; `--dark` включает тёмный
		# режим сразу, для тестовых сцен без забега.
		elif arg == "--dev-style=terminal":
			dev_style = 1
		elif arg == "--dark":
			Style.dark = true
	Style.set_dev_style(dev_style)
	Style.set_terminal_accent(terminal_accent)
	apply()


## Автотест по командной строке: автолоад `UiTheme` стартует раньше `AutoTest`.
static func _auto_test() -> bool:
	return OS.get_cmdline_user_args().has("--auto-test")


## Шины музыки и звуков под `Master`, если их ещё нет.
static func ensure_buses() -> void:
	for bus in [MUSIC_BUS, SFX_BUS]:
		if AudioServer.get_bus_index(bus) < 0:
			AudioServer.add_bus()
			var i := AudioServer.bus_count - 1
			AudioServer.set_bus_name(i, bus)
			AudioServer.set_bus_send(i, &"Master")


static func load_saved() -> void:
	var cfg := ConfigFile.new()
	cfg.load(PATH)
	master = clampf(float(cfg.get_value("audio", "master", master)), 0.0, 1.0)
	music = clampf(float(cfg.get_value("audio", "music", music)), 0.0, 1.0)
	sfx = clampf(float(cfg.get_value("audio", "sfx", sfx)), 0.0, 1.0)
	fullscreen = bool(cfg.get_value("video", "fullscreen", fullscreen))
	motion = bool(cfg.get_value("video", "motion", motion))
	glyphs = clampi(int(cfg.get_value("input", "glyphs", glyphs)), 0, Glyphs.size() - 1) as Glyphs
	mouse_look = clampf(float(cfg.get_value("input", "mouse_look", mouse_look)), 0.0, 1.0)
	stick_look = clampf(float(cfg.get_value("input", "stick_look", stick_look)), 0.0, 1.0)
	var pal := StringName(str(cfg.get_value("video", "palette", palette)))
	palette = pal if Style.PALETTE_IDS.has(pal) else Style.PALETTE_IDS[0]
	_load_development_theme(cfg)
	var lang := str(cfg.get_value("general", "language", language))
	language = lang if Lang.IDS.has(lang) else ""


static func _load_development_theme(cfg: ConfigFile) -> void:
	# Подхватываем прежний выбор из F1 один раз, до первого сохранения в настройках игры.
	var legacy := ConfigFile.new()
	if OS.is_debug_build():
		legacy.load("user://debug.cfg")
	var legacy_style: String = legacy.get_value("values", "Оболочка/Стиль разработки", "")
	dev_style = clampi(int(cfg.get_value("video", "development_style", maxi(Style.DEV_STYLES.find(legacy_style), 0))), 0, 1)
	var legacy_color: Variant = legacy.get_value("values", "Оболочка/Акцент терминала", Style.TERMINAL_DEFAULT_ACCENT)
	var color: Variant = cfg.get_value("video", "terminal_accent", legacy_color)
	terminal_accent = Color(color, 1.0) if color is Color else Style.TERMINAL_DEFAULT_ACCENT


static func set_dev_style(value: int) -> void:
	dev_style = value
	Style.set_dev_style(value)


static func set_terminal_accent(color: Color) -> void:
	terminal_accent = Color(color, 1.0)
	Style.set_terminal_accent(terminal_accent)


static func save() -> void:
	if _auto_test():
		return
	var cfg := ConfigFile.new()
	cfg.set_value("audio", "master", master)
	cfg.set_value("audio", "music", music)
	cfg.set_value("audio", "sfx", sfx)
	cfg.set_value("video", "fullscreen", fullscreen)
	cfg.set_value("video", "motion", motion)
	cfg.set_value("video", "palette", String(palette))
	cfg.set_value("video", "development_style", dev_style)
	cfg.set_value("video", "terminal_accent", terminal_accent)
	cfg.set_value("input", "glyphs", int(glyphs))
	cfg.set_value("input", "mouse_look", mouse_look)
	cfg.set_value("input", "stick_look", stick_look)
	if language != "":
		cfg.set_value("general", "language", language)
	cfg.save(PATH)


static func apply() -> void:
	_volume(&"Master", master)
	_volume(MUSIC_BUS, music)
	_volume(SFX_BUS, sfx)
	if not _auto_test() and DisplayServer.get_name() != "headless":
		var mode := DisplayServer.WINDOW_MODE_FULLSCREEN if fullscreen else DisplayServer.WINDOW_MODE_WINDOWED
		if DisplayServer.window_get_mode() != mode:
			DisplayServer.window_set_mode(mode)
	Jelly.enabled = motion
	Lang.use(language)
	if Style.palette == null or Style.palette.id != palette:
		Style.use_palette(palette)
		# Тема окна держит фокус и ползунки в цвете палитры; на старте её строит сам `UiTheme`.
		var theme_node := (Engine.get_main_loop() as SceneTree).root.get_node_or_null(^"UiTheme")
		if theme_node != null and theme_node.is_node_ready():
			theme_node.call(&"apply")
	match glyphs:
		Glyphs.KEYBOARD:
			GameInput.device = GameInput.Device.KEYBOARD
		Glyphs.GAMEPAD:
			GameInput.device = GameInput.Device.GAMEPAD
		_:
			GameInput.device = GameInput.Device.GAMEPAD if not Input.get_connected_joypads().is_empty() else GameInput.Device.KEYBOARD


## Следующий или предыдущий язык по кругу.
static func cycle_language(dir: int) -> void:
	var i := maxi(Lang.IDS.find(Lang.current()), 0)
	language = Lang.IDS[wrapi(i + (dir if dir != 0 else 1), 0, Lang.IDS.size())]


## Следующая или предыдущая палитра по кругу.
static func cycle_palette(dir: int) -> void:
	var i := Style.PALETTE_IDS.find(palette)
	palette = Style.PALETTE_IDS[wrapi(i + (dir if dir != 0 else 1), 0, Style.PALETTE_IDS.size())]


static func _volume(bus: StringName, v: float) -> void:
	var i := AudioServer.get_bus_index(bus)
	if i < 0:
		return
	# Автотест глушит `Master` сам; не снимаем его глушение.
	if bus == &"Master" and _auto_test():
		return
	AudioServer.set_bus_mute(i, v <= 0.001)
	AudioServer.set_bus_volume_db(i, linear_to_db(maxf(v, 0.001)))
