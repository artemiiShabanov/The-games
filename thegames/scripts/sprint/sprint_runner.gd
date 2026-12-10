class_name SprintRunner
extends Control
## Раннер спринтов релиза, спека `docs/specs/minigames.md`. Спринты идут цепочкой в одной большой
## карточке `CardFrame` поверх студии (решение 2026-11-05): карточка всплывает снизу с первым
## интро и держится до конца релиза, внутри интро (ждёт нажатия, 2026-12-07) → мини-игра → короткий вдох → следующее интро
## сменяются сдвигом справа налево, а в терминале обновляются на месте (без карточки результата и паузы на
## студию между спринтами). Исход скрыт: мини-игра отдаёт счёт 0..1, баг разыгрывается по кривой
## `SprintTuning.bug_chance` от своего сида спринта, игрок встречает его в демке, а штампы видит
## на итоге релиза. Каждый следующий спринт релиза сложнее на `chain_t_step`. Интро и вдох
## пропускаются любой клавишей, `Debug.skip_cards` убирает ожидания и анимации. Повтор спринта
## (тимлид) снят 2026-11-18. Хозяин (петля релиза или тестовая сцена) зовёт `run()` и слушает
## сигналы.

signal sprint_started(def: MinigameDef)
## `success`: спринт без бага (разыграно по счёту); `score` счёт мини-игры.
signal sprint_finished(def: MinigameDef, success: bool)
signal sprint_scored(def: MinigameDef, score: float, success: bool)
signal plan_finished(results: Array[bool])
## Игрок вышел в меню из паузы мини-игры (#71).
signal menu_requested

enum Phase { IDLE, INTRO, PLAY, RESULT, STUDIO }

const PLACEHOLDER := preload("res://scenes/minigames/placeholder_minigame.tscn")
## Полоса этапов в шапке: радиус точки, зазор между этапами, поля подложки и пилюли текущего.
const TRACK_DOT := 6.0
const TRACK_GAP := 14.0
const TRACK_PAD := 16.0
const TRACK_CHIP_PAD := 14.0
const TRACK_CHIP_HEIGHT := 30.0

var tuning: SprintTuning
var plan: SprintPlan
var t := 0.0
## Сложность отдельной мини-игры (`(def) -> float`): хозяин учитывает штат и первую встречу.
## Не задана: общая `t`.
var t_of: Callable
## Кто из штата помогает с мини-игрой (`(def) -> String`, пусто если никто): хозяин собирает
## строку вроде «Художник · проще на 30 %». Не задана: помощников не показываем.
var help_of: Callable
var first_release := false
var seed_base := 0
## Множитель шанса бага технологии релиза (`SprintTuning.bug_mult`); хозяин ставит до `run()`.
var bug_mult := 1.0
## Контекст для журнала статистики (`MinigameStats.record`): `context`, `release`, `genre`,
## `tech`, `setting`. Ставит хозяин; без него строка пишется как тестовая.
var stats_context := {}
var game_title := ""
var results: Array[bool] = []
## Счёт каждого сыгранного спринта этого запуска.
var scores: Array[float] = []

var phase := Phase.IDLE
var index := -1

var _minigame: Minigame
var _view: Control
var _skip := false
## Свой сплошной фон. В забеге выключен: карточка спринта стоит поверх пиксельной студии
## (плейтест 2026-11-11); тестовым сценам без студии нужен.
var own_background := true
var _frame: CardFrame
var _content: Control
var _header: Label
var _header_pill: PanelContainer
var _dots: Control


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	# Раннер на весь экран не берёт мышь себе, иначе съест клики по карточкам (#82).
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	if tuning == null:
		tuning = MinigamePool.load_tuning()
	if own_background:
		var bg := ColorRect.new()
		bg.color = Style.BG
		bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(bg)

	var chrome := Control.new()
	chrome.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	chrome.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(chrome)
	_header_pill = HintPill.header("")
	_header_pill.position = Vector2(Style.EDGE, Style.HEADER_Y - Style.PILL_HEIGHT / 2.0)
	_header_pill.visible = false
	chrome.add_child(_header_pill)
	_header = _header_pill.get_child(0) as Label
	_dots = Control.new()
	_dots.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_dots.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_dots.draw.connect(_draw_dots)
	chrome.add_child(_dots)

	_frame = CardFrame.new()
	if Style.terminal():
		_frame.use_terminal_window()
	add_child(_frame)
	_content = _frame.content


## Запустить план. `seed_base + номер спринта` сид мини-игры.
## `start_index` и `results_before`: продолжение сохранённого релиза с этого спринта (#71).
func run(plan_: SprintPlan, t_: float, first_release_: bool, seed_base_: int, title := "", start_index := 0,
		results_before: Array[bool] = []) -> void:
	plan = plan_
	t = t_
	first_release = first_release_
	seed_base = seed_base_
	game_title = title
	results = results_before.duplicate()
	index = start_index - 1
	_next()


func _process(_delta: float) -> void:
	if phase != Phase.PLAY or _minigame == null or not plan.is_arcade(index):
		return
	var pct := clampi(int(100.0 * _minigame.elapsed / maxf(_minigame.time_limit,0.01)),0,99)
	_header.text = ShellHeader.text(tr("Сборка") + "  [" + "#".repeat(pct/10) + "·".repeat(10-pct/10) + "]  %d%%" % pct)


func current_def() -> MinigameDef:
	return plan.defs[index] if plan != null and index >= 0 and index < plan.size() else null


func _unhandled_input(event: InputEvent) -> void:
	var click := MouseUi.is_click(event)
	if phase in [Phase.INTRO, Phase.RESULT, Phase.STUDIO] and (GameInput.is_any_press(event) or click):
		_skip = true
		get_viewport().set_input_as_handled()


func _next() -> void:
	index += 1
	if plan == null or index >= plan.size():
		phase = Phase.IDLE
		_header.text = ""
		_header_pill.visible = false
		_dots.queue_redraw()
		plan_finished.emit(results.duplicate())
		return
	_header.text = ShellHeader.text(tr("Спринт %d из %d") % [index + 1, plan.size()] + (" · " + game_title if game_title != "" else ""))
	_header_pill.visible = true
	_dots.queue_redraw()
	_run_sprint(plan.defs[index])


func _run_sprint(def: MinigameDef) -> void:
	phase = Phase.INTRO
	sprint_started.emit(def)
	var intro := _make_intro_card(def)
	if not _frame.shown:
		_set_view(intro)
		await _frame.raise_card()
	else:
		await _switch_view(intro)
	await _wait_press(tuning.intro_min_seconds, tuning.intro_seconds)

	phase = Phase.PLAY
	var scene: PackedScene = def.scene if def.scene != null else PLACEHOLDER
	_minigame = scene.instantiate() as Minigame
	if _minigame == null:
		push_error("SprintRunner: сцена %s не Minigame" % def.id)
		_minigame = PLACEHOLDER.instantiate() as Minigame
	var mult := tuning.first_release_time_multiplier if first_release else 1.0
	var base_t := float(t_of.call(def)) if t_of.is_valid() else t
	# Первая встреча с мини-игрой (t 0) темпом цепочки не усложняется.
	var t_sprint := minf(base_t + tuning.chain_t_step * index, 1.0) if base_t > 0.0 else base_t
	_minigame.setup(def, t_sprint, seed_base + index, mult)
	_minigame.menu_requested.connect(func() -> void: menu_requested.emit())
	await _switch_view(_minigame)
	AutoTest.next_hand()
	_minigame.start()
	var score: float = await _minigame.finished
	AutoTest.end_hand()
	var arcade := plan.is_arcade(index)
	var success := roll_clean(score, seed_base + index)
	var source := plan.bug_source(index, stats_context.get("genre", def.genre), stats_context.get("tech", def.tech))
	MinigameStats.record(_minigame, stats_context, index + 1, plan.size(), seed_base + index,
			tuning.bug_chance(score, bug_mult), not success, source)
	scores.append(score)
	results.append(success)
	sprint_scored.emit(def, score, success)
	sprint_finished.emit(def, success)
	if _frame.terminal_window:
		var cue := MiniSfx.win(392.0, -9.0)
		add_child(cue)
		cue.finished.connect(cue.queue_free)
		cue.play()
	else:
		ShellSounds.play(&"done")

	phase = Phase.RESULT
	if arcade:
		_header.text = ShellHeader.text(tr("Сборка завершена") + "  [##########]  100%")
	_dots.queue_redraw()
	await _wait(tuning.result_seconds)
	_minigame = null
	if index + 1 >= plan.size():
		await _frame.drop_card()
		_set_view(null)
		phase = Phase.STUDIO
		await _wait(tuning.studio_seconds)
	_next()


## Спринт без бага: розыгрыш по счёту от сида спринта, одинаковый при продолжении сохранения.
func roll_clean(score: float, sprint_seed: int) -> bool:
	var chance := tuning.bug_chance(score, bug_mult)
	if chance <= 0.0:
		return true
	if chance >= 1.0:
		return false
	var r := RandomNumberGenerator.new()
	r.seed = hash([sprint_seed, "bug"])
	return r.randf() >= chance


# --- Карточка и переходы ---------------------------------------------------------------------

## Пауза с пропуском любой клавишей; `Debug.skip_cards` сводит к одному кадру.
func _wait(seconds: float) -> void:
	_skip = false
	if Debug.skip_cards:
		await get_tree().process_frame
		return
	var left := seconds
	while left > 0.0 and not _skip:
		await get_tree().process_frame
		left -= get_process_delta_time()


## Ждать нажатия любой клавиши или клика, но не раньше `min_seconds`: экран между этапами
## стоит, пока игрок не готов (2026-12-07). Бот автотеста и `Debug.skip_cards` не жмут: для
## них это обычная пауза `auto_seconds`.
func _wait_press(min_seconds: float, auto_seconds: float) -> void:
	if Debug.skip_cards or AutoTest.bot_active():
		await _wait(auto_seconds)
		return
	_skip = false
	var held := 0.0
	while true:
		await get_tree().process_frame
		held += get_process_delta_time()
		if _skip:
			if held >= min_seconds:
				return
			_skip = false


## Поставить содержимое карточки без анимации (первое интро) или убрать его (`null`).
func _set_view(view: Control) -> void:
	if _view != null:
		_view.queue_free()
	_view = view
	if view != null:
		_fit_view(view)
		_content.add_child(view)


## Сменить содержимое карточки сдвигом справа налево: старое уходит влево и гаснет. Уход
## мини-игры к результату без шуха (`sound` false, плейтест 2026-11-14, #131): там уже звучит
## сам результат.
func _switch_view(view: Control, sound := true) -> void:
	var old := _view
	if _frame.terminal_window:
		_set_view(view)
		if old != null:
			old.hide()
		_frame.terminal_refresh(sound)
		await get_tree().process_frame
		return
	_view = view
	_fit_view(view)
	_content.add_child(view)
	if sound and old != null and not Debug.skip_cards:
		ShellSounds.play(&"switch")
	if Debug.skip_cards or old == null:
		if old != null:
			old.queue_free()
		await get_tree().process_frame
		return
	var w := _content.size.x
	view.position.x = w
	var tw := create_tween().set_parallel(true).set_ease(Tween.EASE_IN_OUT).set_trans(Tween.TRANS_CUBIC)
	tw.tween_property(view, "position:x", 0.0, Style.SWITCH_SECONDS)
	tw.tween_property(old, "position:x", -w, Style.SWITCH_SECONDS)
	tw.tween_property(old, "modulate:a", 0.0, Style.SWITCH_SECONDS)
	await tw.finished
	old.queue_free()


func _fit_view(view: Control) -> void:
	view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


# --- Карточки -------------------------------------------------------------------------------

func _make_intro_card(def: MinigameDef) -> Control:
	if Style.terminal():
		return _make_queue_card(def)
	var card := _card_base()
	var column := _center_column(card)
	# Над чем работаем, стоит над глаголом (2026-12-07): кружок с буквой снят, этап показывает
	# полоса вверху.
	column.add_child(_label(plan.task_name(index).to_upper(), Style.FONT_BODY, Style.INK_2))
	column.add_child(_spacer(16))
	column.add_child(_label(def.verb, Style.FONT_VERB, Style.INK))
	# Правила одной строкой всегда (2026-12-07): экран ждёт нажатия, прочитать есть когда.
	column.add_child(_spacer(8))
	column.add_child(_label(def.hint, Style.FONT_H2, Style.INK_2))
	var help := _help(def)
	if help != "":
		column.add_child(_spacer(20))
		column.add_child(_label(help, Style.FONT_CAPTION, Style.INK_3))
	column.add_child(_spacer(48))
	var go := _label(tr("%s или любая клавиша: начать") % GameInput.key(GameInput.A), Style.FONT_BODY, Style.INK)
	column.add_child(go)
	if not Debug.skip_cards:
		var blink := go.create_tween().set_loops().set_trans(Tween.TRANS_SINE)
		blink.tween_property(go, "modulate:a", 0.35, 0.7)
		blink.tween_property(go, "modulate:a", 1.0, 0.7)
	card.add_child(HintPill.bottom_bar(HintPill.for_inputs(def.inputs, def.mouse_hint)))
	return card


func _make_queue_card(def: MinigameDef) -> Control:
	var card := _card_base()
	var window := MarginContainer.new()
	window.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for side in ["left", "right", "top", "bottom"]:
		window.add_theme_constant_override("margin_" + side, 30)
	card.add_child(window)
	window.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var layout := VBoxContainer.new()
	layout.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layout.add_theme_constant_override("separation", 20)
	window.add_child(layout)
	layout.add_child(_queue_label(tr("Очередь задач"), 28, Style.INK))
	layout.add_child(HSeparator.new())
	var body := HBoxContainer.new()
	body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 32)
	layout.add_child(body)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size.x = 530
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.mouse_filter = Control.MOUSE_FILTER_PASS
	body.add_child(scroll)
	var rows := VBoxContainer.new()
	rows.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rows.add_theme_constant_override("separation", 4)
	scroll.add_child(rows)
	for i in plan.size():
		var row := _queue_row(i)
		rows.add_child(row)
		if i == index:
			scroll.ensure_control_visible.call_deferred(row)
	body.add_child(VSeparator.new())
	var detail := VBoxContainer.new()
	detail.mouse_filter = Control.MOUSE_FILTER_IGNORE
	detail.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	detail.add_theme_constant_override("separation", 16)
	body.add_child(detail)
	detail.add_child(_queue_label(plan.task_name(index).to_upper(), 20, Style.INK_2))
	detail.add_child(_queue_label(tr(def.verb), 54, Style.INK))
	var hint := _queue_label(tr(def.hint), 24, Style.INK_2)
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	detail.add_child(hint)
	var help := _help(def)
	if help != "":
		detail.add_child(_queue_label(help, 18, Style.INK_2))
	layout.add_child(HSeparator.new())
	if index == plan.manual_slot or plan.is_arcade(index):
		var log_text := tr("Архив тестов студии… ОК") + "\n" + tr("Проверка технологии. Нужен ручной прогон.")
		if plan.is_arcade(index):
			log_text = tr("Сборка запущена…") + "\n" + tr("Жанровый тест сборки. Время на одну партию.")
		var log_view := _queue_label(log_text, 22, Style.INK)
		log_view.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		detail.add_child(log_view)
		if Options.motion and not Debug.skip_cards:
			log_view.visible_ratio = 0.0
			log_view.create_tween().tween_property(log_view, "visible_ratio", 1.0, 0.85)
	var start := terminal_start_button(def)
	if index == plan.manual_slot or plan.is_arcade(index):
		var caption := tr("Начать партию") if plan.is_arcade(index) else tr("Начать прогон")
		start.text = "%s    %s" % [GameInput.key(GameInput.A), caption]
	start.pressed.connect(func() -> void: _skip = true)
	layout.add_child(start)
	return card


static func terminal_start_button(def: MinigameDef) -> Button:
	var button := Button.new()
	button.text = "%s    %s" % [GameInput.key(GameInput.A), def.start_caption()]
	button.focus_mode = Control.FOCUS_NONE
	button.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	button.custom_minimum_size.y = 58
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.add_theme_font_size_override("font_size", 24)
	button.add_theme_color_override("font_color", Style.INK)
	button.add_theme_color_override("font_hover_color", Style.BG)
	button.add_theme_color_override("font_pressed_color", Style.BG)
	button.add_theme_stylebox_override("normal", Style.flat(Style.SURFACE_2, 0, Style.INK_3, 18))
	button.add_theme_stylebox_override("hover", Style.flat(Style.INK, 0, Color.TRANSPARENT, 18))
	button.add_theme_stylebox_override("pressed", Style.flat(Style.INK_2, 0, Color.TRANSPARENT, 18))
	return button

func _queue_row(slot: int) -> Control:
	var selected := slot == index
	var row := PanelContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.custom_minimum_size.y = 54
	row.add_theme_stylebox_override("panel", Style.flat(Style.SURFACE_2 if selected else Style.SURFACE,
			0, Style.INK_2 if selected else Style.INK_3, 12))
	var content := HBoxContainer.new()
	content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	content.add_theme_constant_override("separation", 16)
	row.add_child(content)
	var color := Style.INK if selected else Style.INK_2
	content.add_child(_queue_label("%02d" % (slot + 1), 18, color))
	var name_label := _queue_label(plan.task_name(slot), 21, Style.INK if selected else Style.INK_2)
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	content.add_child(name_label)
	var status := tr("К выполнению") if selected else (tr("Завершён") if slot < index else tr("Ожидает"))
	content.add_child(_queue_label(status, 17, color))
	return row


func _queue_label(text: String, font_size: int, color: Color) -> Label:
	var label := _label(text, font_size, color)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	return label


func _card_base() -> Control:
	var card := Control.new()
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return card


func _center_column(card: Control) -> VBoxContainer:
	var column := VBoxContainer.new()
	column.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	column.add_theme_constant_override("separation", 0)
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(column)
	return column


func _label(text: String, font_size: int, color: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", color)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


func _spacer(h: int) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(0, h)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return c


func _help(def: MinigameDef) -> String:
	return str(help_of.call(def)) if help_of.is_valid() and def != null else ""


## Полоса этапов справа сверху на подложке `surface` (2026-12-07, вместо безымянных точек):
## сыгранные спринты серыми точками (исход скрыт, 2026-11-18), текущий пилюлей с названием
## того, над чем работаем (аспект, жанр или технология), следующий подписью «далее …»,
## остальные светлыми точками. Левее неё неброская пилюля помощников из штата, если они есть.
func _draw_dots() -> void:
	if plan == null or phase == Phase.IDLE or index < 0 or index >= plan.size():
		return
	var ci := _dots.get_canvas_item()
	var font := get_theme_default_font()
	var fs := Style.FONT_CAPTION
	var n := plan.size()
	# Ширины: точка, пилюля текущего, подпись следующего.
	var texts: Array[String] = []
	var widths: Array[float] = []
	for i in range(n):
		var text := ""
		var w := TRACK_DOT * 2.0
		if i == index:
			text = plan.task_name(i).to_upper()
			w = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x + 2.0 * TRACK_CHIP_PAD
		elif i == index + 1:
			text = tr("далее %s") % plan.task_name(i).to_lower()
			w = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		texts.append(text)
		widths.append(w)
	var total := TRACK_GAP * (n - 1)
	for w in widths:
		total += w
	var y := float(Style.HEADER_Y)
	var right := size.x - Style.EDGE
	var left := right - total - 2.0 * TRACK_PAD
	Style.flat(Style.SURFACE, Style.R_PILL, Color.TRANSPARENT, 0).draw(ci,
			Rect2(left, y - Style.PILL_HEIGHT / 2.0, right - left, Style.PILL_HEIGHT))
	var x := left + TRACK_PAD
	for i in range(n):
		var w := widths[i]
		if i == index:
			Style.flat(Style.INK, Style.R_PILL, Color.TRANSPARENT, 0).draw(ci,
					Rect2(x, y - TRACK_CHIP_HEIGHT / 2.0, w, TRACK_CHIP_HEIGHT))
			_dots.draw_string(font, Vector2(x + TRACK_CHIP_PAD, y + fs * 0.36), texts[i],
					HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Style.SURFACE_SOLID)
		elif i == index + 1:
			_dots.draw_string(font, Vector2(x, y + fs * 0.36), texts[i], HORIZONTAL_ALIGNMENT_LEFT, -1, fs,
					Style.INK_2)
		else:
			_dots.draw_circle(Vector2(x + TRACK_DOT, y), TRACK_DOT, Style.INK_3 if i < index else Style.SURFACE_2)
		x += w + TRACK_GAP
	# Помощники: человечек и строка, тише полосы.
	var help := _help(plan.defs[index])
	if help == "":
		return
	var hw := font.get_string_size(help, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var icon := 22.0
	var hright := left - TRACK_GAP
	var hleft := hright - hw - icon - 2.0 * TRACK_PAD
	Style.flat(Style.SURFACE, Style.R_PILL, Color.TRANSPARENT, 0).draw(ci,
			Rect2(hleft, y - Style.PILL_HEIGHT / 2.0, hright - hleft, Style.PILL_HEIGHT))
	var head := Vector2(hleft + TRACK_PAD + 6.0, y - 5.0)
	_dots.draw_circle(head, 4.5, Style.SUCCESS)
	_dots.draw_arc(head + Vector2(0.0, 14.0), 7.0, PI, TAU, 12, Style.SUCCESS, 3.0, true)
	_dots.draw_string(font, Vector2(hleft + TRACK_PAD + icon, y + fs * 0.36), help, HORIZONTAL_ALIGNMENT_LEFT, -1, fs,
			Style.INK_2)
