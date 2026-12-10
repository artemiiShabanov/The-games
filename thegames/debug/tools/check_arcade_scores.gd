extends SceneTree
## Три управляемых прохождения каждой релизной аркады. Сначала эталонный бот,
## затем тот же бот до середины эталонного времени (хотя бы одна заработанная цель) и дальше LOSE,
## затем LOSE с первого кадра. Проверяет промежуточный результат через игровые
## действия, включая ожидание тайм-аута. Журнал игрока и броски багов не участвуют.
## Godot --headless --path thegames -s debug/tools/check_arcade_scores.gd
## Можно передать один сид после --.

const GAMES := ["runner", "rings", "pairs", "stack", "doorway", "inflate",
		"mole", "putt", "walk_rig", "puzzle_cut"]
const STEP := 1.0 / 60.0
const MAX_FRAMES := 4800

enum Strategy { CLEAN, PARTIAL, FAIL }

var failures := 0


func _initialize() -> void:
	call_deferred("_check")


func _check() -> void:
	var seeds: Array[int] = [1, 17, 219]
	var args := OS.get_cmdline_user_args()
	if not args.is_empty():
		seeds = [int(args[0])]
	root.get_node("Debug").skip_cards = true
	for id: String in GAMES:
		var min_partial := 1.0
		var max_partial := 0.0
		var definition: Resource = load("res://resources/minigames/%s.tres" % id)
		for difficulty: float in [0.0, 0.5, 1.0]:
			for level_seed in seeds:
				var clean := _play(definition, difficulty, level_seed, Strategy.CLEAN, 0)
				var partial := _play(definition, difficulty, level_seed, Strategy.PARTIAL, roundi(clean.y / 2))
				var fail := _play(definition, difficulty, level_seed, Strategy.FAIL, 0)
				if not (clean.x >= 0.94 and clean.x <= 1.0 and fail.x >= 0.0 and fail.x < 0.45
						and partial.x > fail.x and partial.x < clean.x):
					failures += 1
					printerr("%s t=%.1f seed=%d: LOSE %.3f, PARTIAL %.3f, WIN %.3f" %
							[id, difficulty, level_seed, fail.x, partial.x, clean.x])
				min_partial = minf(min_partial, partial.x)
				max_partial = maxf(max_partial, partial.x)
				await process_frame
		print("%s: PARTIAL %.3f..%.3f" % [id, min_partial, max_partial])
	root.get_node("AutoTest").bot_mode = 0
	print("Проверено %d прохождений, нарушений %d." % [GAMES.size() * 3 * 3 * seeds.size(), failures])
	await process_frame
	# Освобождение аудиопотоков идёт в реальном времени, как в AutoTest.
	OS.delay_msec(250)
	await process_frame
	quit(0 if failures == 0 else 1)


## X — результат, Y — номер кадра, когда завершился раунд. Ручной шаг вместо
## ускорения Engine сохраняет точность ввода и столкновений на 60 Гц.
func _play(definition: Resource, difficulty: float, level_seed: int, strategy: Strategy, switch_frame: int) -> Vector2:
	var test := root.get_node("AutoTest")
	test.bot_mode = test.BotMode.LOSE if strategy == Strategy.FAIL else test.BotMode.WIN
	var game: Control = definition.scene.instantiate()
	game.call("setup", definition, difficulty, level_seed)
	root.add_child(game)
	game.call("start")
	var frames := 0
	while game.get("running") and frames < MAX_FRAMES:
		if strategy == Strategy.PARTIAL and test.bot_mode == test.BotMode.WIN and frames >= switch_frame:
			# В «Запомни» первая половина иногда целиком уходит на разведку.
			if float(game.call("_score")) > 0.0:
				test.bot_mode = test.BotMode.LOSE
		game.call("_process", STEP)
		frames += 1
	var result := Vector2(game.get("score"), frames)
	for player: AudioStreamPlayer in game.find_children("*", "AudioStreamPlayer", true, false):
		player.stop()
	game.free()
	return result
