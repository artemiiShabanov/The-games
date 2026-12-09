extends Minigame
## Shared press/release gesture for the two tension prototypes.

const Depth := preload("res://scripts/minigames/arcade_depth.gd")
var stage: Depth
var charging := false
var charge_time := 0.0
var power := 0.0
var charge_rate: float
var released_sound := MiniSfx.tap(480.0)
var contact_sound := MiniSfx.hit(392.0)


func _on_start() -> void:
	charge_rate = def.param(&"rate", t, 0.8)
	if Style.terminal():
		stage = Depth.new()
		stage.setup(self)
	add_child(released_sound)
	add_child(contact_sound)


func _unhandled_input(event: InputEvent) -> void:
	if not running or paused or event.is_echo():
		return
	if GameInput.is_a(event):
		_start_charge()
	elif event.is_action_released(GameInput.A):
		_release_charge()
	else:
		return
	get_viewport().set_input_as_handled()


func _start_charge() -> void:
	if not charging and _can_charge():
		charging = true
		charge_time = 0.0
		power = 0.0


func _release_charge() -> void:
	if charging:
		charging = false
		released_sound.play()
		_launch()


func _on_tick(delta: float) -> void:
	if charging:
		charge_time += delta
		power = pingpong(charge_time * charge_rate, 1.0)
		if not AutoTest.bot_active() and not GameInput.a_pressed():
			_release_charge()
	queue_redraw()


func _can_charge() -> bool:
	return true


func _launch() -> void:
	pass
