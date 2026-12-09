class_name Minigame
extends Control
## Базовый класс сцены мини-игры. Раннер делает `setup()`, добавляет в дерево и зовёт
## `start()`; мини-игра заканчивается `finish_score(score)` сама (цель выполнена) или по
## таймеру (`_score()`). Исход (2026-11-18): не порог «успех/провал», а счёт 0..1, насколько
## чисто сыграно; баг из счёта разыгрывает раннер по кривой (`SprintTuning.bug_chance`), игрок
## исхода не видит до демки. Предела ошибок нет: промахи считаются и снижают счёт, мини-игра
## доигрывается до цели или до конца времени. `finish(success)` старый вход: 1 или 0.
## Общий обвес у всех двадцати (STYLE): полоса таймера сверху, пилюля ввода внизу (значок
## владельца в углу снят 2026-12-07). Наследник переопределяет `_on_start`, `_on_tick`, `_on_timeout`,
## `_on_finish` и, когда появится настоящий бот, `_bot_step`. Пауза на Esc (плейтест
## 2026-11-08, #42): таймер и ввод стоят, поле закрыто подложкой с карточкой: глагол, правила
## (`def.hint`), пилюля ввода, кнопки «Продолжить» (␣, Esc или клик), «Настройки» (#81, экран
## поверх паузы) и «В меню» (#71, `menu_requested`); ↑ ↓ и наведение мыши переносят фокус. Под
## ботом паузы нет.
## Мышь (#83): клавиатура основная, мышь своя у каждой игры, таблица в
## `docs/specs/minigames_catalog.md`. По умолчанию левая кнопка жмёт A, правая B (зажатая
## Ошибка (2026-12-06): на каждый новый крестик экран мини-игры коротко трясёт (`shake_screen`,
## числа `SprintTuning.mistake_shake_*`); ловит это `draw_mistakes`, игре звать ничего не надо.
## держит действие, отпущенная отпускает). Наследник решает, какое действие жмёт кнопка в
## точке поля, в `_mouse_action`, а колесо, наведение и перетаскивание разбирает сам в
## `_on_mouse`. Действие доходит до `_unhandled_input` наследника так же, как клавиша.

signal finished(score: float)
## «В меню» из паузы (#71): хозяин уходит в главное меню, сохранение на начало спринта.
signal menu_requested

const TIMER_HEIGHT := 6.0
const TERMINAL_TIMER_CELL := 17.0
const TERMINAL_TIMER_GAP := 6.0
const DANGER_SECONDS := 3.0
const PERFECT_SECONDS := 0.68
const BOT_DELAY := 0.3
## Звуки мини-игр тише на 30 % (плейтест 2026-11-14, #131): каждый плеер, добавленный в
## мини-игру, приглушается на столько децибел.
const SFX_TRIM_DB := -3.1
const SPRINTS_PATH := "res://resources/sprints.tres"

static var _sprints: SprintTuning
static var _debug_registered := false

var def: MinigameDef
## Сложность 0..1.
var t := 0.0
var rng := RandomNumberGenerator.new()
var time_limit := 20.0
var time_left := 20.0
var running := false
var elapsed := 0.0

var paused := false
## Для журнала статистики (`MinigameStats`): ошибки и порог из последнего `mistake_loss`
## (−1, если мини-игра ошибок не считает) и число пауз.
var mistakes := -1
var mistake_grace := -1
var pauses := 0

## Последнее действие, нажатое мышью (проверка `debug/scenes/mouse_test`).
var mouse_last_action := &""
## Кнопки мыши, зажатые сейчас, и действия, которые они держат.
var _mouse_held: Dictionary[int, StringName] = {}

var _done := false
## Тряска экрана на ошибку: сколько ещё трясёт, где экран стоял, сколько крестиков уже
## нарисовано в каждом ряду.
var _shake_left := 0.0
var _shake_home := Vector2.ZERO
var _shake_strength := 1.0
var _mistakes_seen: Dictionary[int, int] = {}
## Счёт, с которым мини-игра кончилась (−1 пока идёт).
var score := -1.0
var _sfx: Dictionary[Vector2, AudioStreamPlayer] = {}
var _timer_bar: ColorRect
var _terminal_timer: Control
var _pause_overlay: Control
var _resume_button: PanelContainer
var _menu_button: PanelContainer
## Кнопки паузы по порядку: «Продолжить», «Настройки» (#81), «В меню».
var _pause_buttons: Array[PanelContainer] = []
var _pause_lifts: Array[JellyLift] = []
## Фокус в паузе: индекс в `_pause_buttons`.
var _pause_focus := 0
var _options: OptionsScreen


func setup(def_: MinigameDef, t_: float, seed_: int, time_multiplier := 1.0) -> void:
	def = def_
	t = clampf(t_, 0.0, 1.0)
	rng.seed = seed_
	time_limit = def.time_seconds * time_multiplier
	time_left = time_limit
	child_entered_tree.connect(_trim_sound)


func _trim_sound(node: Node) -> void:
	var player := node as AudioStreamPlayer
	if player != null:
		player.volume_db += SFX_TRIM_DB


## Сыграть звук общего набора (`MiniSfx`) без своего плеера: плеер заводится при первом вызове.
func sfx(kind: MiniSfx.Kind, freq := 0.0, pitch := 1.0, volume_db := 0.0) -> void:
	var key := Vector2(kind, freq)
	if not _sfx.has(key):
		_sfx[key] = MiniSfx.player(kind, freq, volume_db)
		add_child(_sfx[key])
	var p := _sfx[key]
	p.pitch_scale = pitch
	p.play()


func start() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_register_debug()
	_build_chrome()
	running = true
	_on_start()


## Конец мини-игры со счётом 0..1: 1 чисто, 0 ничего не сделано.
func finish_score(s: float) -> void:
	if _done:
		return
	_done = true
	running = false
	score = clampf(s, 0.0, 1.0)
	_release_mouse()
	_on_finish(score >= 0.5)
	if is_equal_approx(score, 1.0) and mistakes == 0 and not Debug.skip_cards:
		await _perfect_feedback()
	finished.emit(score)


## Общий финал мини-игр с полным счётом и явно учтённым нулём ошибок.
func _perfect_feedback() -> void:
	var overlay := Control.new()
	overlay.name = "PerfectFeedback"
	overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(overlay)
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var progress := [0.0]
	overlay.draw.connect(func() -> void: _draw_perfect(overlay, progress[0]))
	sfx(MiniSfx.Kind.WIN, 468.0, 1.0, -6.0)
	var effect := overlay.create_tween()
	effect.tween_method(func(value: float) -> void:
		progress[0] = value
		overlay.queue_redraw(), 0.0, 1.0, PERFECT_SECONDS)
	await effect.finished
	overlay.queue_free()


func _draw_perfect(overlay: Control, progress: float) -> void:
	var center := overlay.size / 2.0
	var ink := Style.SUCCESS
	if Options.motion:
		var spread := 1.0 - pow(1.0 - progress, 3.0)
		for i in 22:
			var direction := Vector2.from_angle(i * TAU / 22.0)
			var distance := 66.0 + spread * (64.0 + float(i % 5) * 21.0)
			var pos := center + direction * Vector2(distance * 1.85, distance)
			var pixel := Vector2.ONE * (5.0 + (i % 3) * 3.0)
			overlay.draw_rect(Rect2(pos - pixel / 2.0, pixel), Color(ink, 1.0 - progress))
	var badge := Rect2(center - Vector2(214, 47), Vector2(428, 94))
	Style.flat(Style.SURFACE_SOLID, Style.R_CARD, ink, 0).draw(overlay.get_canvas_item(), badge)
	var title := tr("Без ошибок")
	var font := Style.mono_font() if Style.terminal() else get_theme_default_font()
	var width := font.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, 34).x
	var at := center + Vector2(-width / 2.0 - 20.0, 0.0)
	overlay.draw_polyline(PackedVector2Array([at + Vector2(0, 2), at + Vector2(8, 10), at + Vector2(22, -9)]), ink, 4.0, true)
	overlay.draw_string(font, at + Vector2(39, 12), title, HORIZONTAL_ALIGNMENT_LEFT, -1, 34, ink)


## Точка или кружок поля: в терминале (проба 2026-12-07) квадрат того же охвата. Мини-игры
## зовут это вместо `draw_circle`.
func draw_dot(center: Vector2, radius: float, color: Color, filled := true, width := -1.0, antialiased := false) -> void:
	if not Style.terminal():
		draw_circle(center, radius, color, filled, width, antialiased)
		return
	var half := Vector2.ONE * radius * 0.9
	if filled:
		draw_rect(Rect2(center - half, half * 2.0), color)
	else:
		draw_rect(Rect2(center - half, half * 2.0), color, false, maxf(width, 1.0))


## Потеря счёта за `n` ошибок при пороге `grace` (2026-11-19): до порога ошибка стоит мало,
## после него каждая резко поднимает шанс бага. Числа в `SprintTuning` (`mistake_soft`,
## `mistake_hard`).
func mistake_loss(n: int, grace: int) -> float:
	mistakes = n
	mistake_grace = grace
	return _tuning().mistake_loss(n, grace)


static func _tuning() -> SprintTuning:
	if _sprints == null:
		_sprints = load(SPRINTS_PATH) as SprintTuning
	return _sprints


static func _register_debug() -> void:
	if _debug_registered:
		return
	_debug_registered = true
	Debug.add_number(Debug.SECTION_MINIGAMES, "Тряска на ошибку, px", func() -> float: return _tuning().mistake_shake_px,
			func(v: float) -> void: _tuning().mistake_shake_px = v, 0.0, 30.0, 1.0)
	Debug.add_number(Debug.SECTION_MINIGAMES, "Тряска на ошибку, с", func() -> float: return _tuning().mistake_shake_seconds,
			func(v: float) -> void: _tuning().mistake_shake_seconds = v, 0.0, 1.0, 0.05)


## Коротко тряхнуть экран мини-игры: ошибка игрока. Сила `strength` множит размах.
func shake_screen(strength := 1.0) -> void:
	if _shake_left <= 0.0:
		_shake_home = position
	_shake_left = _tuning().mistake_shake_seconds
	_shake_strength = strength


func _step_shake(delta: float) -> void:
	if _shake_left <= 0.0:
		return
	_shake_left -= delta
	var total := _tuning().mistake_shake_seconds
	if _shake_left <= 0.0 or total <= 0.0:
		_shake_left = 0.0
		position = _shake_home
		return
	# Затухающая дрожь по двум осям с разной частотой: не читается как движение вбок.
	var amp := _tuning().mistake_shake_px * _shake_strength * _shake_left / total
	position = _shake_home + Vector2(sin(_shake_left * 95.0), cos(_shake_left * 71.0) * 0.6) * amp


## Старый вход: успех как счёт 1, провал как 0.
func finish(success: bool) -> void:
	finish_score(1.0 if success else 0.0)


## Пауза: таймер стоит, ввод мини-игры выключен, поле закрыто карточкой правил.
func pause() -> void:
	if paused or not running or _done:
		return
	paused = true
	pauses += 1
	running = false
	_release_mouse()
	set_process_unhandled_input(false)
	if _pause_overlay == null:
		_build_pause()
	_pause_focus = 0
	_refresh_pause_focus()
	_pause_overlay.visible = true
	_pause_overlay.move_to_front()
	ShellSounds.play(&"tick")


func resume() -> void:
	if not paused:
		return
	paused = false
	running = true
	set_process_unhandled_input(true)
	_pause_overlay.visible = false
	ShellSounds.play(&"tick")


## Esc открывает и закрывает паузу; на паузе ␣, Esc или клик по кнопке продолжают, остальной
## ввод не доходит до мини-игры.
func _input(event: InputEvent) -> void:
	# Выбор может синхронно увести экран из дерева, поэтому вьюпорт берётся заранее.
	var viewport := get_viewport()
	if _done or AutoTest.bot_active() or _options != null:
		return
	var key := event as InputEventKey
	var esc := key != null and key.pressed and not key.echo and key.keycode == KEY_ESCAPE
	if not paused:
		if esc and running:
			pause()
			MouseUi.consume(viewport)
		elif event is InputEventMouse and (running or not _mouse_held.is_empty()):
			if _mouse_input(make_input_local(event) as InputEventMouse):
				MouseUi.consume(viewport)
		return
	# Наведение на кнопку паузы переносит на неё фокус, как стрелка.
	var motion := event as InputEventMouseMotion
	if motion != null:
		for i in _pause_buttons.size():
			if i != _pause_focus and MouseUi.hit(_pause_buttons[i], motion):
				_pause_focus = i
				_refresh_pause_focus()
				ShellSounds.play(&"tick")
		return
	var mouse := event as InputEventMouseButton
	var pressed := mouse != null and mouse.pressed and mouse.button_index == MOUSE_BUTTON_LEFT
	var clicked := -1
	for i in _pause_buttons.size():
		if pressed and MouseUi.hit(_pause_buttons[i], mouse):
			clicked = i
	var chosen := clicked if clicked >= 0 else (_pause_focus if GameInput.is_a(event) else -1)
	if event.is_action_pressed(GameInput.DOWN) or event.is_action_pressed(GameInput.UP):
		var dir := 1 if event.is_action_pressed(GameInput.DOWN) else -1
		_pause_focus = wrapi(_pause_focus + dir, 0, _pause_buttons.size())
		_refresh_pause_focus()
		ShellSounds.play(&"tick")
	elif chosen == 2:
		paused = false
		menu_requested.emit()
	elif chosen == 1:
		_open_options()
	elif esc or chosen == 0:
		resume()
	if key != null or mouse != null:
		MouseUi.consume(viewport)


func _process(delta: float) -> void:
	_step_shake(delta)
	if not running:
		return
	elapsed += delta
	if _countdown_active():
		time_left = maxf(time_left - delta, 0.0)
	_update_timer_bar()
	if AutoTest.bot_active() and _bot_step(delta):
		return
	_on_tick(delta)
	if running and _countdown_active() and time_left <= 0.0:
		_on_time_limit_reached()


# --- Переопределяемое -----------------------------------------------------------------------

## Поле построено, таймер пошёл.
func _on_start() -> void:
	pass


func _on_tick(_delta: float) -> void:
	pass


func _countdown_active() -> bool:
	return true


func _on_time_limit_reached() -> void:
	finish_score(_score())


## Счётчики сыгранного одной строкой (промахи, ошибки, сделано): пишутся в оценку мини-игр.
func summary() -> String:
	return ""


## Время вышло: счёт 0..1 по сыгранному. По умолчанию из старого `_on_timeout`.
func _score() -> float:
	return 1.0 if _on_timeout() else 0.0


## Старое: засчитан ли спринт по времени. Новые мини-игры переопределяют `_score`.
func _on_timeout() -> bool:
	return false


func _on_finish(_success: bool) -> void:
	pass


## Мышь, координаты поля. Своё разбирает и возвращает true: колесо, наведение, перетаскивание,
## прямое действие по объекту. Кнопку, которую не разобрал, базовый класс превращает в
## действие через `_mouse_action`.
func _on_mouse(_event: InputEventMouse) -> bool:
	return false


## Какое действие жмёт кнопка мыши `button` в точке поля `pos`: по умолчанию левая A, правая B.
## Пустое имя: клик ничего не жмёт (но съеден). Игры с направлением и целями решают по точке.
func _mouse_action(button: MouseButton, _pos: Vector2) -> StringName:
	match button:
		MOUSE_BUTTON_LEFT:
			return GameInput.A
		MOUSE_BUTTON_RIGHT:
			return GameInput.B
	return &""


## Стрелка в сторону точки `pos` от `from`, по большей оси: «клик по стороне поля».
static func dir_action(from: Vector2, pos: Vector2) -> StringName:
	var d := pos - from
	if absf(d.x) >= absf(d.y):
		return GameInput.RIGHT if d.x >= 0.0 else GameInput.LEFT
	return GameInput.DOWN if d.y >= 0.0 else GameInput.UP


## Нажать или отпустить действие, как клавишей: `Input` видит его зажатым (игры «держи»), событие
## уходит в `_unhandled_input` этой мини-игры.
func send_action(action: StringName, pressed := true) -> void:
	if pressed:
		Input.action_press(action)
		mouse_last_action = action
	else:
		Input.action_release(action)
	var ev := InputEventAction.new()
	ev.action = action
	ev.pressed = pressed
	_unhandled_input(ev)


## Нажать и сразу отпустить: клик колесом, шаг перетаскивания.
func tap_action(action: StringName) -> void:
	send_action(action, true)
	send_action(action, false)


func _unhandled_input(_event: InputEvent) -> void:
	pass


func _mouse_input(event: InputEventMouse) -> bool:
	var b := event as InputEventMouseButton
	if b != null and not b.pressed and _mouse_held.has(b.button_index):
		var held: StringName = _mouse_held[b.button_index]
		_mouse_held.erase(b.button_index)
		send_action(held, false)
		if not running:
			return true
		_on_mouse(event)
		return true
	if not running:
		return false
	if _on_mouse(event):
		return true
	if b == null or (b.button_index != MOUSE_BUTTON_LEFT and b.button_index != MOUSE_BUTTON_RIGHT):
		return false
	if b.pressed:
		var action := _mouse_action(b.button_index, b.position)
		if action != &"":
			_mouse_held[b.button_index] = action
			send_action(action, true)
	return true


## Зажатые мышью действия отпускаются: пауза, финиш, уход со сцены.
func _release_mouse() -> void:
	for button in _mouse_held.keys():
		Input.action_release(_mouse_held[button])
	_mouse_held.clear()


func _exit_tree() -> void:
	_release_mouse()


## Бот вместо игрока. По умолчанию через `BOT_DELAY` заканчивает исходом по режиму и
## забирает кадр (возвращает true). Настоящий бот нажимает действия и возвращает false.
func _bot_step(_delta: float) -> bool:
	if elapsed >= BOT_DELAY:
		finish_score(1.0 if AutoTest.bot_mode == AutoTest.BotMode.WIN else 0.0)
	return true


# --- Обвес ------------------------------------------------------------------------------------

const MISTAKE_GAP := 28.0
const MISTAKE_R := 7.0
## Крестиков на экране не больше стольких: дальше ряд уходил бы через поле (2026-11-18).
const MISTAKES_SHOWN := 12


## Ошибки крестиками справа сверху (2026-11-18). С тех пор как исход это счёт, предела нет и
## пустых крестиков тоже: рисуются только сделанные, `limit` остался в подписи и не
## используется. `row` ряд сверху вниз (0 на высоте 60), `pops` значения пружин мармелада по
## одной на крестик (подпрыгивает набранный).
func draw_mistakes(made: int, _limit := 0, row := 0, pops: Array[float] = []) -> void:
	# Новый крестик в этом ряду: экран вздрагивает.
	if made > _mistakes_seen.get(row, 0):
		shake_screen()
	_mistakes_seen[row] = made
	made = mini(made, MISTAKES_SHOWN)
	var y := 60.0 + row * MISTAKE_GAP
	var x0 := size.x - 48.0 - (made - 1) * MISTAKE_GAP
	for j in made:
		var c := Style.DANGER
		var s := clampf(1.0 + pops[j], 0.5, 1.8) if j < pops.size() else 1.0
		var d := (MISTAKE_R - 1.0) * s
		var p := Vector2(x0 + j * MISTAKE_GAP, y)
		draw_line(p + Vector2(-d, -d), p + Vector2(d, d), c, 3.0, true)
		draw_line(p + Vector2(-d, d), p + Vector2(d, -d), c, 3.0, true)

func _build_chrome() -> void:
	if Style.terminal():
		_build_terminal_timer()
		return
	_timer_bar = ColorRect.new()
	_timer_bar.color = Style.accent(0)
	_timer_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_timer_bar.position = Vector2.ZERO
	_timer_bar.size = Vector2(size.x, TIMER_HEIGHT)
	add_child(_timer_bar)
	# Мармелад: полоса вздрагивает, уходя в `danger`. Значка владельца в углу нет
	# (2026-12-07): над чем идёт работа, показывает полоса этапов в шапке спринта.
	Jelly.attach(_timer_bar, TIMER_HEIGHT / 2.0, 10.0, false, 0.0, false)

	add_child(HintPill.bottom_bar(HintPill.for_inputs(def.inputs, def.mouse_hint)))


## Плашка принадлежит мини-игре, но рисуется в координатах экрана за карточкой спринта.
func _build_terminal_timer() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	_terminal_timer = Control.new()
	_terminal_timer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(_terminal_timer)
	_terminal_timer.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	_terminal_timer.offset_top = -76
	_terminal_timer.offset_bottom = -36
	_terminal_timer.draw.connect(_draw_terminal_timer)


func _draw_terminal_timer() -> void:
	var count := maxi(1, ceili(time_limit))
	var lit := clampi(ceili(time_left), 0, count)
	var cell := minf(TERMINAL_TIMER_CELL, 680.0 / count)
	var gap := minf(TERMINAL_TIMER_GAP, cell * 0.4)
	var width := count * (cell + gap) - gap + 180.0
	var panel := Rect2((_terminal_timer.size.x - width) / 2.0, 0, width, Style.PILL_HEIGHT)
	var canvas := _terminal_timer.get_canvas_item()
	Style.flat(Style.SURFACE, Style.R_PILL).draw(canvas, panel)
	var font := Style.mono_font()
	_terminal_timer.draw_string(font, panel.position + Vector2(18, 26), tr("ВРЕМЯ"),
			HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Style.INK_2)
	_terminal_timer.draw_string(font, panel.end - Vector2(56, 13), "%02d" % lit,
			HORIZONTAL_ALIGNMENT_LEFT, -1, 20, Style.INK)
	var active := Style.DANGER if time_left <= DANGER_SECONDS else Style.INK
	var start := panel.position + Vector2(92, (panel.size.y - cell) / 2.0)
	for i in count:
		var rect := Rect2(start + Vector2(i * (cell + gap), 0), Vector2.ONE * cell)
		_terminal_timer.draw_rect(rect, active if i < lit else Style.INK_3, i < lit)


## Карточка паузы поверх поля: глагол, правила, пилюля ввода, кнопка «Продолжить».
func _build_pause() -> void:
	_pause_overlay = Control.new()
	_pause_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_pause_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_pause_overlay)
	var dim := ColorRect.new()
	dim.color = Color(Style.BG, 0.96)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pause_overlay.add_child(dim)
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", Style.card(true))
	panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	panel.custom_minimum_size = Vector2(Style.FEED_WIDTH, 0)
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pause_overlay.add_child(panel)
	Jelly.panel(panel)
	Jelly.cover(_pause_overlay)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 16)
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(column)
	column.add_child(_pause_label("пауза", Style.FONT_CAPTION, Style.INK_3))
	column.add_child(_pause_label(def.verb, Style.FONT_H1, Style.INK))
	column.add_child(_pause_label(def.hint, Style.FONT_BODY, Style.INK_2))
	var inputs := HBoxContainer.new()
	inputs.alignment = BoxContainer.ALIGNMENT_CENTER
	inputs.mouse_filter = Control.MOUSE_FILTER_IGNORE
	inputs.add_child(HintPill.for_inputs(def.inputs, def.mouse_hint))
	column.add_child(inputs)
	# «Настройки» (#81) поверх паузы; «В меню» (#71): выход к началу этого спринта, сид
	# мини-игры будет другой.
	for text in ["Продолжить", "Настройки", "В меню"]:
		var b := PanelContainer.new()
		b.custom_minimum_size = Vector2(0, Style.BUTTON_HEIGHT)
		b.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var l := _pause_label(text, Style.FONT_H2, Style.INK)
		l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		b.add_child(l)
		column.add_child(b)
		_pause_buttons.append(b)
		_pause_lifts.append(Jelly.button(b))
	_resume_button = _pause_buttons[0]
	_menu_button = _pause_buttons[2]
	_refresh_pause_focus()
	var hint := HBoxContainer.new()
	hint.alignment = BoxContainer.ALIGNMENT_CENTER
	hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hint.add_child(HintPill.make(tr("↑ ↓ выбрать · %s или Esc продолжить") % GameInput.key(GameInput.A)))
	column.add_child(hint)


## Кнопка в фокусе тёмная на бортике, другая `surface-2`.
func _refresh_pause_focus() -> void:
	for i in _pause_buttons.size():
		var b := _pause_buttons[i]
		var on := i == _pause_focus
		b.add_theme_stylebox_override("panel", Style.flat(Style.INK if on else Style.SURFACE_2, Style.R_CTL, Color.TRANSPARENT, 0))
		(b.get_child(0) as Label).add_theme_color_override("font_color", Style.SURFACE_SOLID if on else Style.INK)
		_pause_lifts[i].focused = on


## Настройки поверх карточки паузы; пауза ждёт, пока их закроют.
func _open_options() -> void:
	_options = OptionsScreen.new()
	_options.closed.connect(func() -> void:
		_options.queue_free()
		_options = null)
	_pause_overlay.add_child(_options)


func _pause_label(text: String, font_size: int, color: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", color)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


func _update_timer_bar() -> void:
	if _terminal_timer != null:
		_terminal_timer.queue_redraw()
	if _timer_bar == null:
		return
	var frac := time_left / time_limit if time_limit > 0.0 else 0.0
	_timer_bar.size = Vector2(size.x * frac, TIMER_HEIGHT)
	var danger := time_left <= DANGER_SECONDS
	if danger and _timer_bar.color != Style.DANGER:
		Jelly.poke(_timer_bar, 3.0)
	_timer_bar.color = Style.DANGER if danger else Style.accent(0)
