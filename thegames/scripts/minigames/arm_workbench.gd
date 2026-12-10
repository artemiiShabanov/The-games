extends Minigame

const Stage := preload("res://scripts/minigames/arm_stage.gd")
enum Phase { SORT, SHOW, REPEAT, MISS, CONFIRM, DONE }
const Repeat := preload("res://scripts/minigames/repeat.gd")
const REPEAT_RULES := preload("res://resources/minigames/repeat.tres")
enum Drive { LEFT, RIGHT, UP, DOWN, GRIP }
const ACTIONS := [GameInput.LEFT, GameInput.RIGHT, GameInput.UP, GameInput.DOWN, GameInput.A]
const NAMES := ["Влево", "Вправо", "Поднять", "Опустить", "Захват"]
const PAD_OFFSETS := [Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN]
var _stage := Stage.new()
var _phase := Phase.SHOW
var _rounds_done := 0
var _accepted_keys := 0
var _best_prefix := 0
var _replayed_keys := 0
var _total_keys := 0
var _sequence: Array[int] = []
var _stacks: Array[Array] = [[],[],[],[]]
var _goal: Array[int] = [-1,-1,-1,-1]
var _bot_transfers: Array[Vector2i] = []
var _slot := 0
var _low := false
var _closed := false
var _held := -1
var _preview_pos := Vector3.ZERO
var _preview_closed := false
var _step := 0
var _beat := 0.0
var _next := 0.0
var _lit := -1
var _fade := 0.0
var _bot_at := 0.0
var _message := ""


func _shuffle(items: Array[int]) -> void:
	for i in range(items.size()-1, 0, -1):
		var j := rng.randi_range(0,i)
		var prev := items[j]
		items[j] = items[i]
		items[i] = prev


func _on_start() -> void:
	mistakes = 0
	var slots: Array[int] = [0,1,2,3]
	var shapes: Array[int] = [0,1,2,3]
	_shuffle(slots)
	_shuffle(shapes)
	var a := slots[0]
	var b := slots[1]
	var c := slots[2]
	var d := slots[3]
	# One required shape anchors the puzzle. Each subsequent exclusion
	# leaves exactly one of the still-unassigned shapes.
	var marks: Array[Array] = [[],[],[],[]]
	for i in 4:
		_goal[slots[i]] = shapes[i]
	marks[a] = [shapes[0]]
	marks[b] = [shapes[2],shapes[3]]
	marks[c] = [shapes[3]]
	marks[d] = [shapes[0]]
	_stacks[a] = [shapes[2], shapes[3]]
	_stacks[b] = [shapes[0], shapes[1]]
	_bot_transfers.assign([Vector2i(a,d),Vector2i(a,c),Vector2i(b,d),Vector2i(b,a),Vector2i(d,b)])
	_slot = a
	_beat = REPEAT_RULES.param(&"show", t, 0.35)
	add_child(_stage)
	move_child(_stage, 0)
	_stage.build(marks,a)
	resized.connect(_layout_stage)
	_stage.preview(true)
	_layout_stage()
	for i in Repeat.ROUNDS:
		_total_keys += roundi(def.param(&"length", t, 4)) + i
	_start_round()


func _calibrating() -> bool:
	return _phase in [Phase.SHOW,Phase.REPEAT,Phase.MISS,Phase.CONFIRM]


func _layout_stage() -> void:
	var split := size.x * 0.68
	_stage.position = Vector2(split+12 if _calibrating() else 18,96)
	_stage.size = Vector2(size.x-split-32 if _calibrating() else split-36,maxf(size.y-187,1))
	queue_redraw()


func _sorted() -> int:
	var count := 0
	for tray in 4:
		if _stacks[tray].size() == 1 and _stacks[tray][0] == _goal[tray]:
			count += 1
	return count


func _start_round() -> void:
	_sequence.clear()
	_best_prefix = 0
	var length := roundi(def.param(&"length", t, 4)) + _rounds_done
	for i in length:
		var key := rng.randi_range(0,4)
		if i > 0 and key == _sequence.back():
			key = (key + rng.randi_range(1,4)) % 5
		_sequence.append(key)
	_show_sequence()


func _preview_move(key: int) -> void:
	_preview_pos = Vector3.ZERO
	match key:
		Drive.LEFT: _preview_pos.x = -0.65
		Drive.RIGHT: _preview_pos.x = 0.65
		Drive.UP: _preview_pos.y = 0.45
		Drive.DOWN: _preview_pos.y = -0.45
		Drive.GRIP: _preview_closed = not _preview_closed


func _drive(action: int) -> void:
	_message = tr(NAMES[action])
	match action:
		Drive.LEFT, Drive.RIGHT:
			if _low:
				_message = tr("Сначала подними кисть над лотком")
			else:
				_slot = clampi(_slot + (-1 if action == Drive.LEFT else 1), 0, 3)
		Drive.UP, Drive.DOWN:
			_low = action == Drive.DOWN
		Drive.GRIP:
			if _held >= 0:
				if not _low or _stacks[_slot].size() >= 2:
					_message = tr("Опусти кисть в лоток со свободным местом")
					return
				_stacks[_slot].append(_held)
				_held = -1
			elif not _closed and _low and not _stacks[_slot].is_empty():
				_held = int(_stacks[_slot].pop_back())
			_closed = not _closed
	if _sorted() == 4:
		_phase = Phase.DONE
		_next = elapsed + 0.55
		_message = tr("Сортировка завершена")
		sfx(MiniSfx.Kind.WIN)


func _show_sequence() -> void:
	_phase = Phase.SHOW
	_step = 0
	_lit = -1
	_next = elapsed + Repeat.ROUND_PAUSE
	_message = tr("Запомни вспышки клавиш")


func _press(key: int) -> void:
	if _phase not in [Phase.REPEAT,Phase.SORT]:
		return
	_lit = key
	_fade = elapsed + 0.24
	if _phase == Phase.REPEAT:
		_preview_move(key)
		if key != _sequence[_step]:
			mistakes += 1
			_replayed_keys += _sequence.size()
			_phase = Phase.MISS
			_next = elapsed + 1.0
			_message = tr("Шаг %d: нажато %s, нужно %s. Повтор серии.") % [
				_step+1, GameInput.key(ACTIONS[key]), GameInput.key(ACTIONS[_sequence[_step]])]
			sfx(MiniSfx.Kind.MISS)
			return
		else:
			_step += 1
			_best_prefix = maxi(_best_prefix, _step)
			if _step == _sequence.size():
				_rounds_done += 1
				_accepted_keys += _sequence.size()
				_best_prefix = 0
				_phase = Phase.CONFIRM
				_fade = elapsed + Repeat.ROUND_PAUSE
				_next = _fade
				_message = tr("Серия принята")
				sfx(MiniSfx.Kind.WIN)
	else:
		_drive(key)
	sfx(MiniSfx.Kind.TAP, 300.0 + key*92)


func _on_tick(delta: float) -> void:
	var weight := 1.0-exp(-16.0*delta)
	if _calibrating():
		_stage.pose_hand(_preview_pos if elapsed < _fade else Vector3.ZERO,_preview_closed,weight)
	else:
		_stage.pose(_slot,_low,_closed,_stacks,_held,weight)
	if _phase == Phase.CONFIRM and elapsed >= _next:
		if _rounds_done < Repeat.ROUNDS:
			_start_round()
		else:
			_phase = Phase.SORT
			_lit = -1
			_message = tr("По одной фигуре в коробку. Зачёркнутые фигуры запрещены.")
			_stage.preview(false)
			_layout_stage()
			_stage.pose(_slot,_low,_closed,_stacks,_held,1)
	elif _phase == Phase.MISS and elapsed >= _next:
		_show_sequence()
	elif _phase == Phase.SHOW and elapsed >= _next:
		if _step == _sequence.size():
			_phase = Phase.REPEAT
			_step = 0
			_lit = -1
			_message = tr("Повтори вспышки по памяти")
		else:
			_lit = _sequence[_step]
			_step += 1
			_preview_move(_lit)
			_fade = elapsed + _beat
			_next += _beat + Repeat.GAP_SECONDS
			sfx(MiniSfx.Kind.TAP, 300.0 + _lit*92)
	elif _phase == Phase.DONE and elapsed >= _next:
		finish_score(_score())
	queue_redraw()


func _countdown_active() -> bool:
	return _phase != Phase.DONE


func _score() -> float:
	var calibration := float(_accepted_keys + _best_prefix) / (_total_keys + _replayed_keys)
	return lerpf(_sorted() / 4.0, calibration, def.param(&"calibration_weight", t, 0.4))


func summary() -> String:
	return "keys=%d/%d; replayed=%d; sorted=%d/4" % [
			_accepted_keys + _best_prefix, _total_keys, _replayed_keys, _sorted()]  # i18n: skip


func _bot_step(_delta: float) -> bool:
	if AutoTest.bot_mode != AutoTest.BotMode.WIN or elapsed < _bot_at:
		return false
	_bot_at = elapsed + 0.16
	if _phase == Phase.REPEAT:
		_press(_sequence[_step])
	elif _phase == Phase.SORT:
		var transfer := _bot_transfers[0]
		var dest := transfer.y if _held >= 0 else transfer.x
		var action := Drive.GRIP
		if _slot != dest:
			action = Drive.UP if _low else (Drive.LEFT if _slot > dest else Drive.RIGHT)
		elif not _low:
			action = Drive.DOWN
		elif _held >= 0:
			_bot_transfers.pop_front()
		_press(action)
	return false


func _unhandled_input(event: InputEvent) -> void:
	if running:
		for i in ACTIONS.size():
			if event.is_action_pressed(ACTIONS[i]):
				_press(i)
				get_viewport().set_input_as_handled()
				return


func _key_rect(i: int) -> Rect2:
	var left := size.x*0.68+12
	var height := minf(62, (size.y-190)/6.0)
	if _calibrating():
		left = 18
		var width := size.x*0.68-36
		var available := size.y-200
		var gap := clampf(available*0.04, 12, 28)
		var bar_gap := gap*1.65
		var edge := minf((width-2*gap)/3, (available-2*gap-bar_gap)/4)
		var total := 4*edge + 2*gap + bar_gap
		var center := Vector2(left+width/2, 97+(available-total)/2+1.5*edge+gap)
		if i == Drive.GRIP:
			var bar := Vector2(2*edge+gap,edge)
			return Rect2(center+Vector2(-bar.x/2,1.5*edge+gap+bar_gap),bar)
		return Rect2(center + Vector2(PAD_OFFSETS[i])*(edge+gap) - Vector2.ONE*edge/2, Vector2.ONE*edge)
	return Rect2(left, 97+i*(height+5), size.x-left-20, height)


func _mouse_action(button: MouseButton, pos: Vector2) -> StringName:
	if button == MOUSE_BUTTON_LEFT:
		for i in ACTIONS.size():
			if _key_rect(i).has_point(pos):
				return ACTIONS[i]
	return &""


func _text(at: Vector2, value: String, px: int, color: Color) -> void:
	draw_string(Style.mono_font(),at,value,HORIZONTAL_ALIGNMENT_LEFT,-1,px,color)


func _draw() -> void:
	if _sequence.is_empty():
		return
	var lab := Rect2(_stage.position,_stage.size)
	var rack := size.x*0.68+12
	var ink := Style.INK
	var dim := Style.INK_2
	draw_rect(Rect2(Vector2.ZERO,size),Style.BG)
	draw_rect(Rect2(0,0,size.x,52),Style.SURFACE_2)
	_text(Vector2(24,35),"ARM.SYS  /  "+tr("Сортировка"),26,ink)
	_text(Vector2(size.x-228,34),"servo_io  [ 05 ]",19,dim)
	draw_rect(lab,Style.SURFACE)
	for x in range(0,int(lab.size.x),36):
		draw_line(lab.position+Vector2(x,0),lab.position+Vector2(x,lab.size.y),Color(dim,0.08))
	for y in range(0,int(lab.size.y),36):
		draw_line(lab.position+Vector2(0,y),lab.position+Vector2(lab.size.x,y),Color(dim,0.08))
	draw_rect(lab,Color(dim,0.4),false,1)
	var calibrating := _calibrating()
	var title := tr("Калибровка") + "  %d / %d" % [_rounds_done if _phase == Phase.CONFIRM else _rounds_done+1,Repeat.ROUNDS] if calibrating else tr("Рабочая зона")
	_text(Vector2(23,82),title.to_upper(),20,ink)
	_text(Vector2(rack,82),tr("Кисть").to_upper() if calibrating else tr("Каналы ввода").to_upper(),20,ink)
	for i in ACTIONS.size():
		var rect := _key_rect(i)
		var lit := _lit == i and elapsed < _fade
		var key := GameInput.key(ACTIONS[i])
		if calibrating:
			var missed := _phase == Phase.MISS and i == _lit
			if missed:
				lit = true
			draw_rect(rect, Style.DANGER if missed else (ink if lit else Style.SURFACE_2))
			draw_rect(rect, ink if lit else dim, false, 2)
			if missed:
				_text(rect.position+Vector2(5,20),"×",20,Style.BG)
			var font := Style.mono_font()
			var px := mini(46, int(rect.size.y*0.64))
			var baseline := rect.get_center().y + (font.get_ascent(px)-font.get_descent(px))/2
			draw_string(font, Vector2(rect.position.x, baseline), key, HORIZONTAL_ALIGNMENT_CENTER,
					rect.size.x, px, Style.BG if lit else ink)
			continue
		var label := tr(NAMES[i])
		draw_rect(rect,ink if lit else Style.SURFACE_2)
		draw_rect(Rect2(rect.position,Vector2(4,rect.size.y)),ink if lit else dim)
		var baseline := rect.position+Vector2(14,rect.size.y/2+7)
		_text(baseline,key,22,Style.BG if lit else ink)
		_text(baseline+Vector2(65,0),label,20,Style.BG if lit else dim)
	if calibrating:
		for i in _sequence.size():
			draw_rect(Rect2(24+30*i,size.y-69,22,6),Style.DANGER if _phase == Phase.MISS and i == _step else (ink if i < _step else dim))
	else:
		_text(Vector2(24,size.y-54),"%s  %d / 4" % [tr("На месте"),_sorted()],18,dim)
	_text(Vector2(24,size.y-22),_message,21,Style.DANGER if _phase == Phase.MISS else ink)
