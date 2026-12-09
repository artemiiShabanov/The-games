extends Control
## Мышь в мини-играх (#83) без живой мыши: синтетические события мыши через
## `Input.parse_input_event`, бот выключен. На каждую игру клик, колесо или ведение в нужную
## точку поля и проверка, что сработало то же, что от клавиши (`Minigame.mouse_last_action`)
## или прямое действие (курсор, цвет, частота, наводка луча). Плюс фокус паузы наведением и
## живая пилюля ввода. Запуск: `sh tools/autotest.sh --scene=mouse_test --frames=1500`.

var game: Minigame


func _ready() -> void:
	AutoTest.bot_mode = AutoTest.BotMode.OFF
	AutoTest.require("mouse_test")
	AutoTest.note("mouse_test: растяжка окна %s" % get_tree().root.get_final_transform())
	_run.call_deferred()


func _run() -> void:
	await _generic()
	await _puck_contact()
	await _decide_cards()
	await _inverted()
	await _fit_frame()
	await _patch_line()
	await _in_time()
	await _repeat()
	await _mole()
	await _pairs()
	await _mash()
	await _stack()
	await _doorway()
	await _flood_fill()
	await _tune()
	await _spot()
	await _pause_hover()
	await _pill()
	_close()
	AutoTest.note("mouse_test: все игры")
	AutoTest.fulfill("mouse_test")


# --- Случаи -------------------------------------------------------------------------------

## Игры без своей мыши: левая кнопка = ␣ (держится, пока зажата), правая = Ctrl.
func _generic() -> void:
	for id: StringName in [&"runner", &"fishing", &"lights_out", &"rings", &"putt"]:
		await _open(id)
		await _button(Vector2(960, 540), MOUSE_BUTTON_LEFT, true)
		_check(game.mouse_last_action == GameInput.A, "%s: левая кнопка не A" % id)
		_check(Input.is_action_pressed(GameInput.A), "%s: A не держится кнопкой" % id)
		await _button(Vector2(960, 540), MOUSE_BUTTON_LEFT, false)
		_check(not Input.is_action_pressed(GameInput.A), "%s: A не отпущено" % id)
	await _open(&"runner")
	await _click(Vector2(960, 540))
	_check(not game.get("grounded"), "runner: клик не прыгает")
	await _open(&"fishing")
	await _button(Vector2(960, 540), MOUSE_BUTTON_LEFT, true)
	_check(game.call("_holding"), "fishing: кнопка не держит столбик")
	await _button(Vector2(960, 540), MOUSE_BUTTON_LEFT, false)
	_check(not game.call("_holding"), "fishing: столбик держится после отпускания")


func _puck_contact() -> void:
	await _open(&"putt")
	var pos := Vector2(960, 540)
	await _button(pos, MOUSE_BUTTON_LEFT, true)
	await _until(func() -> bool: return game.get("power") >= 0.26)
	await _button(pos, MOUSE_BUTTON_LEFT, false)
	await _until(func() -> bool: return not game.get("moving"))
	var first_rest: float = game.get("positions")[0]
	await _button(pos, MOUSE_BUTTON_LEFT, true)
	await _until(func() -> bool: return game.get("power") >= 0.52)
	await _button(pos, MOUSE_BUTTON_LEFT, false)
	await _until(func() -> bool: return not game.get("moving"))
	_check(game.get("shots") == 2 and game.get("positions")[0] > first_rest + 0.05,
			"putt: второй бросок должен сдвинуть первую шайбу")


func _decide_cards() -> void:
	await _open(&"decide_cards")
	await _until(func() -> bool: return game.call("_active") != null)
	await _click(Vector2(960, 200))
	_check(game.mouse_last_action == GameInput.UP and int(game.get("decided")) == 1, "decide_cards: клик выше не принял")
	await _until(func() -> bool: return game.call("_active") != null)
	await _click(Vector2(960, 900), MOUSE_BUTTON_RIGHT)
	_check(game.mouse_last_action == GameInput.DOWN and int(game.get("decided")) == 2, "decide_cards: правая не отклонила")


func _inverted() -> void:
	await _open(&"inverted")
	var cell: Vector2i = game.get("cell")
	var dirs: Array[Vector2i] = [Vector2i(0, -1), Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0)]
	var d := 0
	while game.call("_has_wall", cell, d):
		d += 1
	game.call("_layout")
	var dot: Vector2 = game.get("_dot_screen")
	await _click(dot + Vector2(dirs[d]) * 200.0)
	_check(game.get("cell") == cell + dirs[d], "inverted: клик со стороны не сдвинул точку")


func _fit_frame() -> void:
	await _open(&"fit_frame")
	var sides := int(game.get("stencil_sides"))
	await _wheel(Vector2(960, 540), sides < 7)
	_check(int(game.get("stencil_sides")) == sides + (1 if sides < 7 else -1), "fit_frame: колесо не меняет стороны")
	await _click(Vector2(300, 540))
	_check(game.mouse_last_action == GameInput.LEFT, "fit_frame: клик слева не влево")
	await _click(Vector2(1600, 540))
	_check(game.mouse_last_action == GameInput.RIGHT, "fit_frame: клик справа не вправо")


func _patch_line() -> void:
	await _open(&"patch_line")
	var mid: float = game.call("_lane_mid")
	await _click(Vector2(960, mid - 150.0))
	_check(game.mouse_last_action == GameInput.UP, "patch_line: клик выше не ↑")
	await _click(Vector2(960, mid + 150.0))
	_check(game.mouse_last_action == GameInput.DOWN, "patch_line: клик ниже не ↓")
	await _wheel(Vector2(960, 540), true)
	_check(game.mouse_last_action == GameInput.UP, "patch_line: колесо вверх не ↑")


func _in_time() -> void:
	await _open(&"in_time")
	var actions: Array[StringName] = [GameInput.LEFT, GameInput.DOWN, GameInput.RIGHT]
	for lane in 3:
		var at := Vector2(float(game.call("_lane_x", lane)), 600.0)
		await _button(at, MOUSE_BUTTON_LEFT, true)
		var action := actions[lane]
		_check(game.mouse_last_action == action and Input.is_action_pressed(action), "in_time: дорожка %d не жмётся" % lane)
		await _button(at, MOUSE_BUTTON_LEFT, false)
		_check(not Input.is_action_pressed(action), "in_time: дорожка %d не отпущена" % lane)


func _repeat() -> void:
	# Неверные клавиши копят ошибки, поэтому каждая клавиша на свежей игре.
	var keys: Array[StringName] = [GameInput.LEFT, GameInput.UP, GameInput.DOWN, GameInput.RIGHT, GameInput.A]
	for i in keys.size():
		await _open(&"repeat")
		await _click(game.call("_pad_center", i))
		_check(game.mouse_last_action == keys[i], "repeat: клик по клавише %s" % keys[i])
	game.mouse_last_action = &""
	await _click(Vector2(60, 1000))
	_check(game.mouse_last_action == &"", "repeat: клик мимо клавиш что-то нажал")


func _mole() -> void:
	await _open(&"mole")
	var c: Vector2 = game.call("_center")
	for pair: Array in [[Vector2(0, -200), GameInput.UP], [Vector2(220, 0), GameInput.RIGHT],
			[Vector2(0, 200), GameInput.DOWN], [Vector2(-220, 30), GameInput.LEFT]]:
		await _click(c + (pair[0] as Vector2))
		_check(game.mouse_last_action == pair[1], "mole: клик по лунке %s" % pair[1])
		await _frames(25)

	# Hit a visible target through the same mouse input path.
	await _open(&"mole")
	game.set_process(false)
	game.call("_pop")
	var port := 0
	while not game.call("is_up",port):
		port += 1
	await _click(game.call("_hole_pos",port))
	_check(game.get("hits") == 1, "mole: попадание по открытой мишени")


func _pairs() -> void:
	await _open(&"pairs")
	await _move(game.call("_card_home", 5))
	_check(game.get("cursor") == game.call("_cell", 5), "pairs: наведение не двигает курсор")
	await _click(game.call("_card_home", 2))
	var open: Array[bool] = game.get("open")
	_check(open[2] and game.get("cursor") == game.call("_cell", 2), "pairs: клик не открыл карточку")


## «Разгони» (#89): левая кнопка ←, правая →; по очереди толкают бегунка, одна дважды нет.
func _mash() -> void:
	await _open(&"mash")
	await _click(Vector2(960, 540))
	_check(game.mouse_last_action == GameInput.LEFT, "mash: левая кнопка не ←")
	await _button(Vector2(960, 540), MOUSE_BUTTON_RIGHT, true)
	await _button(Vector2(960, 540), MOUSE_BUTTON_RIGHT, false)
	_check(game.mouse_last_action == GameInput.RIGHT, "mash: правая кнопка не →")
	_check(int(game.get("presses")) == 2, "mash: две кнопки по очереди дали %d толчков" % int(game.get("presses")))
	await _click(Vector2(960, 540))
	await _click(Vector2(960, 540))
	_check(int(game.get("presses")) == 3, "mash: левая дважды толкнула дважды")


## «Поставь» (#97): клик роняет блок, как A.
func _stack() -> void:
	await _open(&"stack")
	_check(int(game.get("phase")) == 0, "stack: блок не едет до клика")
	await _click(Vector2(960, 540))
	_check(game.mouse_last_action == GameInput.A, "stack: клик не A")
	_check(int(game.get("phase")) != 0, "stack: клик не уронил блок")


## «Проверни» (#111): колесо крутит фигуру шагами, ведение с зажатой кнопкой плавно, клик сам
## ничего не жмёт.
func _doorway() -> void:
	await _open(&"doorway")
	var before := float(game.get("angle"))
	await _wheel(Vector2(960, 540), false)
	_check(is_equal_approx(wrapf(float(game.get("angle")) - before, -180.0, 180.0), 15.0), "doorway: колесо вниз не повернуло на шаг по часовой")
	await _wheel(Vector2(960, 540), true)
	_check(is_equal_approx(float(game.get("angle")), before), "doorway: колесо вверх не вернуло фигуру")
	await _button(Vector2(900, 540), MOUSE_BUTTON_LEFT, true)
	await _move(Vector2(1000, 540), Vector2(100, 0))
	await _button(Vector2(1000, 540), MOUSE_BUTTON_LEFT, false)
	_check(is_equal_approx(wrapf(float(game.get("angle")) - before, -180.0, 180.0), 45.0), "doorway: ведение на 100 пикселей повернуло на %.1f, не на 45" % wrapf(float(game.get("angle")) - before, -180.0, 180.0))
	var held := float(game.get("angle"))
	await _move(Vector2(1100, 540), Vector2(100, 0))
	_check(is_equal_approx(float(game.get("angle")), held), "doorway: фигура крутится без зажатой кнопки")
	_check(not Input.is_action_pressed(GameInput.A), "doorway: клик зажал A")


func _flood_fill() -> void:
	await _open(&"flood_fill")
	await _frames(30)
	await _move(game.call("_swatch_center", 1))
	_check(int(game.get("sel")) == 1, "flood_fill: наведение не выбирает цвет")
	await _click(game.call("_swatch_center", 2))
	_check(int(game.get("sel")) == 2 and int(game.get("used")) == 1, "flood_fill: клик по цвету не залил")
	# Клетка не цвета угла: её заливка это ход.
	var shown: PackedInt32Array = game.get("shown")
	var n := int(game.get("n"))
	var step := 560.0 / n
	var last := n * n - 1
	while last > 0 and shown[last] == shown[0]:
		last -= 1
	var at := Vector2((1920 - 560) / 2.0, (1080 - 560) / 2.0 - 40.0) + Vector2(last % n + 0.5, last / n + 0.5) * step
	await _click(at)
	_check(int(game.get("sel")) == shown[last] and int(game.get("used")) == 2, "flood_fill: клик по клетке не залил её цветом")


func _tune() -> void:
	await _open(&"tune")
	var f := float(game.get("freq"))
	var a := float(game.get("amp"))
	var from := Vector2(960, 540)
	await _button(from, MOUSE_BUTTON_LEFT, true)
	for i in 4:
		await _move(from + Vector2(20.0 * (i + 1), -13.0 * (i + 1)), Vector2(20, -13))
	await _button(from + Vector2(80, -52), MOUSE_BUTTON_LEFT, false)
	_check(float(game.get("freq")) > f, "tune: ведение вправо не подняло частоту")
	_check(float(game.get("amp")) > a, "tune: ведение вверх не подняло амплитуду")
	_check(game.mouse_last_action != GameInput.A, "tune: ведение зафиксировало волну")
	await _click(from)
	_check(game.mouse_last_action != GameInput.A, "tune: клик жмёт A, а фиксация теперь сама")


func _spot() -> void:
	await _open(&"spot")
	var cell := Vector2i(1, 2)
	await _move((game.call("_cell_rect", 1, cell) as Rect2).get_center())
	_check(game.get("cursor") == cell, "spot: наведение на правую картинку не двигает рамку")
	await _move((game.call("_cell_rect", 0, Vector2i(4, 3)) as Rect2).get_center())
	_check(game.get("cursor") == Vector2i(4, 3), "spot: наведение на левую картинку не двигает рамку")
	var before := int(game.get("found")) + int(game.get("errors"))
	await _click((game.call("_cell_rect", 1, cell) as Rect2).get_center())
	_check(game.mouse_last_action == GameInput.A, "spot: клик не отмечает")
	_check(int(game.get("found")) + int(game.get("errors")) == before + 1, "spot: отметка не засчитана")


## Наведение на кнопку паузы переносит фокус.
func _pause_hover() -> void:
	await _open(&"runner")
	game.pause()
	await _frames(2)
	var menu: Control = game.get("_menu_button")
	var resume: Control = game.get("_resume_button")
	await _move(MouseUi.rect_of(menu).get_center())
	_check(int(game.get("_pause_focus")) == 2, "пауза: наведение на «В меню» не переносит фокус")
	await _move(MouseUi.rect_of(resume).get_center())
	_check(int(game.get("_pause_focus")) == 0, "пауза: наведение на «Продолжить» не переносит фокус")
	await _click(MouseUi.rect_of(resume).get_center())
	_check(not game.paused, "пауза: клик по «Продолжить» не продолжил")


## Пилюля ввода всегда клавиатурная (решение 2026-11-14): клик мыши её не меняет.
func _pill() -> void:
	await _open(&"runner")
	await _click(Vector2(960, 540))
	await _frames(2)
	var pill := _find_pill(game)
	_check(pill != null and pill.label().text == GameInput.key(GameInput.A), "пилюля: после клика мыши не клавиша")
	var key := InputEventKey.new()
	key.keycode = KEY_SHIFT
	key.pressed = true
	Input.parse_input_event(key)
	await _frames(2)
	key = key.duplicate() as InputEventKey
	key.pressed = false
	Input.parse_input_event(key)
	await _frames(2)
	_check(pill.label().text == GameInput.key(GameInput.A), "пилюля: после клавиши не клавиша")


# --- Помощники ----------------------------------------------------------------------------

func _open(id: StringName) -> void:
	_close()
	var def := MinigamePool.find(MinigamePool.load_all(), id)
	game = def.scene.instantiate() as Minigame
	game.setup(def, 0.0, 3)
	add_child(game)
	game.start()
	await _frames(3)


func _close() -> void:
	if game != null:
		game.queue_free()
		remove_child(game)
		game = null


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _until(cond: Callable, limit := 300) -> void:
	for i in limit:
		if cond.call():
			return
		await get_tree().process_frame
	AutoTest.fail("mouse_test: не дождались условия")


func _button(pos: Vector2, button: MouseButton, pressed: bool) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = button
	e.pressed = pressed
	e.position = _to_window(pos)
	e.global_position = e.position
	if pressed:
		e.button_mask = MouseButtonMask.MOUSE_BUTTON_MASK_LEFT if button == MOUSE_BUTTON_LEFT else MouseButtonMask.MOUSE_BUTTON_MASK_RIGHT
	Input.parse_input_event(e)
	await _frames(2)


func _click(pos: Vector2, button := MOUSE_BUTTON_LEFT) -> void:
	await _button(pos, button, true)
	await _button(pos, button, false)


func _wheel(pos: Vector2, up: bool) -> void:
	await _button(pos, MOUSE_BUTTON_WHEEL_UP if up else MOUSE_BUTTON_WHEEL_DOWN, true)
	await _button(pos, MOUSE_BUTTON_WHEEL_UP if up else MOUSE_BUTTON_WHEEL_DOWN, false)


func _move(pos: Vector2, relative := Vector2.ZERO) -> void:
	var e := InputEventMouseMotion.new()
	e.position = _to_window(pos)
	e.global_position = e.position
	e.relative = get_tree().root.get_final_transform().basis_xform(relative)
	if Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		e.button_mask = MouseButtonMask.MOUSE_BUTTON_MASK_LEFT
	Input.parse_input_event(e)
	await _frames(2)


## События идут в окно: точку поля (1920×1080) переводим растяжкой окна, без окна она другая.
func _to_window(pos: Vector2) -> Vector2:
	return get_tree().root.get_final_transform() * pos


func _check(ok: bool, what: String) -> void:
	if not ok:
		AutoTest.fail("mouse_test: " + what)


func _find_pill(node: Node) -> HintPill:
	for child in node.get_children():
		if child is HintPill:
			return child as HintPill
		var found := _find_pill(child)
		if found != null:
			return found
	return null
