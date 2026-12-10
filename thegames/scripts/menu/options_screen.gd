class_name OptionsScreen
extends Control
## Экран настроек (#81) поверх меню или паузы: карточка со строками языка (2026-11-18), громкости (общая, музыка,
## звуки), полного экрана, движения интерфейса, палитры (название и десять образцов: пять смысловых
## цветов и пять акцентов мини-игр), подписей клавиш и чувствительности обзора мышью
## и стиком (#109), выгрузки статистики мини-игр (`MinigameStats`, 2026-11-20: ␣ или клик пишет
## таблицу CSV в «Загрузки» и показывает файл), внизу «Готово». ↑ ↓ строка,
## ← → меняют значение (громкость шагом 10 %), ␣ переключает или закрывает на «Готово».
## Мышь: наведение берёт строку, клик по полосе громкости ставит значение по месту, клик по
## переключателю меняет его, колесо и тачпад прокручивают список. Esc или Ctrl
## закрывают. Всё применяется сразу (`Options.apply`) и пишется при закрытии. Работает и на
## паузе дерева.

signal closed
## Язык сменился: экран под настройками перестраивает подписи с подстановкой.
signal language_changed

const WIDTH := 1144.0
const ROW_HEIGHT := 60.0
const ROW_GAP := 16
const ROW_FONT := 42
const VALUE_FONT := 31
const BAR := Vector2(416, 16)
const STEP := 0.1

enum Row { LANGUAGE, MASTER, MUSIC, SFX, FULLSCREEN, MOTION, PALETTE, TERMINAL, GLYPHS, MOUSE_LOOK, STICK_LOOK, STATS, DONE }

## Строка языка на двух языках сразу: найдётся, даже если язык переключили случайно.
const TITLES: Array[String] = ["Язык / Language", "Громкость", "Музыка", "Звуки", "Полный экран", "Анимация интерфейса", "Палитра", "Терминал", "Подписи клавиш",
		"Обзор мышью", "Обзор стиком", "Статистика мини-игр", "Готово"]
## Строки с полосой: громкости и чувствительность обзора.
const BARS: Array[int] = [Row.MASTER, Row.MUSIC, Row.SFX, Row.MOUSE_LOOK, Row.STICK_LOOK]
## Образцы палитры в строке «Палитра»: квадрат и зазор; между смысловыми и акцентами зазор шире.
const CHIP := 26.0
const CHIP_GAP := 12
const CHIP_GROUP_GAP := 28.0
const TERMINAL_COLOR_COLUMNS := 10
## От красного до розового, затем нейтральные. Под пастельными и насыщенными два приглушённых ряда.
const TERMINAL_HUES := [4.0, 39.0, 55.0, 95.0, 145.0, 180.0, 211.0, 258.0, 315.0]
const TERMINAL_TONES := [
	Vector2(0.18, 1.00), Vector2(0.28, 1.00), Vector2(0.38, 0.99), Vector2(0.49, 0.99),
	Vector2(0.59, 0.98), Vector2(0.69, 0.97), Vector2(0.79, 0.96), Vector2(0.89, 0.95),
	Vector2(0.46, 0.86), Vector2(0.66, 0.82),
]

var index := 0
var _scroll := ScrollContainer.new()
var _rows: Array[PanelContainer] = []
var _values: Array[Label] = []
var _bars: Array[Control] = []
var _fills: Array[ColorRect] = []
var _lifts: Array[JellyLift] = []
var _chips: Array[Panel] = []
var _terminal_chip: Panel
var _terminal_panel: Control
## Итог выгрузки статистики для подписи строки: пусто, пока не выгружали.
var _stats_note := ""
## Полный путь последней выгрузки.
var stats_file := ""


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var dim := ColorRect.new()
	dim.color = Color(Style.BG, 0.92)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", Style.card(true))
	add_child(panel)
	panel.anchor_left = 0.5
	panel.anchor_right = 0.5
	panel.anchor_top = 0.0
	panel.anchor_bottom = 1.0
	panel.offset_left = -WIDTH / 2.0
	panel.offset_right = WIDTH / 2.0
	panel.offset_top = Style.HINTS_BOTTOM
	panel.offset_bottom = -(Style.PILL_HEIGHT + Style.HINTS_BOTTOM * 2)
	Jelly.panel(panel)
	Jelly.cover(self)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", ROW_GAP)
	panel.add_child(column)
	var title := _label("Настройки", 73, Style.INK)
	title.add_theme_font_override("font", Jelly.fun_font(800))
	column.add_child(title)
	column.add_child(_spacer(ROW_GAP))
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	column.add_child(_scroll)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", ROW_GAP)
	_scroll.add_child(list)
	for i in Row.DONE:
		list.add_child(_make_row(i))
		if i == Row.SFX or i == Row.TERMINAL or i == Row.STICK_LOOK:
			list.add_child(_spacer(ROW_GAP))
	column.add_child(_make_row(Row.DONE))
	var hints := HBoxContainer.new()
	hints.alignment = BoxContainer.ALIGNMENT_CENTER
	hints.add_theme_constant_override("separation", 16)
	hints.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	hints.offset_top = -(Style.PILL_HEIGHT + Style.HINTS_BOTTOM)
	hints.offset_bottom = -Style.HINTS_BOTTOM
	hints.add_child(HintPill.make("↑ ↓ строка"))
	hints.add_child(HintPill.make("← → менять"))
	hints.add_child(HintPill.make("Esc готово"))
	add_child(hints)
	MouseUi.pass_through(self)
	_scroll.get_v_scroll_bar().mouse_filter = Control.MOUSE_FILTER_STOP
	_refresh()
	ShellSounds.play(&"intro")


# --- Значения ---------------------------------------------------------------------------------

func change(row: int, dir: int) -> void:
	match row:
		Row.LANGUAGE:
			Options.cycle_language(dir)
			Options.apply()
			language_changed.emit()
		Row.MASTER:
			Options.master = _step(Options.master, dir)
		Row.MUSIC:
			Options.music = _step(Options.music, dir)
		Row.SFX:
			Options.sfx = _step(Options.sfx, dir)
		Row.FULLSCREEN:
			Options.fullscreen = not Options.fullscreen
		Row.MOTION:
			Options.motion = not Options.motion
		Row.PALETTE:
			Options.cycle_palette(dir)
		Row.TERMINAL:
			_open_terminal_options()
			return
		Row.GLYPHS:
			Options.glyphs = wrapi(int(Options.glyphs) + (dir if dir != 0 else 1), 0, Options.Glyphs.size()) as Options.Glyphs
		Row.MOUSE_LOOK:
			Options.mouse_look = _step(Options.mouse_look, dir)
		Row.STICK_LOOK:
			Options.stick_look = _step(Options.stick_look, dir)
		Row.STATS:
			_export_stats()
		_:
			return
	Options.apply()
	ShellSounds.play(&"tick")
	Jelly.poke(_rows[row], 0.6)
	_refresh()


func set_volume(row: int, v: float) -> void:
	v = snappedf(clampf(v, 0.0, 1.0), 0.05)
	match row:
		Row.MASTER:
			Options.master = v
		Row.MUSIC:
			Options.music = v
		Row.SFX:
			Options.sfx = v
		Row.MOUSE_LOOK:
			Options.mouse_look = v
		Row.STICK_LOOK:
			Options.stick_look = v
		_:
			return
	Options.apply()
	ShellSounds.play(&"tick")
	_refresh()


## Выгрузка статистики мини-игр таблицей в «Загрузки»; файл показывается в проводнике.
func _export_stats() -> void:
	stats_file = MinigameStats.export_csv()
	if stats_file == "":
		_stats_note = tr("пусто") if MinigameStats.count() == 0 else tr("не вышло")
		return
	_stats_note = tr("в «Загрузках»")
	if not AutoTest.enabled:
		OS.shell_show_in_file_manager(stats_file)


func close() -> void:
	Options.save()
	ShellSounds.play(&"done")
	closed.emit()


func _step(v: float, dir: int) -> float:
	return clampf(snappedf(v + STEP * dir, STEP), 0.0, 1.0)


func _volume_of(row: int) -> float:
	match row:
		Row.MASTER:
			return Options.master
		Row.MUSIC:
			return Options.music
		Row.SFX:
			return Options.sfx
		Row.MOUSE_LOOK:
			return Options.mouse_look
		Row.STICK_LOOK:
			return Options.stick_look
	return 0.0


func _value_text(row: int) -> String:
	match row:
		Row.LANGUAGE:
			return Lang.name_of(Lang.current())
		Row.MASTER, Row.MUSIC, Row.SFX:
			var v := _volume_of(row)
			return tr("выкл.") if v <= 0.001 else "%d %%" % roundi(v * 100.0)
		Row.FULLSCREEN:
			return tr("да") if Options.fullscreen else tr("окно")
		Row.MOTION:
			return tr("полная") if Options.motion else tr("сокращённая")
		Row.PALETTE:
			return tr(Style.palette.title) if Style.palette != null else ""
		Row.TERMINAL:
			return _terminal_hex()
		Row.GLYPHS:
			return tr(Options.GLYPH_NAMES[Options.glyphs])
		Row.MOUSE_LOOK, Row.STICK_LOOK:
			return "%d %%" % roundi(_volume_of(row) * 100.0)
		Row.STATS:
			return _stats_note if _stats_note != "" else tr("выгрузить")
	return ""


# --- Ввод -------------------------------------------------------------------------------------

func _input(event: InputEvent) -> void:
	if _terminal_panel != null:
		if event.is_action_pressed(&"ui_cancel") or GameInput.is_b(event):
			_close_terminal_options()
			get_viewport().set_input_as_handled()
		return
	var viewport := get_viewport()
	if MouseUi.is_motion(event):
		var over := _row_at(event)
		if over >= 0 and over != index:
			index = over
			ShellSounds.play(&"tick")
			_refresh()
		return
	var distance := MouseUi.scroll_px(event, ROW_HEIGHT + ROW_GAP)
	if distance != 0.0:
		if MouseUi.hit(_scroll, event):
			_scroll.get_v_scroll_bar().value += distance
		MouseUi.consume(viewport)
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if not event.pressed or MouseUi.hit(_scroll.get_v_scroll_bar(), event):
			return
	if MouseUi.is_click(event):
		var at := _row_at(event)
		if at == Row.DONE:
			close()
		elif at >= 0:
			index = at
			if BARS.has(at) and MouseUi.hit(_bars[at], event):
				var r := MouseUi.rect_of(_bars[at])
				set_volume(at, ((event as InputEventMouse).position.x - r.position.x) / r.size.x)
			else:
				change(at, 1)
		MouseUi.consume(viewport)
		return
	if MouseUi.is_mouse(event):
		MouseUi.consume(viewport)
		return
	var key := event as InputEventKey
	if key != null and key.pressed and not key.echo and key.keycode == KEY_ESCAPE:
		close()
	elif GameInput.is_b(event):
		close()
	elif event.is_action_pressed(GameInput.UP, true):
		_move(-1)
	elif event.is_action_pressed(GameInput.DOWN, true):
		_move(1)
	elif event.is_action_pressed(GameInput.LEFT, true):
		if index != Row.STATS and index != Row.TERMINAL:
			change(index, -1)
	elif event.is_action_pressed(GameInput.RIGHT, true):
		if index != Row.STATS and index != Row.TERMINAL:
			change(index, 1)
	elif GameInput.is_a(event) and not event.is_echo():
		if index == Row.DONE:
			close()
		elif not BARS.has(index):
			change(index, 1)
	elif key == null:
		return
	MouseUi.consume(viewport)


func _move(dir: int) -> void:
	var next := clampi(index + dir, 0, Row.DONE)
	if next != index:
		index = next
		if index != Row.DONE:
			_scroll.ensure_control_visible(_rows[index])
		ShellSounds.play(&"tick")
		_refresh()


func _row_at(event: InputEvent) -> int:
	if MouseUi.hit(_rows[Row.DONE], event):
		return Row.DONE
	if not MouseUi.hit(_scroll, event) or MouseUi.hit(_scroll.get_v_scroll_bar(), event):
		return -1
	for i in Row.DONE:
		if MouseUi.hit(_rows[i], event):
			return i
	return -1


# --- Построение ---------------------------------------------------------------------------------

func _open_terminal_options() -> void:
	var dim := ColorRect.new()
	dim.color = Color(Style.BG, 0.87)
	_terminal_panel = dim
	add_child(dim)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var center := CenterContainer.new()
	dim.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", Style.card(true))
	center.add_child(panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 14)
	panel.add_child(column)
	var enabled := CheckButton.new()
	enabled.text = tr("Терминал в разработке")
	enabled.button_pressed = Options.dev_style == 1
	enabled.toggled.connect(func(on: bool) -> void: Options.set_dev_style(int(on)))
	column.add_child(enabled)
	var header := HBoxContainer.new()
	var title := _label(tr("Акцент терминала"), Style.FONT_BODY, Style.INK)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title)
	var hex := _label(_terminal_hex(), Style.FONT_BODY, Style.INK_2)
	header.add_child(hex)
	column.add_child(header)
	var grid := GridContainer.new()
	grid.name = "TerminalColors"
	grid.columns = TERMINAL_COLOR_COLUMNS
	grid.add_theme_constant_override("h_separation", 6)
	grid.add_theme_constant_override("v_separation", 6)
	column.add_child(grid)
	var group := ButtonGroup.new()
	var default_button: Button
	for row in TERMINAL_TONES.size():
		for col in TERMINAL_COLOR_COLUMNS:
			var color := _terminal_color_at(row, col)
			var button := _terminal_swatch(color, group)
			if color.is_equal_approx(Style.TERMINAL_DEFAULT_ACCENT):
				default_button = button
			button.set_pressed_no_signal(color.is_equal_approx(Options.terminal_accent))
			button.pressed.connect(func() -> void:
				Options.set_terminal_accent(color)
				hex.text = _terminal_hex())
			grid.add_child(button)
	var actions := HBoxContainer.new()
	actions.add_theme_constant_override("separation", 16)
	column.add_child(actions)
	var reset := Button.new()
	reset.text = tr("Цвет по умолчанию")
	reset.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	reset.pressed.connect(func() -> void:
		default_button.set_pressed_no_signal(true)
		Options.set_terminal_accent(Style.TERMINAL_DEFAULT_ACCENT)
		hex.text = _terminal_hex())
	actions.add_child(reset)
	var done := Button.new()
	done.text = tr("Готово")
	done.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	done.pressed.connect(_close_terminal_options)
	actions.add_child(done)
	enabled.grab_focus()


func _close_terminal_options() -> void:
	_terminal_panel.hide()
	_terminal_panel.queue_free()
	_terminal_panel = null
	_refresh()


func _terminal_hex() -> String:
	return "#" + Options.terminal_accent.to_html(false).to_upper()


func _terminal_color_at(row: int, col: int) -> Color:
	if row == 1 and col == 1:
		return Style.TERMINAL_DEFAULT_ACCENT
	if col == TERMINAL_HUES.size():
		var value := 1.0 - 0.025 * row
		return Color(value, value, value)
	var tone: Vector2 = TERMINAL_TONES[row]
	return Color.from_hsv(float(TERMINAL_HUES[col]) / 360.0, tone.x, tone.y)


func _terminal_swatch(color: Color, group: ButtonGroup) -> Button:
	var button := Button.new()
	button.custom_minimum_size = Vector2(40, 35)
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.tooltip_text = "#" + color.to_html(false).to_upper()
	button.toggle_mode = true
	button.button_group = group
	var normal := Style.flat(color, 6, Color.TRANSPARENT, 0)
	if color.get_luminance() > 0.86:
		normal.set_border_width_all(1)
		normal.border_color = Color(Style.INK_3, 0.7)
	button.add_theme_stylebox_override("normal", normal)
	button.add_theme_stylebox_override("hover", Style.flat(color.lightened(0.15), 6, Color.TRANSPARENT, 0))
	var selected := Style.flat(color, 6, Color.TRANSPARENT, 0)
	selected.set_border_width_all(4)
	selected.border_color = Style.STUDIO_INK
	button.add_theme_stylebox_override("pressed", selected)
	button.add_theme_stylebox_override("hover_pressed", selected)
	button.add_theme_stylebox_override("focus", Style.focus_ring(6))
	return button


func _make_row(i: int) -> PanelContainer:
	var row := PanelContainer.new()
	row.custom_minimum_size = Vector2(0, ROW_HEIGHT)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 48)
	row.add_child(h)
	var name_label := _label(TITLES[i], ROW_FONT, Style.INK)
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	if i == Row.DONE:
		name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	h.add_child(name_label)
	var bar: Control
	var fill: ColorRect
	if BARS.has(i):
		bar = Control.new()
		fill = ColorRect.new()
		bar.custom_minimum_size = BAR
		bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var track := Panel.new()
		track.add_theme_stylebox_override("panel", Style.flat(Style.SURFACE_2, Style.R_PILL, Color.TRANSPARENT, 0))
		track.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		bar.add_child(track)
		fill.color = Style.INK
		fill.size = Vector2(0, BAR.y)
		bar.add_child(fill)
		h.add_child(bar)
	elif i == Row.PALETTE:
		var strip := HBoxContainer.new()
		strip.add_theme_constant_override("separation", CHIP_GAP)
		strip.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		for k in 10:
			if k == 5:
				var gap := Control.new()
				gap.custom_minimum_size = Vector2(CHIP_GROUP_GAP - CHIP_GAP * 2, 0)
				strip.add_child(gap)
			var chip := Panel.new()
			chip.custom_minimum_size = Vector2(CHIP, CHIP)
			chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
			strip.add_child(chip)
			_chips.append(chip)
		h.add_child(strip)
	elif i == Row.TERMINAL:
		_terminal_chip = Panel.new()
		_terminal_chip.custom_minimum_size = Vector2.ONE * CHIP
		_terminal_chip.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		h.add_child(_terminal_chip)
	var value := _label("", VALUE_FONT, Style.INK_2)
	value.custom_minimum_size = Vector2(234 if i != Row.DONE else 0, 0)
	value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	value.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	h.add_child(value)
	_rows.append(row)
	_values.append(value)
	_bars.append(bar)
	_fills.append(fill)
	_lifts.append(Jelly.button(row))
	return row


func _refresh() -> void:
	for i in _rows.size():
		var on := i == index
		var sb := Style.flat(Style.INK if on else Style.SURFACE_2, Style.R_CTL, Color.TRANSPARENT, 0)
		sb.content_margin_left = 31
		sb.content_margin_right = 31
		_rows[i].add_theme_stylebox_override("panel", sb)
		_lifts[i].focused = on
		var h := _rows[i].get_child(0) as HBoxContainer
		(h.get_child(0) as Label).add_theme_color_override("font_color", Style.SURFACE_SOLID if on else Style.INK)
		_values[i].text = _value_text(i)
		_values[i].add_theme_color_override("font_color", Style.SURFACE_SOLID if on else Style.INK_2)
		if BARS.has(i):
			_fills[i].size = Vector2(BAR.x * _volume_of(i), BAR.y)
			_fills[i].color = Style.SURFACE_SOLID if on else Style.INK
			var track := _bars[i].get_child(0) as Panel
			track.add_theme_stylebox_override("panel", Style.flat(Style.INK_2 if on else Style.BG, Style.R_PILL, Color.TRANSPARENT, 0))
	var colors: Array[Color] = [Style.FOCUS, Style.MONEY, Style.SUCCESS, Style.DANGER, Style.BUG]
	for k in 5:
		colors.append(Style.accent(k))
	for k in _chips.size():
		_chips[k].add_theme_stylebox_override("panel", Style.flat(colors[k], 6, Color.TRANSPARENT, 0))
	_terminal_chip.add_theme_stylebox_override("panel", Style.flat(Options.terminal_accent, 6, Style.INK_3, 0))


func _label(text: String, font_size: int, color: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", color)
	return l


func _spacer(h: int) -> Control:
	var s := Control.new()
	s.custom_minimum_size = Vector2(0, h)
	return s
