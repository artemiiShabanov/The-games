extends "res://scripts/minigames/flood_fill.gd"
## Один и тот же кадр сначала сравниваем с образцом, потом заливаем из найденной клетки.

const Depth := preload("res://scripts/minigames/workbench_depth.gd")
const MERGE_SECONDS := 0.45
const PIXEL_LIFE := 0.38
const FILL_LIFT_SECONDS := 0.24
const PREVIEW_SIZE := 144.0
const CANVAS_SIZE := 448.0
const INSPECTOR_WIDTH := 312.0
const TITLE_HEIGHT := 52.0
const TAB_HEIGHT := 42.0
const STATUS_HEIGHT := 48.0
const SWATCH_SIZE := 62.0
const PALETTE_WIDTH := 154.0
const SWATCH_PITCH := 74.0
const SPRITE_MASKS := [
	["000010000", "000111000", "001111100", "011111110", "111111111",
		"011111110", "001111100", "000111000", "000010000"],
	["000111100", "001111000", "011110000", "111111110", "001111100",
		"000111000", "001110000", "001100000", "010000000"],
	["010000010", "001000100", "011111110", "110111011", "111111111",
		"101111101", "101000101", "001101100", "000000000"],
	["000111000", "001111100", "001010100", "001111100", "011111110",
		"011111110", "001111100", "001010100", "011010110"],
]

var cursor := Vector2i.ZERO
var wrong_color := 0
var searching := true
var found_difference := false
var _starting_area := 0
var merged_at := 0.0
var hint_at := 0.0
var pixel_at := -1.0
var exhausted_at := INF
var sprite_mask := PackedByteArray()

@onready var _depth: Depth = $Depth
@onready var _ink: Node2D = $Ink


func _ready() -> void:
	_ink.draw.connect(_draw_workspace_marks)


func _new_picture() -> void:
	picture = PICTURES - 1
	n = size_n
	k = colors_n
	_random_grid()
	fill_origin = rng.randi_range(0, grid.size() - 1)
	wrong_color = (grid[fill_origin] + rng.randi_range(1, k - 1)) % k
	cursor = Vector2i(n / 2, n / 2)
	shown = grid.duplicate()
	change_at.resize(grid.size())
	budget = _greedy_length() + slack
	_starting_area = _region(grid).size()
	_build_sprite_mask()
	hint_at = time_limit * def.param(&"hint_share", t, 0.55)


func _unhandled_input(event: InputEvent) -> void:
	if not running or event.is_echo():
		return
	if not searching:
		if not _palette_ready() or done_left > 0.0 or used >= budget:
			return
		if event.is_action_pressed(GameInput.UP):
			_select_color(wrapi(sel - 1, 0, k))
		elif event.is_action_pressed(GameInput.DOWN):
			_select_color(wrapi(sel + 1, 0, k))
		elif GameInput.is_a(event):
			_fill(sel)
		else:
			return
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed(GameInput.LEFT):
		_move_cursor(Vector2i.LEFT)
	elif event.is_action_pressed(GameInput.RIGHT):
		_move_cursor(Vector2i.RIGHT)
	elif event.is_action_pressed(GameInput.UP):
		_move_cursor(Vector2i.UP)
	elif event.is_action_pressed(GameInput.DOWN):
		_move_cursor(Vector2i.DOWN)
	elif GameInput.is_a(event):
		_mark()
	else:
		return
	get_viewport().set_input_as_handled()


func _move_cursor(step: Vector2i) -> void:
	cursor = (cursor + step).clamp(Vector2i.ZERO, Vector2i.ONE * (n - 1))
	sfx(MiniSfx.Kind.TAP)


func _mark() -> void:
	if cursor.y * n + cursor.x != fill_origin:
		errors += 1
		sfx(MiniSfx.Kind.MISS)
		return
	searching = false
	found_difference = true
	merged_at = elapsed
	sel = (grid[fill_origin] + 1) % k
	pixel_at = elapsed
	sfx(MiniSfx.Kind.HIT)


func _on_mouse(event: InputEventMouse) -> bool:
	if event is InputEventMouseMotion:
		if searching:
			_point_at(event.position)
		elif _palette_ready() and used < budget and done_left <= 0.0:
			var color := _swatch_at(event.position)
			if color >= 0:
				_select_color(color)
	return false


func _mouse_action(button: MouseButton, pos: Vector2) -> StringName:
	if button != MOUSE_BUTTON_LEFT:
		return &""
	if searching:
		return GameInput.A if _point_at(pos) else &""
	if not _palette_ready() or done_left > 0.0 or used >= budget:
		return &""
	var color := _swatch_at(pos)
	if color < 0:
		var cell := _cell_at(pos)
		if cell < 0:
			return &""
		color = shown[cell]
	_select_color(color)
	return GameInput.A


func _palette_ready() -> bool:
	return not searching and elapsed >= merged_at + MERGE_SECONDS


func _select_color(color: int) -> void:
	if sel != color:
		sel = color
		sfx(MiniSfx.Kind.TAP, 720.0, 1.0 + color * 0.08, -6.0)


func _fill(color: int) -> void:
	if used >= budget or done_left > 0.0:
		return
	super(color)
	if used == budget and not finished_all:
		# Последняя волна должна отрисоваться прежде, чем спринт отдаст частичный результат.
		var wave_end := elapsed
		for change_time in change_at:
			wave_end = maxf(wave_end, change_time)
		exhausted_at = wave_end + DONE_PAUSE


func _on_tick(delta: float) -> void:
	super(delta)
	if elapsed >= exhausted_at:
		finish_score(_score())


func _build_sprite_mask() -> void:
	var shape: Array = SPRITE_MASKS[rng.randi_range(0, SPRITE_MASKS.size() - 1)]
	sprite_mask.resize(n * n)
	for y in n:
		var row: String = shape[int((y + 0.5) * shape.size() / n)]
		for x in n:
			sprite_mask[y * n + x] = int(row[int((x + 0.5) * row.length() / n)] == "1")


func _point_at(pos: Vector2) -> bool:
	for side in [-1, 1]:
		var cell := (pos - _canvas_origin(float(side))) / (CANVAS_SIZE / n)
		if Rect2(Vector2.ZERO, Vector2.ONE * n).has_point(cell):
			cursor = Vector2i(cell)
			return true
	return false


func _score() -> float:
	mistakes = errors
	if not found_difference:
		return 0.0
	var coverage := float(_region(grid).size() - _starting_area) / maxi(1, grid.size() - _starting_area)
	var search_weight := def.param(&"search_weight", t, 0.25)
	var precision := float(budget) / maxi(1, budget + errors)
	return lerpf(search_weight, 1.0, coverage) * precision


func summary() -> String:
	return "spot=%d; area=%d/%d; moves=%d/%d; errors=%d" % [int(found_difference),
			_region(grid).size(), grid.size(), used, budget, errors]  # i18n: skip


func _bot_step(delta: float) -> bool:
	if AutoTest.bot_mode != AutoTest.BotMode.WIN:
		return false
	if searching:
		if elapsed >= BOT_STEP:
			cursor = Vector2i(fill_origin % n, fill_origin / n)
			_mark()
		return false
	if elapsed < merged_at + MERGE_SECONDS:
		return false
	return super(delta)


func _jelly_fill(_region_cells: Array[int], _color: int, _missed: bool) -> void:
	pass


func _editor() -> Rect2:
	if Style.terminal():
		return Rect2(Vector2.ZERO, size)
	return Rect2(14, 34, size.x - 28, size.y - 68)


func _workspace() -> Rect2:
	var editor := _editor()
	var top := TITLE_HEIGHT + TAB_HEIGHT
	return Rect2(
		editor.position + Vector2(0, top),
		editor.size - Vector2(INSPECTOR_WIDTH, top + STATUS_HEIGHT)
	)


func _canvas_origin(side: float) -> Vector2:
	var workspace := _workspace()
	var center := workspace.get_center()
	return center - Vector2.ONE * CANVAS_SIZE / 2.0 + Vector2(side * workspace.size.x * 0.25, 16)


func _cell_at(pos: Vector2) -> int:
	var cell := (pos - _canvas_origin(0.0)) / (CANVAS_SIZE / n)
	if not Rect2(Vector2.ZERO, Vector2.ONE * n).has_point(cell):
		return -1
	return int(cell.y) * n + int(cell.x)


func _swatch_center(color: int) -> Vector2:
	var palette := _palette_rect()
	return palette.position + Vector2(PALETTE_WIDTH / 2.0, 80.0 + color * SWATCH_PITCH)


func _palette_rect() -> Rect2:
	var canvas := _canvas_origin(0.0)
	var height := 158.0 + (k - 1) * SWATCH_PITCH
	return Rect2(canvas.x + CANVAS_SIZE + 38.0, canvas.y + (CANVAS_SIZE - height) / 2.0, PALETTE_WIDTH, height)

func _swatch_rect(color: int) -> Rect2:
	return Rect2(_swatch_center(color) - Vector2.ONE * SWATCH_SIZE / 2.0, Vector2.ONE * SWATCH_SIZE)


func _swatch_at(pos: Vector2) -> int:
	for color in k:
		if _swatch_rect(color).has_point(pos):
			return color
	return -1


func _draw() -> void:
	if grid.is_empty():
		return
	_depth.begin_frame()
	_draw_editor()
	_draw_workspace()
	_draw_inspector()
	_depth.end_frame()
	_ink.queue_redraw()


func _draw_editor() -> void:
	var editor := _editor()
	var workspace := _workspace()
	var title := Rect2(editor.position, Vector2(editor.size.x, TITLE_HEIGHT))
	var tabs := Rect2(editor.position + Vector2(0, TITLE_HEIGHT), Vector2(editor.size.x, TAB_HEIGHT))
	var status := Rect2(Vector2(editor.position.x, workspace.end.y), Vector2(editor.size.x, STATUS_HEIGHT))
	draw_rect(editor, Style.BG)
	draw_rect(title, Style.SURFACE_2)
	draw_rect(tabs, Style.SURFACE_SOLID)
	draw_rect(status, Style.SURFACE_2)
	if not Style.terminal():
		draw_rect(editor, Style.INK_3, false, 2.0)
	for y in [title.end.y, tabs.end.y, status.position.y]:
		draw_line(Vector2(editor.position.x, y), Vector2(editor.end.x, y), Style.INK_3)
	draw_rect(Rect2(title.position + Vector2(21, 20), Vector2(12, 12)), Style.INK)
	_text(title.position + Vector2(47, 34), tr("РЕДАКТОР СПРАЙТОВ"), 23, Style.INK)
	_text(Vector2(editor.end.x - 228, title.position.y + 32), "sprite_%04x.pix" % (rng.seed & 0xffff), 18, Style.INK_2)
	var compare := tr("Сравнение")
	var fill := tr("Заливка")
	_text(tabs.position + Vector2(22, 27), compare, 19, Style.INK if searching else Style.INK_2)
	_text(tabs.position + Vector2(196, 27), fill, 19, Style.INK_2 if searching else Style.INK)
	var tab_x := tabs.position.x + (22.0 if searching else 196.0)
	draw_line(Vector2(tab_x, tabs.end.y - 2), Vector2(tab_x + 126, tabs.end.y - 2), Style.INK, 3.0)
	var message := tr("Отметь изменённый пиксель") if searching else tr("Залей сетку в один цвет")
	if finished_all:
		message = tr("Спрайт готов")
	elif used >= budget:
		message = tr("Ходы закончились")
	_text(status.position + Vector2(22, 31), message, 20, Style.SUCCESS if finished_all else Style.INK)
	_text(Vector2(editor.end.x - 230, status.position.y + 31), "%02d × %02d px" % [n, n], 18, Style.INK_2)


func _draw_workspace() -> void:
	var merge := _merge_progress()
	var work := _canvas_origin(1.0 - merge)
	if merge < 1.0:
		_draw_grid(_canvas_origin(merge - 1.0), false, true, 1.0 - smoothstep(0.35, 1.0, merge))
	_draw_grid(work, searching, false)
	if searching:
		var reference := _canvas_origin(-1.0)
		_text(reference + Vector2(0, -22), tr("ОБРАЗЕЦ"), 17, Style.INK_2)
		_text(work + Vector2(0, -22), tr("РАБОЧАЯ КОПИЯ"), 17, Style.INK)
		return
	if _palette_ready():
		_text(work + Vector2(0, -22), tr("РАБОЧАЯ КОПИЯ"), 17, Style.INK)
		_draw_palette()
	_draw_pixels(_pixel_rect(work, fill_origin).get_center())


func _merge_progress() -> float:
	return 0.0 if searching else smoothstep(0.0, MERGE_SECONDS, elapsed - merged_at)


func _draw_workspace_marks() -> void:
	var work := _canvas_origin(1.0 - _merge_progress())
	if searching:
		var selected := cursor.y * n + cursor.x
		_ink.draw_rect(_pixel_rect(_canvas_origin(-1.0), selected).grow(2), Style.INK_2, false, 2.0)
		if elapsed >= hint_at:
			_ink.draw_rect(_pixel_rect(work, fill_origin).grow(2), Style.FOCUS, false, 3.0)
		_ink.draw_rect(_pixel_rect(work, selected).grow(2), Style.INK, false, 4.0)
		return
	if _palette_ready():
		_ink.draw_rect(_swatch_rect(sel).grow(3), Style.INK, false, 3.0)
	var center := _pixel_rect(work, fill_origin).get_center()
	_ink.draw_line(center - Vector2(9, 0), center + Vector2(9, 0), Style.BG, 4.0)
	_ink.draw_line(center - Vector2(0, 9), center + Vector2(0, 9), Style.BG, 4.0)


func _pixel_rect(origin: Vector2, cell: int) -> Rect2:
	var step := CANVAS_SIZE / n
	return Rect2(origin + Vector2(cell % n, cell / n) * step, Vector2.ONE * (step - CELL_GAP))


func _pixel_color(index: int) -> Color:
	if Style.terminal():
		match index:
			1:
				return Color("#197DBB")
			3:
				return Color("#F7F5F0")
	return Style.accent(index)


func _draw_grid(origin: Vector2, difference: bool, reference: bool, opacity := 1.0) -> void:
	var canvas := Rect2(origin, Vector2.ONE * CANVAS_SIZE)
	var z := 22.0 if reference else 46.0
	var frame := canvas.grow(12.0)
	_depth.plate(frame, Color(Style.INK_3.lerp(Style.SURFACE_2, 0.35), opacity), 16.0, z)
	_depth.plate(frame.grow(-3.0), Color(Style.SURFACE_2, opacity), 0.0, z + 1.0)
	var pixel_depth := minf(6.0, CANVAS_SIZE / n * 0.1)
	for cell in grid.size():
		var color := grid[cell] if reference else shown[cell]
		if difference and cell == fill_origin:
			color = wrong_color
		var lift := 0.0
		if Options.motion and not searching and change_at[cell] > 0.0:
			var age := elapsed - change_at[cell]
			if age >= 0.0:
				lift = 1.0 - smoothstep(0.0, FILL_LIFT_SECONDS, age)
		var face := _pixel_color(color).lerp(Style.INK, lift * 0.28)
		_depth.plate(_pixel_rect(origin, cell).grow(-2.0), Color(face, opacity),
				pixel_depth + lift * 7.0, z + 9.0 + lift * 8.0)


func _draw_inspector() -> void:
	var workspace := _workspace()
	var panel := Rect2(workspace.end.x, workspace.position.y, INSPECTOR_WIDTH, workspace.size.y)
	draw_rect(panel, Style.SURFACE_SOLID)
	draw_line(panel.position, panel.position + Vector2(0, panel.size.y), Style.INK_3)
	var preview_y := 40.0
	if not _palette_ready():
		_text(panel.position + Vector2(24, 40), tr("КУРСОР"), 18, Style.INK_2)
		_text(panel.position + Vector2(24, 78), "X %02d    Y %02d" % [cursor.x + 1, cursor.y + 1], 23, Style.INK)
		_panel_rule(panel, 108)
		preview_y = 146.0
	_text(panel.position + Vector2(24, preview_y), tr("ПРЕДПРОСМОТР"), 18, Style.INK)
	_draw_preview(Rect2(panel.get_center().x - PREVIEW_SIZE / 2.0, panel.position.y + preview_y + 22,
			PREVIEW_SIZE, PREVIEW_SIZE))
	if errors > 0:
		_text(panel.position + Vector2(24, preview_y + 201), "%s %02d" % [tr("Ошибки"), errors], 17, Style.DANGER)


func _draw_palette() -> void:
	var panel := _palette_rect()
	draw_rect(panel, Style.SURFACE_2)
	draw_rect(panel, Style.INK_3, false, 1.0)
	_text(panel.position + Vector2(23, 30), tr("ПАЛИТРА"), 21, Style.INK)
	for color in k:
		var swatch := _swatch_rect(color)
		_depth.plate(swatch, _pixel_color(color), 9.0 if color == sel else 6.0, 30.0)
	var remaining := "%02d / %02d" % [budget - used, budget]
	_text(panel.end + Vector2(-PALETTE_WIDTH + 12, -14), "%s %s" % [tr("ХОДЫ"), remaining], 18, Style.INK)


func _panel_rule(panel: Rect2, y: float) -> void:
	draw_line(panel.position + Vector2(24, y), panel.position + Vector2(panel.size.x - 24, y), Style.INK_3)


func _draw_preview(preview: Rect2) -> void:
	var check := 12
	var check_size := preview.size.x / check
	for y in check:
		for x in check:
			var rect := Rect2(preview.position + Vector2(x, y) * check_size, Vector2.ONE * check_size)
			draw_rect(rect, Style.SURFACE_2 if (x + y) % 2 == 0 else Style.BG)
	draw_rect(preview.grow(4), Style.SUCCESS if finished_all else Style.INK_3, false, 2.0)
	var step := preview.size.x / n
	for cell in sprite_mask.size():
		if sprite_mask[cell] != 0:
			var pos := preview.position + Vector2(cell % n, cell / n) * step
			_depth.plate(Rect2(pos, Vector2.ONE * step), _pixel_color(shown[cell]), 4.0, 36.0)


func _text(at: Vector2, text: String, font_size: int, color: Color) -> void:
	draw_string(Style.mono_font(), at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)


func _draw_pixels(center: Vector2) -> void:
	var age := (elapsed - pixel_at) / PIXEL_LIFE
	if not Options.motion or age >= 1.0:
		return
	for i in 8:
		var direction := Vector2.from_angle(i * TAU / 8.0)
		var color := Style.SUCCESS
		color.a *= 1.0 - age
		_depth.plate(Rect2(center + direction * (20.0 + age * 80.0), Vector2.ONE * 8.0), color, 5.0, 64.0)
