extends "res://scripts/minigames/patch_line.gd"
## Поток «Поправь» с историей времени кадра и короткими проверками «Выведи».

const Route := preload("res://scripts/minigames/profiler_route.gd")
const Stage := preload("res://scripts/minigames/profiler_stage.gd")
enum Phase { BELT, ENTER, MAZE, EXIT }

const CLEAN_AFTER_ROUTE := 4
const ROUTE_ACTIONS: Array[StringName] = [GameInput.UP, GameInput.RIGHT, GameInput.DOWN, GameInput.LEFT]

const SIDE_WIDTH := 318.0
const TITLE_HEIGHT := 58.0
const STATUS_HEIGHT := 50.0
const FRAME_BUDGET := 1000.0 / 60.0
const CHART_MAX := 42.0
const TILE_HEIGHT := 66.0
const HEAVY_INK := Color("#b998ff")

var _profile: Array[Block] = []
var _baseline := PackedFloat32Array()
var _step_cost := PackedFloat32Array()
var _initial_shifts := PackedInt32Array()
var _initial_cost := 0.0
var _review_until := -1.0
var _belt_limit := 0.0
var _belt_elapsed := 0.0
var _phase := Phase.BELT
var _phase_end := 0.0
var _transfer_seconds := 0.0
var _route_seconds := 0.0
var _route_steps := 0
var _routes: Array[int] = []
var _cleared_routes: Array[int] = []
var _failed_routes: Array[int] = []
var _route_bumps := 0
var _route_points := 0.0
var _route_index := -1
var _route_block: Block
var _route_start := Vector2.ZERO
var _route: Route

@onready var _frame_clip: Control = $FrameClip
@onready var _tiles: Node2D = $FrameClip/Tiles
@onready var _route_layer: Node2D = $RouteLayer
@onready var _stage: Stage = $Stage


func _on_start() -> void:
	_belt_limit = def.param(&"belt_seconds", t, 24.0)
	_route_seconds = def.param(&"route_seconds", t, 7.5)
	_route_steps = roundi(def.param(&"route_steps", t, 8.0))
	_transfer_seconds = def.param(&"transfer_seconds", t, 0.66) if Options.motion else 0.12
	super()
	# Дополнительное время первого релиза замедляет те же коробки и даёт осмотреть лабиринт.
	var time_scale := time_limit / def.time_seconds
	speed /= time_scale
	_belt_limit *= time_scale
	_route_seconds *= time_scale
	# Первые лёгкий и тяжёлый пики знакомят с обоими типами в каждом сиде.
	_set_shift(2, 1)
	_set_shift(3, 0)
	_set_shift(4, -2)
	_set_shift(5, 0)
	_set_shift(blocks.size() - 1, 0)
	_set_shift(blocks.size() - 2, 0)
	_mark_routes()
	_profile = blocks.duplicate()
	var light_cost := def.param(&"light_cost", t, 10.0)
	var heavy_cost := def.param(&"heavy_step_cost", t, 13.0)
	for i in _profile.size():
		var steps := absi(_profile[i].shift)
		var cost := heavy_cost if steps == 2 else light_cost
		_baseline.append(rng.randf_range(8.1, 10.2))
		_step_cost.append(cost)
		_initial_shifts.append(steps)
		_initial_cost += (steps + int(_routes.has(i))) * cost
	_tiles.draw.connect(_draw_tiles)
	_route_layer.draw.connect(_draw_route)
	_stage.prepare_belt(_profile.size())
	resized.connect(_layout_frame_clip)
	_layout_frame_clip()


func _belt_duration() -> float:
	return _belt_limit


func _mark_routes() -> void:
	var count := roundi(def.param(&"route_count", t, 2.0))
	var latest := blocks.size() - CLEAN_AFTER_ROUTE - 1
	var earliest := 7
	for i in count:
		var ideal := roundi(float((i + 1) * blocks.size()) / (count + 1))
		var index := clampi(ideal + rng.randi_range(-2, 2), earliest,
				latest - (count - i - 1) * (CLEAN_AFTER_ROUTE + 2))
		_routes.append(index)
		_set_shift(index - 1, 0)
		_set_shift(index, -1 if rng.randi_range(0, 1) == 0 else 1)
		for offset in range(1, CLEAN_AFTER_ROUTE + 1):
			_set_shift(index + offset, 0)
		earliest = index + CLEAN_AFTER_ROUTE + 2


func _set_shift(index: int, shift: int) -> void:
	if index >= 0 and index < blocks.size():
		var block := blocks[index]
		block.shift = shift
		block.offset = _offset_for(shift)


func _lane_mid() -> float:
	return size.y * 0.33 + 38.0


func _cursor_x() -> float:
	return _pipeline().position.x + _pipeline().size.x * 0.37


func _on_tick(delta: float) -> void:
	if _review_until >= 0.0:
		if elapsed >= _review_until:
			finish_score(_score())
	else:
		match _phase:
			Phase.BELT:
				_belt_elapsed += delta
				super(delta)
				if _belt_elapsed >= _belt_limit:
					_on_time_limit_reached()
			Phase.ENTER:
				if elapsed >= _phase_end:
					_phase = Phase.MAZE
					_phase_end = elapsed + _route_seconds
			Phase.MAZE:
				_route.step(delta)
				if _route.solved or elapsed >= _phase_end:
					_leave_route()
			Phase.EXIT:
				if elapsed >= _phase_end:
					_close_route()
		_tiles.queue_redraw()
		_route_layer.queue_redraw()
		if _countdown_active():
			_stage.step_effects(delta)
			_sync_stage()
	queue_redraw()


func _countdown_active() -> bool:
	return _review_until < 0.0


func _press(dir: int) -> void:
	if _countdown_active() and _phase == Phase.BELT:
		super(dir)


func _on_block_fixed(block: Block) -> void:
	_stage.burst_at_belt(_block_center(block, _lane_mid()), Style.SUCCESS)
	if _routes.has(_profile.find(block)):
		_enter_route(block)


func _bot_step(delta: float) -> bool:
	return _countdown_active() and _phase == Phase.BELT and super(delta)


func _unhandled_input(event: InputEvent) -> void:
	if _phase == Phase.BELT:
		super(event)
	elif running and not event.is_echo():
		for action in ROUTE_ACTIONS:
			if event.is_action_pressed(action):
				if _phase == Phase.MAZE:
					_route.move(action)
				get_viewport().set_input_as_handled()
				return


func _on_mouse(event: InputEventMouse) -> bool:
	return _phase == Phase.BELT and super(event)


func _mouse_action(button: MouseButton, pos: Vector2) -> StringName:
	if _phase == Phase.BELT:
		return super(button, pos)
	if _phase == Phase.MAZE and button == MOUSE_BUTTON_LEFT and _route_area().has_point(pos):
		return dir_action(_stage.token_screen(_route.token_position()), pos)
	return &""


func _enter_route(block: Block) -> void:
	_route_block = block
	_route_index = _profile.find(block)
	_route_start = _block_center(block, _lane_mid())
	block.offset = 0.0
	_phase = Phase.ENTER
	_phase_end = elapsed + _transfer_seconds
	_route = Route.new()
	_route.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_route)
	_route.set_process(false)
	_route.set_process_input(false)
	_route.set_process_unhandled_input(false)
	_route.open(t, rng.randi(), _routes.find(_route_index), _route_steps)
	_stage.build_maze(Route.N, _route.walls, _route.exit_cell, _route.switch_cells)
	sfx(MiniSfx.Kind.HIT, 562.0)


func _leave_route() -> void:
	_route_bumps += _route.bumps
	_route_points += _route.quality()
	if _route.solved:
		_cleared_routes.append(_route_index)
	else:
		_failed_routes.append(_route_index)
		_route_block.missed = true
		sfx(MiniSfx.Kind.MISS)
	_phase = Phase.EXIT
	_phase_end = elapsed + _transfer_seconds


func _close_route() -> void:
	if _route != null:
		_route.queue_free()
		_route = null
	_phase = Phase.BELT
	_route_block = null
	_route_index = -1
	_bot_timer = 0.0


func _on_time_limit_reached() -> void:
	if _phase == Phase.MAZE:
		_leave_route()
	_close_route()
	_route_layer.queue_redraw()
	if Debug.skip_cards:
		finish_score(_score())
	else:
		_review_until = elapsed + def.param(&"review_seconds", t, 1.6)
		time_left = 0.0
		_frame_clip.hide()
		_stage.hide()


func _score() -> float:
	var repaired_cost := 0.0
	var total_cost := 0.0
	var correct_presses := 0
	for i in _profile.size():
		var repaired_steps := _initial_shifts[i] - absi(_profile[i].shift)
		repaired_cost += repaired_steps * _step_cost[i]
		total_cost += _initial_shifts[i] * _step_cost[i]
		correct_presses += repaired_steps
	mistakes = misses + wrongs + _route_bumps + _routes.size() - _cleared_routes.size()
	var precision := float(correct_presses) / maxi(1, correct_presses + wrongs)
	var belt := repaired_cost / maxf(1, total_cost) * precision
	if _routes.is_empty():
		return belt
	return lerpf(belt, _route_points / _routes.size(), def.param(&"route_weight", t, 0.30))


func summary() -> String:
	return "fixed=%d; missed=%d; wrong=%d; route_points=%.2f/%d; bumps=%d" % [
			fixed_count, misses, wrongs, _route_points, _routes.size(), _route_bumps]  # i18n: skip


func _on_finish(_success: bool) -> void:
	if AutoTest.enabled:
		AutoTest.note("profiler_workbench: load %.1f → %.1f ms, repaired %d, missed %d, wrong %d, routes %d/%d" % [
				_initial_cost, _remaining_cost(), fixed_count, misses, wrongs,
				_cleared_routes.size(), _routes.size()])


func _remaining_cost() -> float:
	var remaining := 0.0
	for i in _profile.size():
		remaining += _frame_time(i, false) - _baseline[i]
	return remaining


func _frame_time(i: int, before: bool) -> float:
	var steps := _initial_shifts[i] if before else absi(_profile[i].shift)
	if _routes.has(i) and (before or not _cleared_routes.has(i)):
		steps += 1
	return _baseline[i] + float(steps) * _step_cost[i]


func _pipeline() -> Rect2:
	return Rect2(22, TITLE_HEIGHT + 22, size.x - SIDE_WIDTH - 60, size.y * 0.60 - TITLE_HEIGHT - 32)


func _layout_frame_clip() -> void:
	var panel := _pipeline()
	_frame_clip.position = panel.position + Vector2(12, 42)
	_frame_clip.size = panel.size - Vector2(24, 50)
	_tiles.position = -_frame_clip.position
	_tiles.queue_redraw()
	var area := _route_area()
	_stage.position = area.position + Vector2(12, 0)
	_stage.size = area.size - Vector2(24, 0)
	_stage.fit_conveyor(_track())
	_sync_stage()
	_route_layer.queue_redraw()


func _chart() -> Rect2:
	var lane := _pipeline()
	var top := lane.end.y + 16.0 if _countdown_active() else lane.position.y
	return Rect2(lane.position.x, top, lane.size.x, size.y - top - STATUS_HEIGHT - 20)


func _draw() -> void:
	if _profile.is_empty():
		return
	_draw_shell()
	if _countdown_active():
		_draw_pipeline()
	_draw_chart()
	_draw_inspector()


func _draw_shell() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Style.BG)
	draw_rect(Rect2(0, 0, size.x, TITLE_HEIGHT), Style.SURFACE_2)
	draw_rect(Rect2(0, size.y - STATUS_HEIGHT, size.x, STATUS_HEIGHT), Style.SURFACE_2)
	draw_rect(Rect2(21, 23, 12, 12), Style.INK)
	_text(Vector2(50, 37), tr("ПРОФИЛИРОВЩИК"), 25, Style.INK)
	_text(Vector2(size.x - 238, 37), "frame_%04x.trace" % (rng.seed & 0xffff), 19, Style.INK_2)
	var status := tr("Верни сдвинутые блоки на линию замера")
	if _review_until >= 0.0:
		status = tr("Замер завершён")
	elif _phase == Phase.EXIT:
		status = tr("Маршрут пройден") if _route.solved else tr("Время маршрута вышло")
	elif _phase != Phase.BELT:
		status = tr("Проведи коробку к выходу")
	_text(Vector2(24, size.y - 17), status, 21, Style.INK)
	_text(Vector2(size.x - 175, size.y - 17), "FRAME / ms", 17, Style.INK_2)


func _draw_pipeline() -> void:
	var panel := _pipeline()
	_panel(panel)
	_text(panel.position + Vector2(18, 30), tr("ПОТОК КАДРОВ"), 20, Style.INK)


func _track() -> Rect2:
	var panel := _pipeline()
	return Rect2(panel.position.x + 12, _lane_mid() - TILE_HEIGHT / 2.0 - 8,
			panel.size.x - 24, TILE_HEIGHT + 16)


func _draw_tiles() -> void:
	if _phase != Phase.BELT:
		return
	var panel := _pipeline()
	var cursor := _cursor_x()
	_tiles.draw_line(Vector2(cursor, panel.position.y + 47), Vector2(cursor, panel.end.y - 10),
			Color(Style.INK, 0.58), 1.5)
	for direction: int in [-1, 1]:
		var edge := _stage.incline(Vector2(cursor + direction * BLOCK / 2.0, _lane_mid()))
		_tiles.draw_line(edge - Vector2(0, 7), edge + Vector2(0, 7), Style.INK, 2.0)
	var field := _frame_clip.get_rect().grow(52.0)
	for block in blocks:
		var center := _stage.incline(_block_center(block, _lane_mid()))
		if field.has_point(center):
			_draw_frame(block, _profile.find(block), center)


func _box_color(block: Block, index: int) -> Color:
	var special := _routes.has(index)
	if block.missed:
		return Style.DANGER
	if special and not _cleared_routes.has(index):
		return Style.accent(0)
	if block.shift != 0:
		return HEAVY_INK if _initial_shifts[index] == 2 else Style.accent(1)
	if block.fixed:
		return Style.INK_3.lerp(Style.SUCCESS, 0.36 + 0.64 * block.pop / POP_SECONDS)
	return Style.INK_3


func _draw_frame(block: Block, index: int, center: Vector2) -> void:
	var color := _box_color(block, index)
	var label_ink := color.lerp(Style.INK, 0.67)
	if block.shift != 0:
		label_ink = Style.INK
	var font := Style.mono_font()
	if block.shift == 0:
		_tiles.draw_string(font, center + Vector2(-24, 13), "#%02d" % (index + 1),
				HORIZONTAL_ALIGNMENT_LEFT, -1, 17, label_ink)
		return
	var arrow := "↓" if block.shift > 0 else "↑"
	var arrows := "×" if block.missed else arrow.repeat(absi(block.shift))
	_tiles.draw_string(font, center + Vector2(-25, 0), arrows,
			HORIZONTAL_ALIGNMENT_LEFT, -1, 19, label_ink)
	_tiles.draw_string(font, center + Vector2(-25, 18), "%.1f ms" % _frame_time(index, false),
			HORIZONTAL_ALIGNMENT_LEFT, -1, 14, label_ink)


func _route_area() -> Rect2:
	var lane := _pipeline()
	return Rect2(lane.position, Vector2(lane.size.x, _chart().end.y - lane.position.y))


func _route_reveal() -> float:
	if _phase == Phase.BELT:
		return 0.0
	var remaining := clampf((_phase_end - elapsed) / _transfer_seconds, 0.0, 1.0)
	if _phase == Phase.ENTER:
		return 1.0 - remaining
	if _phase == Phase.EXIT:
		return remaining
	return 1.0


func _sync_stage() -> void:
	var reveal := smoothstep(0.0, 1.0, _route_reveal())
	_stage.view(reveal)
	_stage.reset_belt_boxes()
	if reveal < 0.82:
		var field := _frame_clip.get_rect().grow(80.0)
		for block in blocks:
			if block == _route_block:
				continue
			var center := _block_center(block, _lane_mid())
			if field.has_point(_stage.incline(center)):
				var i := _profile.find(block)
				_stage.show_box(i, center, _box_color(block, i), _routes.has(i),
						block.fixed and not block.missed, block.pop / POP_SECONDS)
	if _route == null:
		_stage.clear_transfer()
		return
	var belt_pos := _route_start
	var tint := _route.box_color() if _phase == Phase.MAZE else Style.accent(0)
	if _phase == Phase.EXIT:
		belt_pos.y = _lane_mid()
		tint = Style.SUCCESS if _route.solved else Style.DANGER
	_stage.set_maze_mode(_route.moves_board(), _route.switch_cells)
	_stage.move_maze(_route.board_origin(), _route.token_position(), belt_pos, reveal, tint)


func _draw_route() -> void:
	if _route == null:
		return
	var area := _route_area()
	var reveal := _route_reveal()
	var opacity := smoothstep(0.0, 1.0, reveal)
	_route_layer.draw_rect(area, Color(Style.SURFACE, opacity))
	_route_layer.draw_rect(area, Color(Style.INK_3, opacity), false, 1.0)
	var header := Rect2(area.position, Vector2(area.size.x, 55))
	_route_layer.draw_rect(header, Color(Style.SURFACE_2, smoothstep(0.0, 0.53, reveal)))
	var header_ink := smoothstep(0.46, 0.9, reveal)
	var title := tr("МАРШРУТ КОРОБКИ") + "   %02d/%02d" % [_routes.find(_route_index) + 1, _routes.size()]
	_route_layer.draw_string(Style.mono_font(), header.position + Vector2(20, 36), title,
			HORIZONTAL_ALIGNMENT_LEFT, -1, 24, Color(Style.INK, header_ink))
	_route_layer.draw_string(Style.mono_font(), header.position + Vector2(22, 107), _route.mode_caption(),
			HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color(_route.box_color(), opacity))
	if _phase != Phase.EXIT:
		var seconds := _route_seconds if _phase == Phase.ENTER else maxf(_phase_end - elapsed, 0.0)
		_route_layer.draw_string(Style.mono_font(), Vector2(header.end.x - 121, header.position.y + 36),
				"%.1f s" % seconds, HORIZONTAL_ALIGNMENT_LEFT, -1, 22,
				Color(Style.DANGER if seconds < 2.0 else Style.INK, header_ink))


func _draw_chart() -> void:
	var panel := _chart()
	_panel(panel)
	_text(panel.position + Vector2(18, 32), tr("ВРЕМЯ КАДРА"), 21, Style.INK)
	var legend := panel.position.y + 24
	draw_line(Vector2(panel.end.x - 288, legend), Vector2(panel.end.x - 258, legend), Style.INK_2, 2.0)
	_text(Vector2(panel.end.x - 249, legend + 7), tr("ДО"), 18, Style.INK_2)
	draw_line(Vector2(panel.end.x - 146, legend), Vector2(panel.end.x - 116, legend), Style.accent(1), 2.0)
	_text(Vector2(panel.end.x - 107, legend + 7), tr("ПОСЛЕ"), 18, Style.accent(1))
	var plot := Rect2(panel.position + Vector2(65, 53), panel.size - Vector2(90, 86))
	draw_rect(plot, Style.BG)
	for ms in [0.0, 10.0, FRAME_BUDGET, 30.0, 40.0]:
		var y := _graph_y(plot, ms)
		var limit := is_equal_approx(ms, FRAME_BUDGET)
		var ink := Style.accent(0) if limit else Style.INK_3
		_text(Vector2(panel.position.x + 8, y + 5), ("%.1f" if limit else "%.0f") % ms, 14, ink)
		draw_line(Vector2(plot.position.x, y), Vector2(plot.end.x, y), ink, 2.0 if limit else 1.0)
	for i in range(1, 8):
		var x := plot.position.x + plot.size.x * i / 8.0
		draw_line(Vector2(x, plot.position.y), Vector2(x, plot.end.y), Color(Style.INK_3, 0.35))
	var forecast := PackedVector2Array()
	var actual := PackedVector2Array()
	var measured := _belt_elapsed + BLOCK / speed
	for i in _profile.size():
		var at := (LEAD + i * (BLOCK + GAP)) / speed
		var x := plot.position.x + plot.size.x * clampf(at / _belt_limit, 0.0, 1.0)
		forecast.append(Vector2(x, _graph_y(plot, _frame_time(i, true))))
		if at <= measured:
			actual.append(Vector2(x, _graph_y(plot, _frame_time(i, false))))
	if forecast.size() >= 2:
		draw_polyline(forecast, Style.INK_2, 2, true)
	if actual.size() >= 2:
		draw_polyline(actual, Style.accent(1), 2.5, true)
	var scan := plot.position.x + plot.size.x * clampf(_belt_elapsed / _belt_limit, 0.0, 1.0)
	draw_line(Vector2(scan, plot.position.y), Vector2(scan, plot.end.y), Style.INK, 2.0)
	_text(Vector2(plot.position.x, plot.end.y + 22), "0 s", 15, Style.INK_2)
	_text(plot.end + Vector2(-72, 22), "%.0f s" % _belt_limit, 15, Style.INK_2)


func _graph_y(rect: Rect2, ms: float) -> float:
	return rect.end.y - clampf(ms / CHART_MAX, 0.0, 1.0) * rect.size.y


func _draw_inspector() -> void:
	var lane := _pipeline()
	var panel := Rect2(lane.end.x + 16, lane.position.y, SIDE_WIDTH, _chart().end.y - lane.position.y)
	_panel(panel)
	_metric(panel, 27, tr("БЮДЖЕТ КАДРА"), "%.1f ms" % FRAME_BUDGET, Style.accent(0))
	_metric(panel, 130, tr("СНЯТО НАГРУЗКИ"), "−%.0f ms" % (_initial_cost - _remaining_cost()), Style.accent(1))
	var route_pending := _phase == Phase.ENTER or _phase == Phase.MAZE
	var repaired := fixed_count - _failed_routes.size() - int(route_pending)
	_metric(panel, 233, tr("ИСПРАВЛЕНО"), "%02d" % repaired, Style.INK)
	var missed := misses + _failed_routes.size()
	_metric(panel, 336, tr("ПРОПУЩЕНО"), "%02d" % missed, Style.DANGER if missed > 0 else Style.INK_2)
	var rule := panel.position.y + 431.0
	draw_line(Vector2(panel.position.x + 18, rule), Vector2(panel.end.x - 18, rule), Style.INK_3)
	_text(panel.position + Vector2(18, 473), tr("Лёгкий пик"), 19, Style.accent(1))
	_text(panel.position + Vector2(235, 473), "×1", 25, Style.accent(1))
	_text(panel.position + Vector2(18, 519), tr("Тяжёлый пик"), 19, HEAVY_INK)
	_text(panel.position + Vector2(235, 519), "×2", 25, HEAVY_INK)
	_text(panel.position + Vector2(18, 574), tr("Маршрутная коробка"), 19, Style.accent(0))
	_text(panel.position + Vector2(235, 574), "%d/%d" % [_cleared_routes.size(), _routes.size()],
			20, Style.accent(0))


func _metric(panel: Rect2, y: float, title: String, value: String, color: Color) -> void:
	_text(panel.position + Vector2(18, y + 16), title, 17, Style.INK_2)
	_text(panel.position + Vector2(18, y + 56), value, 30, color)


func _panel(rect: Rect2) -> void:
	draw_rect(rect, Style.SURFACE)
	draw_rect(rect, Style.INK_3, false, 1.0)


func _text(at: Vector2, text: String, font_size: int, color: Color) -> void:
	draw_string(Style.mono_font(), at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)
