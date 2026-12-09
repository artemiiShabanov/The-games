extends Minigame
## Common controls for the four untimed-move puzzles inside the sprint timer.
const Depth := preload("res://scripts/minigames/arcade_depth.gd")
var stage: Depth
var selection := 0
var choices := 0
var solved := false
var reveal := 0.0
var bot_pause := 0.0
var reject := 0.0
var click_sound := MiniSfx.tap(380.0)
var confirm_sound := MiniSfx.hit(490.0)


func _on_start() -> void:
	if Style.terminal():
		stage = Depth.new()
		stage.setup(self)
	add_child(click_sound)
	add_child(confirm_sound)
	_deal()
	queue_redraw()


func _deal() -> void:
	pass


func _unhandled_input(event: InputEvent) -> void:
	if not running or paused or solved or event.is_echo():
		return
	var action := GameInput.action_of(event)
	if action == &"" or not event.is_action_pressed(action):
		return
	if action == GameInput.LEFT or action == GameInput.RIGHT:
		selection = posmod(selection + (1 if action == GameInput.RIGHT else -1),choices)
		click_sound.play()
	elif GameInput.is_a(event) or action == GameInput.UP:
		_act(1)
	elif action == GameInput.DOWN or action == GameInput.B:
		_act(-1)
	else:
		return
	get_viewport().set_input_as_handled()
	queue_redraw()


func _act(_direction: int) -> void:
	pass


func _win() -> void:
	solved = true
	confirm_sound.play()
	queue_redraw()


func _countdown_active() -> bool:
	return not solved


func _score() -> float:
	return 1.0 if solved else 0.0


func _on_tick(delta: float) -> void:
	reject = maxf(0,reject-delta)
	if solved:
		reveal += delta
		if reveal >= 1.45:
			finish_score(1)
	queue_redraw()


func _bot_step(delta: float) -> bool:
	if AutoTest.bot_mode == AutoTest.BotMode.WIN and not solved:
		bot_pause += delta
		if bot_pause >= 0.82:
			bot_pause = 0
			_bot_move()
	return false


func _bot_move() -> void:
	pass


func _label(at: Vector2, value: String, ink: Color, px := 23) -> void:
	draw_string(Style.mono_font(),at,value,HORIZONTAL_ALIGNMENT_LEFT,-1,px,ink)


func _plate(rect: Rect2,ink: Color,depth: float,z := 0.0) -> void:
	if stage:
		stage.plate(rect,ink,depth,z)
	else:
		draw_rect(rect,ink)
