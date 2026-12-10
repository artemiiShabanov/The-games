extends Minigame
## Необратимая цепочка, перенабор руки и локальные усиления соседних карт.

const BalanceDef := preload("res://scripts/minigames/balance_workbench_def.gd")
const ScoreCube := preload("res://scripts/minigames/balance_score_cube.gd")
const CardStage := preload("res://scripts/minigames/balance_cards_stage.gd")
const TITLE_HEIGHT := 58.0
const STATUS_HEIGHT := 50.0
const CARD_GAP := 24.0
const CHAIN_SLOTS := 7
const SCORE_UNIT := 10
const BOT_THINK_SECONDS := 0.42
const FLIGHT_SECONDS := 0.39
const COMBO_SECONDS := 0.43
const TURN_AXIS := Vector3(0.39, 0.69, 0.61)
const FLIGHT_AXES: Array[Vector3] = [Vector3(0.65, 0.42, 0.59), Vector3(-0.45, 0.69, 0.57),
		Vector3(0.65, -0.46, 0.60)]

class Card:
	var data: Vector4i
	var right := true
	var turned_at := -INF
	var seat := 0
	var lift := 0.0
	var pin_lift := 0.0
	var column := 0.0

	func _init(values: Vector4i) -> void:
		data = values

class Entry:
	var card: Card
	var points: int
	var visible_points: int
	var lit_at := -INF
	var played_at := -INF
	var launch_rect := Rect2()
	var axis := TURN_AXIS
	var turns := 1.0
	var combo_at: Array[float] = []

class Award:
	var at: float
	var entry: Entry
	var previous: Entry
	var gain: Vector2i
	var bonus := false

var _rules: BalanceDef
var _thresholds := PackedInt32Array()
var _deck: Array[Vector4i] = []
var _hand: Array[Card] = []
var _incoming: Array[Card] = []
var _chain: Array[Entry] = []
var _awards: Array[Award] = []
var _held: Card
var _selected := 0
var _total := 0
var _visible_total := 0
var _unlocked_tier := 1
var _shuffled_tier := 0
var _deals := 0
var _deal_until := -1.0
var _finishing := false
var _review_until := -1.0
var _next_bot_at := 0.0
var _motion_rng := RandomNumberGenerator.new()

@onready var _cube: ScoreCube = $ScoreCube
@onready var _cards_3d: CardStage = $Cards


func _on_start() -> void:
	_rules = def as BalanceDef
	for i in _rules.thresholds.size():
		_thresholds.append(roundi(lerpf(_rules.thresholds[i], _rules.hard_thresholds[i], t)) * SCORE_UNIT)
	_motion_rng.seed = hash([rng.seed, "card_motion"])
	_cards_3d.prepare(CHAIN_SLOTS + _rules.opening_hand * 2, [_suit_color(0), _suit_color(1), _suit_color(2)])
	_hand = _new_hand()
	_layout_cube()
	resized.connect(_layout_cube)
	_next_bot_at = elapsed + 0.55
	queue_redraw()


func _shuffle_deck() -> void:
	_deck = _rules.cards.filter(func(card: Vector4i) -> bool: return card.w <= _unlocked_tier)
	for i in range(_deck.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var card := _deck[i]
		_deck[i] = _deck[j]
		_deck[j] = card
	_shuffled_tier = _unlocked_tier


func _new_hand() -> Array[Card]:
	var hand: Array[Card] = []
	var seen: Array[Vector4i] = []
	if _held != null:
		hand.append(_held)
		seen.append(_held.data)
	if _shuffled_tier != _unlocked_tier:
		_shuffle_deck()
	while hand.size() < _rules.opening_hand:
		if _deck.is_empty():
			_shuffle_deck()
		var data: Vector4i = _deck.pop_back()
		if not seen.has(data):
			var card := Card.new(data)
			card.seat = hand.size()
			if _held != null and card.seat <= _held.seat:
				card.seat -= 1
			hand.append(card)
			seen.append(data)
	hand.sort_custom(func(a: Card, b: Card) -> bool: return a.seat < b.seat)
	for slot in hand.size():
		if hand[slot] != _held:
			hand[slot].column = _column(slot, hand.size())
	return hand


func _select(slot: int) -> void:
	if slot != _selected:
		_selected = slot
		sfx(MiniSfx.Kind.TAP, 530.0, 1.0, -9.0)


func _pin() -> void:
	if _hand.is_empty():
		return
	if _held != _hand[_selected]:
		_held = _hand[_selected]
		sfx(MiniSfx.Kind.TAP, 660.0)


func _unpin() -> void:
	if _held != null:
		_held = null
		sfx(MiniSfx.Kind.TAP, 360.0)


func _rotate() -> void:
	if _hand.is_empty():
		return
	var card := _hand[_selected]
	card.right = not card.right
	card.turned_at = elapsed
	sfx(MiniSfx.Kind.TAP, 490.0)


func _redraw() -> void:
	if _deal_until >= 0.0:
		return
	_deal_until = elapsed + _rules.redraw_seconds
	_incoming = _new_hand()
	_deals += 1
	sfx(MiniSfx.Kind.TAP, 285.0)


## x — вклад новой карты, y — добавка, если её стрелка усилила соседа слева.
## Бонус масти начисляется только здесь и сохраняется во вкладе новой карты.
func _placement(card: Card, right: bool, previous: Entry) -> Vector2i:
	var points := card.data.x * SCORE_UNIT
	var added_to_previous := 0
	if previous != null:
		if card.data.y == previous.card.data.y:
			points = roundi(points * _rules.suit_percent / 100.0)
		if card.data.x == previous.card.data.x:
			points = roundi(points * _rules.value_percent / 100.0)
		if previous.card.right:
			points *= previous.card.data.z
		if not right:
			added_to_previous = previous.points * (card.data.z - 1)
	return Vector2i(points, added_to_previous)


func _previous() -> Entry:
	return _chain.back() if not _chain.is_empty() else null


func _play(slot: int) -> void:
	if slot < 0 or slot >= _hand.size():
		return
	var card := _hand[slot]
	var previous := _previous()
	var gain := _placement(card, card.right, previous)
	if previous != null:
		previous.points += gain.y
	var entry := Entry.new()
	entry.card = card
	entry.points = gain.x
	entry.played_at = elapsed
	entry.launch_rect = _hand_card(slot)
	entry.launch_rect.position.y -= _card_raise(card)
	entry.axis = FLIGHT_AXES[_motion_rng.randi_range(0, FLIGHT_AXES.size() - 1)]
	entry.turns = -1.0 if _motion_rng.randf() < 0.5 else 1.0
	_chain.append(entry)
	var nominal := card.data.x * SCORE_UNIT
	var bonus := gain - Vector2i(nominal, 0)
	var arrival := elapsed + (FLIGHT_SECONDS if Options.motion else 0.0)
	_queue_award(arrival, entry, previous, Vector2i(nominal, 0), false)
	var combo := previous != null and (previous.card.data.y == card.data.y or previous.card.data.x == card.data.x
			or previous.card.right and previous.card.data.z > 1 or not card.right and card.data.z > 1)
	if combo:
		_mark_combo(arrival)
		_queue_award(arrival + (COMBO_SECONDS if Options.motion else 0.0), entry, previous, bonus, true)
	_hand.remove_at(slot)
	if _held == card:
		_held = null
	_selected = clampi(slot, 0, maxi(_hand.size() - 1, 0))
	var delta := gain.x + gain.y
	_total += delta
	var rank := _rank()
	_unlocked_tier = maxi(_unlocked_tier, mini(3, rank + 1))
	if rank == _thresholds.size() or _chain.size() >= _rules.chain_limit:
		_end_chain()
	elif _hand.is_empty():
		_redraw()


func _queue_award(at: float, entry: Entry, previous: Entry, gain: Vector2i, bonus: bool) -> void:
	var award := Award.new()
	award.at = at
	award.entry = entry
	award.previous = previous
	award.gain = gain
	award.bonus = bonus
	var index := _awards.size()
	while index > 0 and _awards[index - 1].at > at:
		index -= 1
	_awards.insert(index, award)


func _show_due_awards() -> void:
	while not _awards.is_empty() and elapsed >= _awards[0].at:
		var award: Award = _awards.pop_front()
		award.entry.visible_points += award.gain.x
		award.entry.lit_at = elapsed
		if award.previous != null and award.gain.y != 0:
			award.previous.visible_points += award.gain.y
			award.previous.lit_at = elapsed
		var rank_before := _rank_for(_visible_total)
		var delta := award.gain.x + award.gain.y
		_visible_total += delta
		var crossed := _rank_for(_visible_total) > rank_before
		_cube.update_total(_number(_visible_total), float(delta) / SCORE_UNIT, crossed, award.bonus)
		if crossed:
			sfx(MiniSfx.Kind.WIN, 492.0)
		elif award.bonus:
			sfx(MiniSfx.Kind.HIT, 683.0)
		else:
			sfx(MiniSfx.Kind.HIT, clampf(400.0 + float(delta) * 0.7, 240.0, 650.0))


func _mark_combo(at: float) -> void:
	var last: Vector4i = _chain.back().card.data
	var same_suit := true
	var same_value := true
	var first := _chain.size() - 2
	for i in range(first, -1, -1):
		var data := _chain[i].card.data
		same_suit = same_suit and last.y == data.y
		same_value = same_value and last.x == data.x
		if not same_suit and not same_value:
			break
		first = i
	for i in range(first, _chain.size()):
		_chain[i].combo_at.append(at)


func _rank() -> int:
	return _rank_for(_total)


func _rank_for(points: int) -> int:
	for i in _thresholds.size():
		if points < _thresholds[i]:
			return i
	return _thresholds.size()


func _unhandled_input(event: InputEvent) -> void:
	if not running or _finishing or _deal_until >= 0.0 or event.is_echo():
		return
	if event.is_action_pressed(GameInput.B):
		_redraw()
	elif event.is_action_pressed(GameInput.DOWN):
		_unpin()
	elif _hand.is_empty():
		return
	elif event.is_action_pressed(GameInput.LEFT):
		_select(wrapi(_selected - 1, 0, _hand.size()))
	elif event.is_action_pressed(GameInput.RIGHT):
		_select(wrapi(_selected + 1, 0, _hand.size()))
	elif event.is_action_pressed(GameInput.UP):
		_pin()
	elif _is_rotation_key(event):
		_rotate()
	elif GameInput.is_a(event):
		_play(_selected)
	else:
		return
	queue_redraw()
	get_viewport().set_input_as_handled()


func _is_rotation_key(event: InputEvent) -> bool:
	var key := event as InputEventKey
	if key != null:
		return key.pressed and (key.physical_keycode == KEY_R or key.keycode == KEY_R)
	var pad := event as InputEventJoypadButton
	return pad != null and pad.pressed and pad.button_index == JOY_BUTTON_RIGHT_SHOULDER


func _on_mouse(event: InputEventMouse) -> bool:
	if _deal_until >= 0.0 or _finishing:
		return false
	var click := event as InputEventMouseButton
	var clicked := click != null and click.pressed
	if clicked and click.button_index == MOUSE_BUTTON_LEFT:
		for i in 4:
			if not _button_rect(i).has_point(event.position):
				continue
			match i:
				0:
					_rotate()
				1:
					_pin()
				2:
					_unpin()
				3:
					_redraw()
			queue_redraw()
			return true
	for slot in _hand.size():
		var hit := _hand_card(slot)
		hit = hit.merge(Rect2(hit.position - Vector2(0, _card_raise(_hand[slot])), hit.size))
		if not hit.has_point(event.position):
			continue
		if event is InputEventMouseMotion:
			_select(slot)
			queue_redraw()
		elif clicked:
			if click.button_index == MOUSE_BUTTON_LEFT:
				_play(slot)
			elif click.button_index == MOUSE_BUTTON_RIGHT:
				_select(slot)
				_rotate()
			else:
				return false
			queue_redraw()
			return true
		break
	return false


func _mouse_action(_button: MouseButton, _position: Vector2) -> StringName:
	return &""


func _bot_step(_delta: float) -> bool:
	if AutoTest.bot_mode != AutoTest.BotMode.WIN or elapsed < _next_bot_at or _finishing \
			or _deal_until >= 0.0:
		return false
	_next_bot_at = elapsed + BOT_THINK_SECONDS
	var best_slot := -1
	var best_right := true
	var best := 0.0
	# При конечной длине цепочки ценность руки — очки на место. Плохой остаток
	# можно сменить: бот, как и игрок, платит за новую раздачу временем.
	var slots_left := _rules.chain_limit - _chain.size()
	var available := mini(_hand.size(), slots_left)
	for slot in _hand.size():
		var card := _hand[slot]
		for right: bool in [true, false]:
			var gains := _placement(card, right, _previous())
			for depth in range(1, available + 1):
				var forecast := _best_followup(card.data, right, gains.x, 1 << slot, depth - 1)
				var value := float(gains.x + gains.y + forecast) / depth
				if value > best:
					best_slot = slot
					best_right = right
					best = value
	var required_average := float(_thresholds[-1] - _total) / slots_left
	var time_to_deal := _rules.redraw_seconds + BOT_THINK_SECONDS * slots_left
	if best_slot < 0 or (best < required_average and time_left > time_to_deal):
		_redraw()
	else:
		_hand[best_slot].right = best_right
		_play(best_slot)
	return false


func _best_followup(data: Vector4i, right: bool, points: int, used: int, remaining: int) -> int:
	if remaining == 0:
		return 0
	var other := Entry.new()
	other.card = Card.new(data)
	other.card.right = right
	other.points = points
	var best := 0
	for i in _hand.size():
		if used & (1 << i):
			continue
		for facing: bool in [true, false]:
			var gain := _placement(_hand[i], facing, other)
			var follow := _best_followup(_hand[i].data, facing, gain.x, used | (1 << i), remaining - 1)
			best = maxi(best, gain.x + gain.y + follow)
	return best


func _on_tick(delta: float) -> void:
	_cube.step(delta)
	_show_due_awards()
	for slot in _hand.size():
		var card := _hand[slot]
		var selection := float(slot == _selected)
		var pinned := float(card == _held)
		card.lift = move_toward(card.lift, selection, delta * 9.0) if Options.motion else selection
		card.pin_lift = move_toward(card.pin_lift, pinned, delta * 6.0) if Options.motion else pinned
		if _deal_until < 0.0:
			_center_card(card, _column(slot, _hand.size()), delta)
		elif card == _held:
			_center_card(card, _column(_incoming.find(card), _incoming.size()), delta)
	if _finishing:
		if not _awards.is_empty():
			queue_redraw()
			return
		if _review_until < 0.0:
			_review_until = elapsed + _rules.review_seconds
		if elapsed >= _review_until:
			finish_score(_score())
	elif _deal_until >= 0.0 and elapsed >= _deal_until:
		_deal_until = -1.0
		_hand = _incoming
		_incoming = []
		_selected = _hand.find(_held) if _held != null else 0
		sfx(MiniSfx.Kind.TAP, 565.0)
	queue_redraw()


func _center_card(card: Card, target: float, delta: float) -> void:
	card.column = move_toward(card.column, target, delta * 8.0) if Options.motion else target


func _countdown_active() -> bool:
	return not _finishing


func _on_time_limit_reached() -> void:
	_end_chain()


func _end_chain() -> void:
	_finishing = true
	_deal_until = -1.0
	_incoming.clear()
	if Debug.skip_cards:
		finish_score(_score())
	queue_redraw()


func _score() -> float:
	var rank := _rank()
	if rank == _thresholds.size():
		mistakes = 0
		return 1.0
	var lower := 0 if rank == 0 else _thresholds[rank - 1]
	var fraction := inverse_lerp(float(lower), float(_thresholds[rank]), maxf(_total, 0))
	return (rank + fraction) / _thresholds.size()


func summary() -> String:
	return "points=%s; target=%s; cards=%d/%d; deals=%d" % [_number(_total),
			_number(_thresholds[-1]), _chain.size(), _rules.chain_limit, _deals]  # i18n: skip


func _on_finish(_success: bool) -> void:
	if AutoTest.enabled:
		AutoTest.note("balance_workbench: %s points, rank %d, %d cards, %d redraws" % [
				_number(_total), _rank(), _chain.size(), _deals])


func _number(points: int) -> String:
	if points % SCORE_UNIT == 0:
		return str(roundi(float(points) / SCORE_UNIT))
	return "%.1f" % (float(points) / SCORE_UNIT)


func _signed(points: int) -> String:
	return "+" + _number(points) if points > 0 else _number(points)


func _work() -> Rect2:
	return Rect2(22, TITLE_HEIGHT + 22, size.x - 44, size.y - TITLE_HEIGHT - STATUS_HEIGHT - 44)


func _layout_cube() -> void:
	var work := _work()
	_cube.size = Vector2(370, work.size.y * 0.34)
	_cube.position = Vector2(work.get_center().x - _cube.size.x / 2.0, work.position.y)


func _hand_card(slot: int) -> Rect2:
	return _column_rect(_hand[slot].column if slot < _hand.size() else 0.0)


func _column(slot: int, count: int) -> float:
	return float(slot) - (count - 1) / 2.0


func _column_rect(column: float) -> Rect2:
	var work := _work()
	var height := work.size.y * 0.24
	var width := height * CardStage.RATIO
	return Rect2(work.get_center().x - width / 2.0 + column * (width + CARD_GAP),
			work.position.y + work.size.y * 0.645, width, height)


func _button_rect(index: int) -> Rect2:
	var work := _work()
	var width := minf(194.0, (work.size.x - 90.0) / 5.0)
	return Rect2(work.end.x - 24 - (4 - index) * (width + 11.0) + 11.0,
			work.end.y - 46.0, width, 34.0)


func _draw() -> void:
	if _rules == null:
		return
	_cards_3d.begin_frame()
	_draw_shell()
	_draw_score_notes()
	_draw_chain()
	_draw_hand()
	_cards_3d.end_frame()


func _draw_shell() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Style.BG)
	draw_rect(Rect2(0, 0, size.x, TITLE_HEIGHT), Style.SURFACE_2)
	draw_rect(Rect2(0, size.y - STATUS_HEIGHT, size.x, STATUS_HEIGHT), Style.SURFACE_2)
	draw_rect(Rect2(22, 23, 12, 12), Style.INK)
	_text(Vector2(50, 37), tr("ЦЕПОЧКА БАЛАНСА"), 24, Style.INK)
	_text(Vector2(size.x - 251, 37), "chain_%04x.cfg" % (rng.seed & 0xffff), 19, Style.INK_2)
	_panel(_work(), Style.SURFACE)
	var status := tr("Совпадение масти или номинала усиливает новую карту")
	if _review_until >= 0.0:
		status = tr("Цепочка завершена")
	elif _deal_until >= 0.0:
		status = tr("Перенабор руки")
	_text(Vector2(24, size.y - 18), status, 20, Style.INK)


func _draw_score_notes() -> void:
	var work := _work()
	var rank := _rank_for(_visible_total)
	var goal_x := work.get_center().x + 249.0
	var y := work.position.y + work.size.y * 0.15
	if rank < _thresholds.size():
		_text(Vector2(goal_x, y), tr("СЛЕДУЮЩИЙ ПОРОГ"), 18, Style.INK_2)
		_text(Vector2(goal_x, y + 51), _number(_thresholds[rank]), 43, Style.INK)
	else:
		_text(Vector2(goal_x, y + 28), tr("ПОРОГ ДОСТИГНУТ"), 22, Style.SUCCESS)
	var at := Vector2(work.get_center().x - 458.0, y)
	_text(at, tr("СОВПАДЕНИЯ"), 18, Style.INK_2)
	_text(at + Vector2(0, 34), "%s ×%.1f" % [tr("Масть"), _rules.suit_percent / 100.0], 21, Style.INK)
	_text(at + Vector2(0, 66), "%s ×%s" % [tr("Номинал"), _number(roundi(_rules.value_percent / 10.0))], 21, Style.INK)


func _draw_chain() -> void:
	var work := _work()
	var y := work.position.y + work.size.y * 0.32
	var area := Rect2(work.position.x + 22, y - 10, work.size.x - 44, work.size.y * 0.278)
	_panel(area, Style.BG)
	_text(area.position + Vector2(16, 29), "%s  %02d / %02d" % [tr("ЦЕПОЧКА"), _chain.size(), _rules.chain_limit], 18, Style.INK_2)
	var height := area.size.y - 51.0
	var width := height * CardStage.RATIO
	var span := width * CHAIN_SLOTS + CARD_GAP * (CHAIN_SLOTS - 1)
	var start_x := area.get_center().x - span / 2.0
	var first := maxi(_chain.size() - CHAIN_SLOTS + 1, 0)
	var displayed := _chain.size() - first
	var cy := y + 31.0
	for slot in CHAIN_SLOTS:
		var rect := Rect2(start_x + slot * (width + CARD_GAP), cy, width, height)
		if slot < displayed:
			var entry := _chain[first + slot]
			var pulse := clampf(1.0 - (elapsed - entry.lit_at) / 0.25, 0.0, 1.0)
			_draw_entry(rect, entry, pulse > 0.15)
			if first + slot > 0 and (not Options.motion or elapsed >= entry.played_at + FLIGHT_SECONDS):
				var last := _chain[first + slot - 1].card.data
				var pos := Vector2(rect.position.x - CARD_GAP / 2.0, rect.get_center().y)
				if entry.card.data.y == last.y:
					_suit_mark(pos - Vector2(0, 10), entry.card.data.y, 5.0)
				if entry.card.data.x == last.x:
					_center_text(pos + Vector2(0, 18), "=", 18, Style.SUCCESS)
		elif slot == displayed and not _finishing:
			draw_rect(rect, Style.INK_3, false, 1.0)
			_text(rect.get_center() + Vector2(-7, 9), "+", 22, Style.INK_2)
	if first > 0:
		_text(Vector2(start_x - 27, cy + height / 2.0 + 8.0), "…", 20, Style.INK_2)


func _draw_entry(rect: Rect2, entry: Entry, lit: bool) -> void:
	var axis := TURN_AXIS
	var turn := 0.0
	var airborne := 0.0
	if Options.motion:
		var flight := clampf((elapsed - entry.played_at) / FLIGHT_SECONDS, 0.0, 1.0)
		if flight < 1.0:
			var k := smoothstep(0.0, 1.0, flight)
			rect = Rect2(entry.launch_rect.position.lerp(rect.position, k), entry.launch_rect.size.lerp(rect.size, k))
			airborne = sin(flight * PI) * 1.8
			rect.position += Vector2(entry.turns * 47.0, -56.0) * airborne
			axis = entry.axis
			turn = TAU * entry.turns * k
		else:
			for started in entry.combo_at:
				var phase := (elapsed - started) / COMBO_SECONDS
				if phase > 0.0 and phase < 1.0:
					turn += TAU * smoothstep(0.0, 1.0, phase)
					airborne = maxf(airborne, sin(phase * PI) * 0.5)
			rect.position.y -= airborne * 26.0
	var points := entry.visible_points
	if Options.motion and elapsed < entry.played_at + FLIGHT_SECONDS:
		points = entry.card.data.x * SCORE_UNIT
	_draw_card(rect, entry.card, lit, true, points, axis, turn, airborne)


func _draw_hand() -> void:
	if _review_until >= 0.0:
		return
	var work := _work()
	_text(Vector2(work.position.x + 25, _hand_card(0).position.y - 14), tr("РУКА"), 19, Style.INK)
	if _deal_until >= 0.0:
		_draw_redraw(work)
	elif _hand.is_empty():
		_text(work.get_center() + Vector2(-133, work.size.y * 0.27), tr("Набери новую руку"), 24, Style.INK_2)
	else:
		for i in _hand.size():
			_draw_card(_hand_card(i), _hand[i], i == _selected)
	var labels: Array[String] = [
		("RB" if GameInput.device == GameInput.Device.GAMEPAD else "R") + " " + tr("Повернуть"),
		GameInput.hint(GameInput.UP, tr("Закрепить")),
		GameInput.hint(GameInput.DOWN, tr("Открепить")),
		GameInput.hint(GameInput.B, tr("Перенабор")),
	]
	_text(Vector2(work.position.x + 24, work.end.y - 22), "%s %s    %s" % [GameInput.key(GameInput.LEFT),
			GameInput.key(GameInput.RIGHT), GameInput.hint(GameInput.A, tr("Сыграть карту"))], 19,
			Style.INK_2 if _deal_until >= 0 or _finishing else Style.INK)
	for i in labels.size():
		var rect := _button_rect(i)
		_panel(rect, Style.SURFACE_2)
		_text(rect.position + Vector2(12, 23), labels[i], 17,
				Style.INK_2 if _deal_until >= 0 or _finishing or (i < 2 and _hand.is_empty()) or (i == 2 and _held == null) else Style.INK)


func _draw_redraw(work: Rect2) -> void:
	var remaining := maxf(_deal_until - elapsed, 0.0)
	var progress := 1.0 - remaining / _rules.redraw_seconds
	var bar := Rect2(work.position.x + 26.0, _hand_card(0).get_center().y, 238, 6)
	_text(bar.position - Vector2(0, 18), "%s  %.1f" % [tr("Перенабор руки"), remaining], 18, Style.INK)
	draw_rect(bar, Style.SURFACE_2)
	draw_rect(Rect2(bar.position, Vector2(bar.size.x * progress, bar.size.y)), Style.accent(1))
	if _held != null:
		_draw_card(_column_rect(_held.column), _held, true)
	if not Options.motion:
		return
	var offscreen := size.y - _column_rect(0.0).position.y + 55.0
	for card in _hand:
		if card == _held:
			continue
		var rect := _column_rect(card.column)
		var leave := smoothstep(card.seat * 0.03, 0.30 + card.seat * 0.03, progress)
		if leave < 1.0:
			rect.position.y += offscreen * leave
			_draw_card(rect, card, false, false, 0, TURN_AXIS, leave * TAU)
	for card in _incoming:
		if card == _held:
			continue
		var start := 0.34 + card.seat * 0.095
		if progress < start:
			continue
		var enter := smoothstep(start, start + 0.32, progress)
		var target := _column_rect(card.column)
		var rect := target
		rect.position.y += offscreen * (1.0 - enter)
		_draw_card(rect, card, false, false, 0, TURN_AXIS, (enter - 1.0) * TAU)
		_cards_3d.deal_pixels(target.get_center(), _suit_color(card.data.y),
				(progress - start - 0.15) / 0.23, card.seat)


func _card_raise(card: Card) -> float:
	return card.lift * 18.0 + card.pin_lift * 34.0


func _draw_card(rect: Rect2, card: Card, selected: bool, applied := false, points := 0,
		axis := TURN_AXIS, turn := 0.0, airborne := 0.0) -> void:
	var age := (elapsed - card.turned_at) / 0.22
	if Options.motion and not applied and age >= 0.0 and age < 1.0:
		turn += TAU * smoothstep(0.0, 1.0, age)
	var lift := card.lift if not applied else airborne
	var pin := card.pin_lift if not applied else 0.0
	var nominal := card.data.x * SCORE_UNIT
	var detail := _signed(points) if applied and points != nominal else ""
	var effect := ""
	if card.data.z > 1:
		effect = "×%d →" % card.data.z if card.right else "← ×%d" % card.data.z
	var icons := ["○", "△", "◇"]
	var badge := "%s %s" % [icons[card.data.y], "·".repeat(card.data.w)]
	if not applied:
		rect.position.y -= _card_raise(card)
	_cards_3d.card(rect, card.data.y, badge,
			_signed(nominal), detail, effect, lift, pin, axis, turn, selected,
			Style.DANGER if nominal < 0 else Style.INK)


func _suit_color(suit: int) -> Color:
	match suit:
		0:
			return Style.accent(1)
		1:
			return Style.accent(0)
	return Color("#ba98ff")


func _suit_mark(at: Vector2, suit: int, radius: float) -> void:
	var ink := _suit_color(suit)
	match suit:
		0:
			draw_arc(at, radius, 0, TAU, 22, ink, 2.5, true)
		1:
			var points := PackedVector2Array([at - Vector2(0, radius),
					at + Vector2(radius, radius), at + Vector2(-radius, radius), at - Vector2(0, radius)])
			draw_polyline(points, ink, 2.5, true)
		_:
			var points := PackedVector2Array([at + Vector2(0, radius),
					at + Vector2(radius, 0), at - Vector2(0, radius), at - Vector2(radius, 0), at + Vector2(0, radius)])
			draw_polyline(points, ink, 2.5, true)


func _panel(rect: Rect2, fill: Color) -> void:
	draw_rect(rect, fill)
	draw_rect(rect, Style.INK_3, false, 1.0)


func _text(at: Vector2, label: String, font_size: int, ink: Color) -> void:
	draw_string(Style.mono_font(), at, label, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, ink)


func _center_text(at: Vector2, label: String, font_size: int, ink: Color) -> void:
	var width := Style.mono_font().get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	_text(at - Vector2(width / 2.0, 0), label, font_size, ink)
