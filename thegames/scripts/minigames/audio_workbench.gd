extends Minigame
## Сравнение двух волн, запись тем же тембром, контрольное прослушивание.

enum Stage { MONITOR, READY_RECORD, RECORD, READY_PLAYBACK, PLAYBACK }

const LANES: Array[StringName] = [GameInput.LEFT, GameInput.DOWN, GameInput.RIGHT]
const TUNE_ACTIONS: Array[StringName] = [GameInput.LEFT, GameInput.RIGHT, GameInput.UP, GameInput.DOWN]
const RATE := Sfx.MIX_RATE
const PANEL_WIDTH := 336.0
const TITLE_HEIGHT := 58.0
const TAB_HEIGHT := 44.0
const STATUS_HEIGHT := 54.0
const PITCH_STEP := 7.0
const GAIN_STEP := 2.0
const LOCK_TIME := 0.32
const LOOK_AHEAD := 3.5
const PITCH_LIMIT := 6.0
const GAIN_LIMIT := 5.0
const ZOOM_SECONDS := 0.38
const SCOPE_SECONDS := 0.026
const NOTE_BURST_SECONDS := 0.30
const TIER_POINTS := [1.0, 0.5, 0.25]
const TIER_OPACITY := [1.0, 0.26, 0.11]
const RECORD_WIDTH_SHARE := 0.68
const NOTE_INSET := 26.0
const PLAYBACK_SPEED := 5.0

class Note:
	var lane: int
	var at: float
	## 0 ждёт, 1 записана, −1 пропущена.
	var state := 0
	var tier := 0

var stage := Stage.MONITOR
var _reference := true
var _pitch := 0.0
var _gain := 0.0
var _target_pitch := 0.0
var _target_gain := 0.0
var _base_hz := 220.0
var _harmonic := 0.2
var _start_error := 1.0
var _fine := false
var _fine_at := 0.0
var _fine_step := 0.125
var _coarse_speed := 2.8
var _zoom_threshold := 0.95
var _held_tune := &""
var _held_went_away := false
var _next_audition := 0.0
var _tune_until := 0.0
var _match_time := 0.0
var _tune_score := 0.0
var _locked := false
var _beat := 0.55
var _tier_seconds := 0.10
var _phrase_length := 0.0
var _stage_started := 0.0
var _next_beat := 0.0
var _beat_number := 0
var _notes: Array[Note] = []
var _hits := 0
var _hit_points := 0.0
var _partial_hits := 0
var _burst_at: Array[float] = [-INF, -INF, -INF]
var _burst_offset: Array[float] = [0.0, 0.0, 0.0]
var _false_presses := 0
var _wrong_adjustments := 0
var _replay_cursor := 0
var _captured: AudioStreamWAV
var _playback_tone: AudioStreamWAV
var _voice: AudioStreamPlayer
var _click: AudioStreamPlayer
var _bot_adjust_at := 0.65


func _on_start() -> void:
	_base_hz = float([196, 220, 247, 262, 294][rng.randi_range(0, 4)])
	_harmonic = rng.randf_range(0.12, 0.35)
	_target_pitch = float(rng.randi_range(-2, 2))
	_target_gain = float(rng.randi_range(-1, 1))
	_pitch = _target_pitch
	_gain = _target_gain
	var both := rng.randf() < def.param(&"two_axes", t, 0.5)
	var change_pitch := rng.randf() < 0.6
	if both or change_pitch:
		_pitch += rng.randi_range(2, 3) * (-1 if rng.randf() < 0.5 else 1)
	if both or not change_pitch:
		_gain += rng.randi_range(2, 3) * (-1 if rng.randf() < 0.5 else 1)
	_start_error = _error()
	_tune_until = time_limit * def.param(&"tune_share", t, 0.53)
	_beat = 60.0 / def.param(&"bpm", t, 112.0)
	_tier_seconds = def.param(&"hit_step", t, 0.10)
	_coarse_speed = def.param(&"coarse_speed", t, 2.8)
	_fine_step = def.param(&"fine_step", t, 0.125)
	_zoom_threshold = def.param(&"zoom_threshold", t, 0.95)
	_build_phrase()
	_voice = Sfx.player(null, -5.0)
	_click = MiniSfx.tap(560.0, -13.0)
	add_child(_voice)
	add_child(_click)
	_hear(true)
	queue_redraw()


func _build_phrase() -> void:
	var count := roundi(def.param(&"notes", t, 16.0))
	var slot := 2.0
	var last_lane := -1
	for i in count:
		var note := Note.new()
		note.lane = wrapi(last_lane + rng.randi_range(1, 2), 0, LANES.size())
		note.at = slot * _beat
		_notes.append(note)
		last_lane = note.lane
		slot += 0.5 if rng.randf() < def.param(&"offbeat", t, 0.25) else 1.0
	_phrase_length = _notes.back().at + _beat


func _error() -> float:
	return absf(_pitch - _target_pitch) + absf(_gain - _target_gain)


func _alignment() -> float:
	var pitch_error := absf(_pitch - _target_pitch) / (2.0 * PITCH_LIMIT)
	var gain_error := absf(_gain - _target_gain) / (2.0 * GAIN_LIMIT)
	return 1.0 - maxf(pitch_error, gain_error)


func _hz(pitch: float) -> float:
	return _base_hz + pitch * PITCH_STEP


func _amp(gain: float) -> float:
	return pow(10.0, gain * GAIN_STEP / 20.0) * 0.32


func _tone(phase: float) -> float:
	return sin(phase) * (1.0 - _harmonic) + sin(phase * 2.0) * _harmonic * 0.68 + sin(phase * 3.0) * 0.08


func _render_tone(pitch: float, gain: float, seconds: float) -> AudioStreamWAV:
	var samples := PackedFloat32Array()
	samples.resize(roundi(seconds * RATE))
	var hz := _hz(pitch)
	var amp := _amp(gain)
	var release := minf(0.08, seconds * 0.46)
	for i in samples.size():
		var second := float(i) / RATE
		var edge := minf(1.0, minf(second / 0.008, (seconds - second) / release))
		samples[i] = _tone(TAU * hz * second) * amp * edge
	return Sfx._wav(samples)


func _hear(reference: bool, seconds := 0.48) -> void:
	_reference = reference
	var pitch := _target_pitch if reference else _pitch
	var gain := _target_gain if reference else _gain
	_play(_render_tone(pitch, gain, seconds))


func _play(stream: AudioStream) -> void:
	_voice.stream = stream
	_voice.play()


func _adjust(action: StringName, amount: float) -> void:
	var old_error := _error()
	match action:
		GameInput.LEFT:
			_pitch = maxf(-PITCH_LIMIT, _pitch - amount)
		GameInput.RIGHT:
			_pitch = minf(PITCH_LIMIT, _pitch + amount)
		GameInput.UP:
			_gain = minf(GAIN_LIMIT, _gain + amount)
		GameInput.DOWN:
			_gain = maxf(-GAIN_LIMIT, _gain - amount)
	if _error() > old_error + 0.0001 and not _held_went_away:
		_wrong_adjustments += 1
		_held_went_away = true
	_match_time = 0.0


func _tune_input(event: InputEvent) -> bool:
	if GameInput.is_a(event):
		_hear(not _reference)
		return true
	var action := _pressed(event, TUNE_ACTIONS)
	if action != &"":
		_held_went_away = false
		if _fine:
			_adjust(action, _fine_step)
			_hear(false, 0.19)
		else:
			_held_tune = action
			_adjust(action, 0.10)
			_next_audition = elapsed + 0.16
			_hear(false, 0.16)
		return true
	if _held_tune != &"" and event.is_action_released(_held_tune):
		_held_tune = &""
		_hear(false, 0.21)
		return true
	return false


func _tick_tune(delta: float) -> void:
	if not _fine and _held_tune != &"":
		_adjust(_held_tune, delta * _coarse_speed)
		if elapsed >= _next_audition:
			_next_audition = elapsed + 0.16
			_hear(false, 0.16)
	if not _fine and _alignment() >= _zoom_threshold:
		_fine = true
		_fine_at = elapsed
		_held_tune = &""
		_pitch = snappedf(_pitch, _fine_step)
		_gain = snappedf(_gain, _fine_step)
		sfx(MiniSfx.Kind.HIT, 360.0, 1.0, -9.0)
	if _fine and elapsed >= _fine_at + ZOOM_SECONDS:
		_match_time = _match_time + delta if is_zero_approx(_error()) else 0.0
	if _match_time >= LOCK_TIME or elapsed >= _tune_until:
		_prepare_record()


func _unhandled_input(event: InputEvent) -> void:
	if not running or event.is_echo():
		return
	if _waiting():
		if not GameInput.is_a(event):
			return
		_continue()
	elif stage == Stage.MONITOR:
		if not _tune_input(event):
			return
	elif stage == Stage.RECORD:
		var lane := LANES.find(_pressed(event, LANES))
		if lane < 0:
			return
		_record(lane)
	else:
		return
	get_viewport().set_input_as_handled()


func _pressed(event: InputEvent, actions: Array[StringName]) -> StringName:
	for action in actions:
		if event.is_action_pressed(action):
			return action
	return &""


func _on_mouse(event: InputEventMouse) -> bool:
	var click := event as InputEventMouseButton
	if click == null or not click.pressed or click.button_index != MOUSE_BUTTON_LEFT:
		return false
	if _waiting() and _continue_button().has_point(click.position):
		_continue()
		return true
	if stage == Stage.MONITOR:
		for i in 2:
			if _source_button(i).has_point(click.position):
				_hear(i == 0)
				return true
	return false


func _mouse_action(button: MouseButton, pos: Vector2) -> StringName:
	if button != MOUSE_BUTTON_LEFT:
		return &""
	if stage == Stage.MONITOR:
		for i in TUNE_ACTIONS.size():
			if _knob_button(i).has_point(pos):
				return TUNE_ACTIONS[i]
	elif stage == Stage.RECORD:
		for lane in LANES.size():
			if _lane(lane).has_point(pos):
				return LANES[lane]
	return &""


func _on_tick(delta: float) -> void:
	match stage:
		Stage.MONITOR:
			_tick_tune(delta)
		Stage.RECORD:
			_tick_record()
		Stage.PLAYBACK:
			_tick_playback()
	queue_redraw()


func _countdown_active() -> bool:
	return stage != Stage.READY_PLAYBACK and stage != Stage.PLAYBACK


func _on_time_limit_reached() -> void:
	if stage == Stage.RECORD:
		_prepare_playback()
	else:
		super()


func _waiting() -> bool:
	return stage == Stage.READY_RECORD or stage == Stage.READY_PLAYBACK


func _prepare_record() -> void:
	_locked = is_zero_approx(_error())
	_tune_score = _progress()
	stage = Stage.READY_RECORD
	_stage_started = elapsed
	_captured = _render_tone(_pitch, _gain, _beat * 0.39)
	_voice.stop()
	if _locked:
		sfx(MiniSfx.Kind.HIT, 440.0, 1.0, -6.0)


func _prepare_playback() -> void:
	stage = Stage.READY_PLAYBACK
	_stage_started = elapsed
	_click.stop()


func _continue() -> void:
	_beat_number = 0
	if stage == Stage.READY_RECORD:
		stage = Stage.RECORD
		_stage_started = elapsed
		_next_beat = 0.0
	elif stage == Stage.READY_PLAYBACK:
		stage = Stage.PLAYBACK
		_stage_started = elapsed
		_next_beat = 2.0 * _beat
		# Короткий семпл той же высоты помещается между соседними нотами при ×5.
		_playback_tone = _render_tone(_pitch, _gain, _captured.get_length() / PLAYBACK_SPEED)


func _progress() -> float:
	return clampf(1.0 - float(_error()) / _start_error, 0.0, 1.0)


func _track_time() -> float:
	var delta := elapsed - _stage_started
	# В готовом фрагменте пропускаем две доли отсчёта.
	return delta * PLAYBACK_SPEED + 2.0 * _beat if stage == Stage.PLAYBACK else delta


func _tick_beat(track_time: float) -> void:
	var latency := AudioServer.get_output_latency() + AudioServer.get_time_to_next_mix()
	if stage == Stage.PLAYBACK:
		latency *= PLAYBACK_SPEED
	if track_time + latency >= _next_beat:
		_click.pitch_scale = 1.35 if _beat_number % 4 == 0 else 0.86
		_click.play()
		_beat_number += 1
		_next_beat += _beat


func _tick_record() -> void:
	var track_time := _track_time()
	_tick_beat(track_time)
	for note in _notes:
		if note.state == 0 and track_time >= note.at + _tier_seconds * 2.5:
			note.state = -1
	if track_time >= _phrase_length:
		_prepare_playback()


func _hit_tier(offset: float) -> int:
	return floori(absf(offset) / _tier_seconds + 0.5)


func _record(lane: int) -> void:
	var track_time := _track_time()
	var closest: Note
	var distance := INF
	for note in _notes:
		var offset := track_time - note.at
		if note.state == 0 and note.lane == lane and absf(offset) < distance and _hit_tier(offset) < TIER_POINTS.size():
			closest = note
			distance = absf(offset)
	if closest == null:
		_false_presses += 1
		sfx(MiniSfx.Kind.MISS, 180.0, 1.0, -10.0)
		return
	closest.state = 1
	closest.tier = _hit_tier(distance)
	_hits += 1
	_hit_points += TIER_POINTS[closest.tier]
	if closest.tier == 0:
		_burst_at[lane] = elapsed
		_burst_offset[lane] = track_time - closest.at
	else:
		_partial_hits += 1
	_play(_captured)


func _tick_playback() -> void:
	var track_time := _track_time()
	_tick_beat(track_time)
	while _replay_cursor < _notes.size() and _notes[_replay_cursor].at <= track_time:
		if _notes[_replay_cursor].state == 1:
			_play(_playback_tone)
		_replay_cursor += 1
	if track_time >= _phrase_length:
		finish_score(_score())


func _score() -> float:
	var tuning := _progress() if stage == Stage.MONITOR else _tune_score
	mistakes = _wrong_adjustments + _false_presses + _partial_hits + _notes.size() - _hits
	# A wrong adjustment costs one fine step relative to the original offset.
	var tune_precision := _start_error / (_start_error + _wrong_adjustments * _fine_step)
	var false_cost := def.param(&"false_note_cost", t, 0.5)
	var played := clampf((_hit_points - _false_presses * false_cost) / _notes.size(), 0.0, 1.0)
	return lerpf(played, tuning * tune_precision, def.param(&"tune_weight", t, 0.35))


func summary() -> String:
	return "tune=%.2f; wrong_tune=%d; note_points=%.2f/%d; false=%d" % [
			_progress(), _wrong_adjustments, _hit_points, _notes.size(), _false_presses]  # i18n: skip


func _on_finish(_success: bool) -> void:
	_voice.stop()
	_click.stop()
	if AutoTest.enabled:
		AutoTest.note("audio_workbench: tuning %.2f, notes %d/%d, replayed through %d, %.1f s" % [
				_tune_score, _hits, _notes.size(), _replay_cursor, elapsed])


func pause() -> void:
	super()
	if paused:
		_held_tune = &""
		_voice.stop()
		_click.stop()


func _bot_step(_delta: float) -> bool:
	if _waiting():
		if _track_time() >= 0.7:
			_continue()
		return false
	if AutoTest.bot_mode != AutoTest.BotMode.WIN:
		return false
	if stage == Stage.MONITOR:
		if elapsed >= _bot_adjust_at and not is_zero_approx(_error()):
			_bot_adjust_at = elapsed + (0.06 if _fine else 0.13)
			var pitch_error := _target_pitch - _pitch
			var gain_error := _target_gain - _gain
			var tuning := _fine_step if _fine else 0.37
			if not is_zero_approx(pitch_error):
				_adjust(GameInput.RIGHT if pitch_error > 0 else GameInput.LEFT, minf(absf(pitch_error), tuning))
			else:
				_adjust(GameInput.UP if gain_error > 0 else GameInput.DOWN, minf(absf(gain_error), tuning))
	elif stage == Stage.RECORD:
		var now := _track_time()
		for note in _notes:
			if note.state == 0 and now >= note.at - _tier_seconds * 0.27:
				_record(note.lane)
	return false


func _work() -> Rect2:
	return Rect2(22, TITLE_HEIGHT + TAB_HEIGHT + 22, size.x - PANEL_WIDTH - 60,
			size.y - TITLE_HEIGHT - TAB_HEIGHT - STATUS_HEIGHT - 44)


func _rack() -> Rect2:
	var work := _work()
	return Rect2(work.end.x + 16, work.position.y, PANEL_WIDTH, work.size.y)


func _source_button(i: int) -> Rect2:
	return Rect2(_rack().position + Vector2(18 + i * 155, 54), Vector2(144, 60))


func _knob_button(i: int) -> Rect2:
	return Rect2(_rack().position + Vector2(18 + (i % 2) * 236, 191 + (i / 2) * 98), Vector2(62, 54))


func _lane(i: int) -> Rect2:
	var work := _work()
	var lanes_width := work.size.x * RECORD_WIDTH_SHARE
	var lane_width := lanes_width / LANES.size()
	var x := work.get_center().x - lanes_width / 2.0 + 6.0
	return Rect2(x + i * lane_width, work.position.y + 105.0,
			lane_width - 12.0, work.size.y - 143.0)


func _continue_button() -> Rect2:
	var center := _work().get_center()
	return Rect2(center.x - 218.0, center.y + 76.0, 436.0, 64.0)


func _draw() -> void:
	if _notes.is_empty():
		return
	_draw_chrome()
	if stage == Stage.MONITOR:
		_draw_monitor()
	elif _waiting():
		_draw_interlude()
	else:
		_draw_sequencer()


func _draw_chrome() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Style.BG)
	draw_rect(Rect2(0, 0, size.x, TITLE_HEIGHT), Style.SURFACE_2)
	draw_rect(Rect2(0, TITLE_HEIGHT, size.x, TAB_HEIGHT), Style.SURFACE_SOLID)
	draw_rect(Rect2(0, size.y - STATUS_HEIGHT, size.x, STATUS_HEIGHT), Style.SURFACE_2)
	draw_rect(Rect2(22, 23, 12, 12), Style.INK)
	_text(Vector2(51, 37), tr("ЗВУКОВОЙ РЕДАКТОР"), 24, Style.INK)
	_text(Vector2(size.x - 275, 37), "session_%04x.seq" % (rng.seed & 0xffff), 21, Style.INK_2)
	var modes := [tr("Сравнение A/B"), tr("Запись"), tr("Прослушивание")]
	var tab := (int(stage) + 1) / 2
	for i in modes.size():
		var x := 24.0 + i * 238.0
		_text(Vector2(x, 86), modes[i], 20, Style.INK if i == tab else Style.INK_2)
		if i == tab:
			draw_rect(Rect2(x, TITLE_HEIGHT + TAB_HEIGHT - 3, 202, 3), Style.INK)
	var work := _work()
	_panel(work)
	_panel(_rack())
	var status := tr("Совмести волны A и B")
	if stage == Stage.MONITOR and _fine:
		status = tr("Доведи волны до совпадения короткими нажатиями")
	if stage == Stage.READY_RECORD:
		status = tr("Таймер идёт")
	elif stage == Stage.RECORD:
		status = tr("Запиши ноты на линии воспроизведения") if _locked else tr("Запись с текущим сигналом")
	elif stage == Stage.READY_PLAYBACK:
		status = tr("Таймер остановлен")
	elif stage == Stage.PLAYBACK:
		status = tr("Воспроизведение записанной фразы")
	_text(Vector2(24, size.y - 19), status, 21, Style.INK)
	_text(Vector2(size.x - 202, size.y - 19), "MONO / PCM", 19, Style.INK_2)


func _draw_monitor() -> void:
	var a := Style.accent(0)
	var b := Style.accent(1)
	var work := _work()
	var scope := Rect2(work.position + Vector2(20, 54), Vector2(work.size.x - 40, work.size.y - 112))
	_text(work.position + Vector2(20, 35), tr("ОСЦИЛЛОГРАФ"), 21, Style.INK)
	var zoom := smoothstep(0.0, ZOOM_SECONDS, elapsed - _fine_at) if _fine else 0.0
	var left := lerpf(0.0, 0.016, zoom)
	var right := lerpf(SCOPE_SECONDS, 0.0225, zoom)
	var scale := SCOPE_SECONDS / (right - left)
	_text(Vector2(scope.end.x - 168, work.position.y + 35), "A / B    %.1f×" % scale, 21, Style.INK_2)
	_scope_grid(scope)
	_wave(scope, Color(b, 0.67) if _reference else Color(a, 0.67), not _reference, left, right)
	_wave(scope, a if _reference else b, _reference, left, right)
	_text(scope.end + Vector2(-104, 35), "%.1f ms" % (right * 1000.0), 17, Style.INK_2)
	_text(Vector2(scope.position.x, scope.end.y + 35), "%.1f ms" % (left * 1000.0), 17, Style.INK_2)
	var rack := _rack()
	_text(rack.position + Vector2(18, 35), GameInput.key(GameInput.A) + "   " + tr("МОНИТОР A/B"), 20, Style.INK)
	_chip(_source_button(0), tr("A Эталон"), a, _reference)
	_chip(_source_button(1), tr("B Сигнал"), b, not _reference)
	_text(rack.position + Vector2(18, 163), tr("ЧАСТОТА"), 18, Style.INK_2)
	_text(rack.position + Vector2(18, 271), tr("УСИЛЕНИЕ"), 18, Style.INK_2)
	_text(rack.position + Vector2(96, 226), "%.2f Hz" % _hz(_pitch), 24, b)
	_text(rack.position + Vector2(96, 324), "%+.2f dB" % (_gain * GAIN_STEP), 24, b)
	for i in TUNE_ACTIONS.size():
		_chip(_knob_button(i), GameInput.key(TUNE_ACTIONS[i]), Style.INK, _held_tune == TUNE_ACTIONS[i])
	_text(rack.position + Vector2(18, 405), tr("УРОВЕНЬ"), 18, Style.INK_2)
	var gain := _target_gain if _reference else _gain
	var level := _amp(gain) * (0.9 + 0.1 * sin(elapsed * 13.0)) if _voice.playing else 0.0
	_meter(Rect2(rack.position + Vector2(18, 428), Vector2(298, 26)), level, a if _reference else b)
	_text(rack.position + Vector2(18, 514), tr("ДО ЗАПИСИ"), 18, Style.INK_2)
	_text(rack.position + Vector2(234, 514), "%02d s" % ceili(_tune_until - elapsed), 19, Style.INK)
	var mode := tr("ТОЧНАЯ НАСТРОЙКА") if _fine else tr("ПЛАВНАЯ НАСТРОЙКА")
	_text(rack.position + Vector2(18, 573), mode, 18, Style.INK)
	_text(rack.position + Vector2(243, 573), "%d%%" % floori(_alignment() * 100.0), 18, Style.INK_2)


func _wave(scope: Rect2, color: Color, reference: bool, left := 0.0, right := SCOPE_SECONDS) -> void:
	var points := PackedVector2Array()
	var pitch := _target_pitch if reference else _pitch
	var gain := _target_gain if reference else _gain
	const SAMPLES := 256
	for i in SAMPLES:
		var fraction := float(i) / (SAMPLES - 1)
		var seconds := lerpf(left, right, fraction)
		var value := _tone(TAU * _hz(pitch) * seconds) * _amp(gain)
		points.append(Vector2(scope.position.x + scope.size.x * fraction,
				scope.get_center().y - clampf(value * 1.42, -0.91, 0.91) * scope.size.y / 2.0))
	draw_polyline(points, color, 3.0, true)


func _draw_interlude() -> void:
	var record := stage == Stage.READY_RECORD
	var work := _work()
	var center := work.get_center()
	var box := Rect2(center - Vector2(326, 166), Vector2(652, 346))
	_panel(box)
	var title := tr("Готово к записи") if record else tr("Запись завершена")
	_center_text(center + Vector2(0, -74), title, 38, Style.INK)
	var detail := tr("Нажимай ← ↓ →, когда нота дойдёт до линии") if record else "%d / %d  ·  %s" % [
			_hits, _notes.size(), tr("ноты записаны")]
	_center_text(center + Vector2(0, -22), detail, 21, Style.INK_2)
	var cue := tr("Начать запись") if record else tr("Прослушать запись")
	_chip(_continue_button(), GameInput.hint(GameInput.A, cue), Style.INK, true)
	var rack := _rack()
	_text(rack.position + Vector2(18, 36), tr("СЕМПЛ B"), 21, Style.INK)
	_text(rack.position + Vector2(18, 80), "%d Hz   %+d dB" % [roundi(_hz(_pitch)), roundi(_gain * GAIN_STEP)], 22, Style.INK_2)
	var scope := Rect2(rack.position + Vector2(18, 108), Vector2(298, 148))
	_scope_grid(scope)
	_wave(scope, Style.accent(1), false)


func _draw_sequencer() -> void:
	var work := _work()
	var clock := _track_time()
	var playing := stage == Stage.PLAYBACK
	_text(work.position + Vector2(20, 35), tr("ДОРОЖКА B"), 22, Style.INK)
	_text(work.position + Vector2(20, 74), "%03d BPM   /   4/4" % roundi(60.0 / _beat), 18, Style.INK_2)
	_text(Vector2(work.end.x - 196, work.position.y + 74), "%05.2f s" % clock, 20, Style.INK_2)
	for lane in LANES.size():
		var track := _lane(lane)
		var color := Style.accent(lane)
		_panel(track)
		var head := track.end.y - 116.0
		var span := head - track.position.y - 20.0
		var px_per_second := span / (_beat * LOOK_AHEAD)
		var tier_height := _tier_seconds * px_per_second
		var central_half := tier_height / 2.0
		_beat_lines(track, head, span, clock)
		draw_rect(Rect2(track.position.x, head - central_half, track.size.x, tier_height), Color(color, 0.12))
		draw_line(Vector2(track.position.x, head), Vector2(track.end.x, head), Style.INK, 3.0)
		_chip(Rect2(track.get_center().x - 37, head + 58, 74, 46), GameInput.key(LANES[lane]), color, false)
		for note in _notes:
			if note.lane == lane:
				var y := head + (clock - note.at) * px_per_second
				_draw_note(track, y, head, tier_height, note, color, playing)
		_draw_note_burst(lane, track, head, px_per_second)
	var rack := _rack()
	_text(rack.position + Vector2(18, 36), tr("ТРАНСПОРТ"), 22, Style.INK)
	var caption := tr("ПРОСЛУШИВАНИЕ") + " ×5" if playing else (tr("ОТСЧЁТ") if clock < 2.0 * _beat else tr("ЗАПИСЬ"))
	_chip(Rect2(rack.position + Vector2(18, 56), Vector2(298, 62)), caption, Style.accent(1), true)
	_text(rack.position + Vector2(18, 171), tr("СЕМПЛ B"), 19, Style.INK_2)
	_text(rack.position + Vector2(18, 211), "%d Hz   %+d dB" % [roundi(_hz(_pitch)), roundi(_gain * GAIN_STEP)], 21, Style.INK)
	var preview := Rect2(rack.position + Vector2(18, 238), Vector2(298, 110))
	_scope_grid(preview)
	_wave(preview, Style.accent(1), false)
	_text(rack.position + Vector2(18, 404), tr("ЗАПИСАНО"), 18, Style.INK_2)
	_text(rack.position + Vector2(18, 447), "%02d / %02d" % [_hits, _notes.size()], 29, Style.INK)
	_meter(Rect2(rack.position + Vector2(18, 481), Vector2(298, 26)), _hit_points / _notes.size(), Style.accent(1))
	_text(rack.position + Vector2(18, 554), tr("ТОЧНОСТЬ"), 18, Style.INK_2)
	var accuracy := "%d%%" % roundi(100.0 * _hit_points / _hits) if _hits > 0 else "—"
	_text(rack.position + Vector2(237, 554), accuracy, 21, Style.INK)
	for i in TIER_POINTS.size():
		var at := rack.position + Vector2(18 + i * 102, 592)
		draw_rect(Rect2(at, Vector2(80, 14)), Color(Style.accent(1), TIER_OPACITY[i]))
		_text(at + Vector2(0, 40), "%d%%" % roundi(TIER_POINTS[i] * 100.0), 16, Style.INK_2)


func _draw_note(track: Rect2, y: float, head: float, height: float, note: Note, color: Color, playing: bool) -> void:
	if y > head + 2.5 * height:
		return
	var face := color if note.state == 0 else (Style.SUCCESS if note.state == 1 else Style.INK_3)
	var area := Rect2(track.position + Vector2.ONE, Vector2(track.size.x - 2.0, head + 51.0 - track.position.y))
	var wings := TIER_POINTS.size() - 1
	for offset in range(-wings, wings + 1):
		var tier := absi(offset)
		var rect := Rect2(track.position.x + NOTE_INSET, y + (offset - 0.5) * height,
				track.size.x - NOTE_INSET * 2.0, height - 1.0).intersection(area)
		if not rect.has_area():
			continue
		var ink := Color(face, TIER_OPACITY[tier])
		if not playing or note.state == 1:
			draw_rect(rect, ink)
		else:
			draw_rect(rect, ink, false, 1.0)


func _draw_note_burst(lane: int, track: Rect2, head: float, px_per_second: float) -> void:
	var age := (elapsed - _burst_at[lane]) / NOTE_BURST_SECONDS
	if age >= 1.0:
		return
	var y := head + _burst_offset[lane] * px_per_second
	var ink := Color(Style.SUCCESS, 1.0 - age)
	var ring := Rect2(track.position.x + NOTE_INSET, y - 10.0, track.size.x - NOTE_INSET * 2.0, 20.0)
	draw_rect(ring.grow(age * 19.0 if Options.motion else 0.0), ink, false, 3.0)
	if not Options.motion:
		return
	for i in 18:
		var direction := Vector2.from_angle(i * TAU / 18.0)
		var edge := ring.get_center() + Vector2(direction.x * ring.size.x * 0.42, 0)
		var point := edge + direction * (12.0 + age * (36.0 + (i % 3) * 13.0))
		var pixel := Vector2.ONE * (5.0 + (i % 4) * 2.0)
		draw_rect(Rect2(point - pixel / 2.0, pixel), ink)


func _beat_lines(track: Rect2, head: float, span: float, clock: float) -> void:
	var first := maxi(0, ceili(clock / _beat))
	for i in range(first, first + ceili(LOOK_AHEAD) + 1):
		var y := head - (i - clock / _beat) * span / LOOK_AHEAD
		if y < track.position.y:
			continue
		draw_line(Vector2(track.position.x, y), Vector2(track.end.x, y), Style.INK_3, 2.0 if i % 4 == 0 else 1.0)


func _panel(rect: Rect2) -> void:
	draw_rect(rect, Style.SURFACE)
	draw_rect(rect, Style.INK_3, false, 1.0)


func _scope_grid(rect: Rect2) -> void:
	draw_rect(rect, Style.BG)
	var line := Color(Style.INK_3, 0.48)
	for i in range(1, 16):
		var x := rect.position.x + rect.size.x * i / 16.0
		draw_line(Vector2(x, rect.position.y), Vector2(x, rect.end.y), line)
	for i in range(1, 6):
		var y := rect.position.y + rect.size.y * i / 6.0
		draw_line(Vector2(rect.position.x, y), Vector2(rect.end.x, y), line, 2.0 if i == 3 else 1.0)
	draw_rect(rect, Style.INK_3, false, 1.0)


func _meter(rect: Rect2, amount: float, color: Color) -> void:
	const SEGMENTS := 16
	var step := rect.size.x / SEGMENTS
	for i in SEGMENTS:
		draw_rect(Rect2(rect.position + Vector2(i * step, 0), Vector2(step - 4, rect.size.y)),
				color if i < ceili(amount * SEGMENTS) else Style.SURFACE_2)


func _chip(rect: Rect2, label: String, color: Color, selected: bool) -> void:
	draw_rect(rect, color if selected else Style.SURFACE_2)
	draw_rect(rect, color, false, 1.0)
	var font := Style.mono_font()
	var width := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 19).x
	_text(rect.get_center() + Vector2(-width / 2.0, 7), label, 19, Style.BG if selected else color)


func _text(at: Vector2, text: String, font_size: int, color: Color) -> void:
	draw_string(Style.mono_font(), at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)


func _center_text(at: Vector2, text: String, font_size: int, color: Color) -> void:
	var width := Style.mono_font().get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	_text(at - Vector2(width / 2.0, 0), text, font_size, color)
