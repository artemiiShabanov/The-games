extends "res://scripts/minigames/inverted.gd"
## Один лабиринт «Выведи» внутри профилировщика. Ввод и время ведёт лента.

const ROUTE_DEF := preload("res://resources/minigames/inverted.tres")

var solved := false
var _board_anchor := -Vector2.ONE * (N / 2.0)
var _token_anchor := Vector2.ZERO


func open(difficulty: float, seed_value: int, index: int, max_steps: int) -> void:
	setup(ROUTE_DEF, difficulty, seed_value)
	maze_index = index
	_on_start()
	var path := _path_to_exit()
	if path.size() > max_steps + 1:
		exit_cell = path[max_steps]
		_place_switches()
	maze_path = maxi(1, mini(path.size() - 1, max_steps))


func quality() -> float:
	var left := _path_to_exit().size() - 1
	return clampf(float(maze_path - left) / (maze_path + bumps), 0.0, 1.0)


func step(delta: float) -> void:
	if AutoTest.bot_active():
		_bot_step(delta)
	_on_tick(delta)


func move(action: StringName) -> void:
	match action:
		GameInput.UP:
			_press(0)
		GameInput.RIGHT:
			_press(1)
		GameInput.DOWN:
			_press(2)
		GameInput.LEFT:
			_press(3)


func _arrived() -> void:
	if cell == exit_cell:
		solved = true
		_done_sound.play()
	else:
		super()


func _flip_mode() -> void:
	# Новое неподвижное основание остаётся в точке, где оно было в момент переключения.
	var origin := board_origin()
	var token := token_position()
	super()
	_board_anchor = origin
	_token_anchor = token


func board_origin() -> Vector2:
	if moves_board():
		return _token_anchor - _cell_position() - _impact_offset()
	return _board_anchor


func token_position() -> Vector2:
	if moves_board():
		return _token_anchor
	return _board_anchor + _cell_position() + _impact_offset()


func _cell_position() -> Vector2:
	return anim_from.lerp(anim_to, ease(anim, -1.8)) + Vector2(0.5, 0.5)


func _impact_offset() -> Vector2:
	return shake_dir * (sin(shake * 50.0) * 8.0 * shake / (SHAKE_SECONDS * CELL))


func moves_board() -> bool:
	return mode == Mode.MAZE


func box_color() -> Color:
	return _dot_color()


func mode_caption() -> String:
	return tr("ДВИЖЕТСЯ КОРОБКА") if mode == Mode.DOT else tr("ДВИЖЕТСЯ ЛАБИРИНТ")


func _draw() -> void:
	pass
