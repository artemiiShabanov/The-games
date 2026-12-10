extends Control
## HEADLESS=1 sh tools/autotest.sh --scene=workbench_scores_test --frames=60
## Реальные сцены и обработчики действий. Моменты измерения выставлены явно, без реального таймера.

const Graphics := preload("res://scripts/minigames/graphics_workbench.gd")
const Audio := preload("res://scripts/minigames/audio_workbench.gd")
const Arm := preload("res://scripts/minigames/arm_workbench.gd")
const Balance := preload("res://scripts/minigames/balance_workbench.gd")
const Profiler := preload("res://scripts/minigames/profiler_workbench.gd")


var _difficulty := 0.6
var _seed_value := 117


func _ready() -> void:
	AutoTest.bot_mode = AutoTest.BotMode.OFF
	AutoTest.require("workbench_scores")
	_run.call_deferred()


func _game(id: String, time_multiplier := 1.0) -> Minigame:
	var rules: MinigameDef = load("res://resources/minigames/workbenches/" + id + "_workbench.tres")
	var game: Minigame = rules.scene.instantiate()
	game.setup(rules, _difficulty, _seed_value, time_multiplier)
	add_child(game)
	game.start()
	game.set_process(false)
	return game


func _expect(condition: bool, label: String) -> void:
	if not condition:
		AutoTest.fail(label)


func _graphics() -> void:
	var game := _game("graphics") as Graphics
	_expect(is_zero_approx(game._score()), "graphics: без действий")
	game.cursor = Vector2i(game.fill_origin % game.n, game.fill_origin / game.n)
	game._mark()
	var found: float = game._score()
	_expect(is_equal_approx(found, 0.25), "graphics: отличие без заливки")
	game._fill(game._greedy_choice(game.grid))
	var joined: float = game._score()
	_expect(joined > found and joined < 1.0, "graphics: одна осмысленная заливка")
	game._fill(game.grid[game.fill_origin])
	_expect(game._score() < joined, "graphics: лишний ход снижает точность")
	game.free()


func _audio() -> void:
	var game := _game("audio") as Audio
	game._prepare_record()
	game._continue()
	var note := game._notes[0]
	game.elapsed = note.at + game._tier_seconds
	game._record(note.lane)
	var half_note: float = game._score()
	_expect(half_note > 0 and half_note < 0.1, "audio: попадание в соседнюю ступень")
	game.elapsed = game._notes[1].at
	game._record(game._notes[1].lane)
	var exact_note: float = game._score()
	_expect(is_equal_approx(exact_note, 3.0 * half_note), "audio: точное попадание вдвое ценнее соседнего")
	game._record(game._notes[1].lane)
	_expect(is_equal_approx(game._score(), exact_note - half_note), "audio: повторный ввод списывает половину ноты")
	game.free()


func _arm() -> void:
	var game := _game("arm") as Arm
	_expect(is_zero_approx(game._score()) and game._sorted() == 0, "arm: положение фигур до калибровки")
	while game._phase == game.Phase.SHOW:
		game.elapsed = game._next
		game._on_tick(0.1)
	game._press(game._sequence[0])
	var first_key: float = game._score()
	_expect(first_key > 0.0 and first_key < 0.4, "arm: учёт незавершённой серии")
	game._press((game._sequence[1] + 1) % 5)
	_expect(game._score() > 0.0 and game._score() < first_key, "arm: лучший префикс сохраняется со штрафом за повтор")
	game.free()


func _cards() -> void:
	var game := _game("balance") as Balance
	for i in game._hand.size():
		if game._hand[i].data.x > 0:
			game._play(i)
			break
	var points: float = game._total
	_expect(points > 0 and points < game._thresholds[0], "balance: одна карта до первой ступени")
	_expect(is_equal_approx(game._score(), points / game._thresholds[0] / game._thresholds.size()), "balance: вклад внутри ступени")
	# Быстрый перебор реально истощает места в цепочке, даже когда таймер ещё идёт.
	while not game._finishing and game._chain.size() <= game._rules.chain_limit:
		if game._deal_until >= 0:
			game.elapsed = game._deal_until
			game._on_tick(0.01)
		game._play(0)
	_expect(game._finishing and game._chain.size() <= game._rules.chain_limit and
			(game._chain.size() == game._rules.chain_limit or is_equal_approx(game._score(), 1.0)),
			"balance: конец только при исчерпании мест или взятии последнего порога")
	game.free()


func _profiler() -> void:
	var game := _game("profiler") as Profiler
	_expect(is_zero_approx(game._score()), "profiler: до первой починки")
	# Зафиксировать состояние полностью выровненной ленты. Все маршруты, кроме последнего,
	# пройдены реальными командами; таймер последнего истекает за одну клетку до выхода.
	for block in game._profile:
		block.shift = 0
	var belt_only: float = game._score()
	var expected := belt_only
	for i in game._routes.size():
		game._enter_route(game._profile[game._routes[i]])
		game._phase = game.Phase.MAZE
		var route := game._route
		var last: bool = i == game._routes.size() - 1
		var count: int = route.maze_path - int(last)
		if i == 0:
			for dir in 4:
				if route._has_wall(route.cell, dir):
					route.move(game.ROUTE_ACTIONS[(dir + 2) % 4 if route.moves_board() else dir])
					route._on_tick(1.0)
					break
			_expect(route.bumps == 1, "profiler: удар о стену учитывается один раз")
		for step in count:
			var dir: int = route._next_dir()
			route.move(game.ROUTE_ACTIONS[(dir + 2) % 4 if route.moves_board() else dir])
			route._on_tick(1.0)
		expected += (1.0 - belt_only) * count / (route.maze_path + route.bumps) / game._routes.size()
		if last:
			game._on_time_limit_reached()
		else:
			game._leave_route()
			game._close_route()
	var result: float = game._score()
	_expect(result > belt_only and result < 1.0 and is_equal_approx(result, expected),
			"profiler: частично пройденный последний маршрут при таймауте %.5f, ожидается %.5f" % [result, expected])
	game.free()


func _first_release() -> void:
	var regular := _game("profiler") as Profiler
	var first := _game("profiler", 1.5) as Profiler
	_expect(regular._profile.size() == first._profile.size() and first.speed < regular.speed and
			first._route_seconds > regular._route_seconds, "profiler: дополнительное время для того же объёма задач")
	regular.free()
	first.free()


func _run() -> void:
	for level: float in [0.0, 0.6, 1.0]:
		_difficulty = level
		_seed_value += 79
		_graphics()
		_audio()
		_arm()
		_cards()
		_profiler()
	_first_release()
	AutoTest.fulfill("workbench_scores")
	AutoTest.note("Workbench scores checked")
