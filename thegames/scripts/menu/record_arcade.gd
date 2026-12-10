class_name RecordArcade
extends Control
## Отдельная серия для каждой релизной мини-игры. Одинаковый номер раунда даёт
## каждому игроку одинаковые условия. В профиль попадает сумма завершённых раундов.

signal closed

var games: Array[MinigameDef] = []
var selected := 0
var round_number := 1
var total := 0
var profile: Profile
var tuning := MinigamePool.load_tuning()
var _frame: CardFrame
var _heading: Label
var _bg: ColorRect
var _game: Minigame
var _catalog := true
var _original_dark := false


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_original_dark = Style.dark
	if AutoTest.enabled:
		Profile.path = Profile.TEST_PATH
	profile = Profile.load_saved()
	games = MinigamePool.load_workbenches() + SprintPlanner.release_arcades(MinigamePool.load_all())
	_bg = ColorRect.new()
	add_child(_bg)
	_bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_heading = Label.new()
	_heading.position = Vector2(Style.EDGE, Style.HEADER_Y - Style.FONT_H2 / 2.0)
	_heading.add_theme_font_size_override("font_size", Style.FONT_H2)
	add_child(_heading)
	_show_catalog()


func _page(title: String, playing := false) -> void:
	if _frame != null:
		_frame.hide()
		remove_child(_frame)
		_frame.queue_free()
	_game = null
	Style.set_dark(true if playing else _original_dark)
	_bg.color = Style.BG
	_heading.text = title
	_heading.add_theme_color_override("font_color", Style.INK)
	_frame = CardFrame.new()
	if playing and Style.terminal():
		_frame.use_terminal_window()
	add_child(_frame)
	_frame.shown = true
	_frame.layout()
	_frame.show()


func _column() -> VBoxContainer:
	var column := VBoxContainer.new()
	_frame.content.add_child(column)
	column.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	column.add_theme_constant_override("separation", 20)
	return column


func _label(text: String, font_size: int) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", Style.INK)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return label


func _button(parent: Control, text: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size.y = Style.BUTTON_HEIGHT
	button.add_theme_font_size_override("font_size", Style.FONT_BODY)
	parent.add_child(button)
	button.pressed.connect(action, CONNECT_DEFERRED)
	return button


func _show_catalog() -> void:
	_catalog = true
	_page(tr("Рекорды"))
	var column := _column()
	column.add_child(_label(tr("За раунд до %d очков. Наберите %d, чтобы продолжить серию.") % [
			tuning.arcade_round_points, tuning.arcade_pass_points], Style.FONT_H2))
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.follow_focus = true
	column.add_child(scroll)
	var grid := GridContainer.new()
	grid.columns = 3
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 16)
	grid.add_theme_constant_override("v_separation", 12)
	scroll.add_child(grid)
	for i in games.size():
		var def := games[i]
		var best := str(profile.arcade_bests[def.id]) if profile.arcade_bests.has(def.id) else "—"
		var button := _button(grid, tr(def.verb) + "\n" + tr("Рекорд: %s") % best, _choose.bind(i))
		button.add_theme_stylebox_override("normal", Style.flat(Style.SURFACE_2, Style.R_CTL, Color.TRANSPARENT, 0))
		button.add_theme_color_override("font_color", Style.INK)
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		if i == selected:
			button.grab_focus()
	_button(column, tr("В меню"), _close)


func _choose(i: int) -> void:
	selected = i
	_catalog = false
	round_number = 1
	total = 0
	_page(tr("Рекорды"))
	var column := _column()
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	var def := games[i]
	column.add_child(_label(tr(def.verb), Style.FONT_H1))
	column.add_child(_label(tr(def.hint), Style.FONT_H2))
	if def.mouse_hint != "":
		column.add_child(_label(tr(def.mouse_hint), Style.FONT_BODY))
	var go := _button(column, tr("Начать серию"), _start_round)
	_button(column, tr("К списку игр"), _show_catalog)
	go.grab_focus()


func _start_round() -> void:
	var def := games[selected]
	_page(tr("%s · Раунд %d · Очки: %d") % [tr(def.verb), round_number, total], true)
	var difficulty := minf(1.0, (round_number - 1) * tuning.arcade_difficulty_step)
	_game = def.scene.instantiate() as Minigame
	_game.setup(def, difficulty, hash([String(def.id), round_number]))
	_frame.content.add_child(_game)
	_game.finished.connect(_finish_round, CONNECT_ONE_SHOT | CONNECT_DEFERRED)
	_game.menu_requested.connect(_show_catalog, CONNECT_ONE_SHOT | CONNECT_DEFERRED)
	await get_tree().process_frame
	if is_instance_valid(_game) and is_inside_tree():
		_game.start()


func _finish_round(quality: float) -> void:
	var def := games[selected]
	var earned := roundi(clampf(quality, 0.0, 1.0) * tuning.arcade_round_points)
	total += earned
	var improved: bool = total > profile.arcade_bests.get(def.id, -1)
	if improved:
		profile.arcade_bests[def.id] = total
		profile.save()
	var passed := earned >= tuning.arcade_pass_points
	_page(tr(def.verb))
	var column := _column()
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	column.add_child(_label(tr("Раунд пройден") if passed else tr("Серия завершена"), Style.FONT_H1))
	column.add_child(_label(tr("Раунд %d: %d / %d") % [round_number, earned, tuning.arcade_round_points], Style.FONT_H2))
	column.add_child(_label(tr("Очки серии: %d") % total, Style.FONT_H2))
	var best := profile.arcade_bests[def.id]
	column.add_child(_label(tr("Новый рекорд: %d") % best if improved else tr("Рекорд: %s") % str(best), Style.FONT_H2))
	var go: Button
	if passed:
		round_number += 1
		go = _button(column, tr("Следующий раунд"), _start_round)
	else:
		go = _button(column, tr("Начать заново"), _restart)
	_button(column, tr("К списку игр"), _show_catalog)
	go.grab_focus()


func _restart() -> void:
	round_number = 1
	total = 0
	_start_round()


func _close() -> void:
	Style.set_dark(_original_dark)
	closed.emit()


func _input(event: InputEvent) -> void:
	if _game != null or event.is_echo():
		return
	if event.is_action_pressed(&"ui_cancel") or GameInput.is_b(event):
		get_viewport().set_input_as_handled()
		if _catalog:
			_close()
		else:
			_show_catalog()
	elif GameInput.is_a(event) and not event.is_action_pressed(&"ui_accept"):
		var button := get_viewport().gui_get_focus_owner() as Button
		if button != null and is_ancestor_of(button):
			get_viewport().set_input_as_handled()
			button.pressed.emit()
