extends SceneTree
## Godot --headless --path thegames -s debug/tools/check_card_strategies.gd
## Три стратегии на одинаковых раздачах. Одинаковое время обдумывания, точные
## игровые правила направления карты, уровней колоды, перенабора, таймера и длины цепочки.

enum Policy { FIRST, GREEDY, PLAN }
const DEALS := 48
const FIRST_SEED := 5100
const STEP := 0.1


func _initialize() -> void:
	_compare.call_deferred()


func _compare() -> void:
	var rules: Resource = load("res://resources/minigames/workbenches/balance_workbench.tres")
	var debug := root.get_node("Debug")
	debug.skip_cards = true
	var failures := 0
	for difficulty: float in [0.0, 0.6, 1.0]:
		var previous := -1.0
		for policy in [Policy.FIRST, Policy.GREEDY, Policy.PLAN]:
			var scores: Array[float] = []
			var wins := 0
			for i in DEALS:
				var score := _trial(rules, difficulty, FIRST_SEED + i, policy)
				if score < 0:
					failures += 1
				scores.append(score)
				wins += int(is_equal_approx(score, 1.0))
				await process_frame
			scores.sort()
			var median := (scores[DEALS / 2 - 1] + scores[DEALS / 2]) * 0.5
			print("t=%.1f %s median=%.3f goal=%d/%d" % [difficulty, Policy.keys()[policy], median, wins, DEALS])
			if median <= previous:
				printerr("Более глубокий выбор карты должен повышать медианный счёт")
				failures += 1
			previous = median
	root.get_node("AutoTest").bot_mode = 0
	await process_frame
	OS.delay_msec(250)
	await process_frame
	quit(1 if failures else 0)


func _trial(rules: Resource, difficulty: float, level_seed: int, policy: Policy) -> float:
	var test := root.get_node("AutoTest")
	test.bot_mode = test.BotMode.WIN if policy == Policy.PLAN else test.BotMode.OFF
	var game: Control = rules.scene.instantiate()
	game.call("setup", rules, difficulty, level_seed)
	root.add_child(game)
	game.call("start")
	var next_action := float(game.get("_next_bot_at"))
	var cadence: float = game.get_script().get_script_constant_map()["BOT_THINK_SECONDS"]
	var steps := ceili((rules.time_seconds + 3.0) / STEP)
	for i in steps:
		if not game.get("running"):
			break
		var ready: bool = not game.get("_finishing") and game.get("_deal_until") < 0
		if policy != Policy.PLAN and ready and game.get("elapsed") + STEP >= next_action:
			var hand: Array = game.get("_hand")
			var chosen := 0
			if policy == Policy.GREEDY:
				chosen = _immediate(game, hand)
			game.call("_play", chosen)
			next_action = float(game.get("elapsed")) + STEP + cadence
		game.call("_process", STEP)
	var result: float = game.get("score")
	for voice: AudioStreamPlayer in game.find_children("*", "AudioStreamPlayer", true, false):
		voice.stop()
	game.free()
	return result


func _immediate(game: Control, hand: Array) -> int:
	var slot := 0
	var right := true
	var best := -INF
	var previous: Variant = game.call("_previous")
	for i in hand.size():
		for face: bool in [true, false]:
			var gain: Vector2i = game.call("_placement", hand[i], face, previous)
			var points := gain.x + gain.y
			if points > best:
				best = points
				slot = i
				right = face
	hand[slot].right = right
	return slot
