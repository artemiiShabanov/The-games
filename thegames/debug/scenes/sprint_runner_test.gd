extends Control
## Тестовая сцена раннера спринтов: план из 8 для платформера × 8-bit с заглушками мини-игр.
## Раздел «Мини-игры» дебаг-меню (глобальный, в `debug.gd`) открывает эту сцену с выбранной
## мини-игрой, `t`, сидом и зацикливанием; параметры читаются из `Debug.minigame_*`. Под ботом прогоняет план дважды, WIN и LOSE, и проверяет сигналы
## и результаты.

var runner: SprintRunner
var pool: Array[MinigameDef] = []
var tuning: SprintTuning
var catalog: BugCatalog
## Запись игры текущего плана: провалы кладут в неё баги из каталога.
var record: GameRecord
var ids: Array[String] = []

var single := false
var release_queue := true

var _started := 0
var _finished := 0
var _check_phase := 0
## Счёт мини-игр текущего прогона (2026-11-18: исход это счёт, баг по кривой).
var _scores: Array[float] = []


func _ready() -> void:
	Debug.apply_minigame_test_style(self)
	pool = MinigamePool.load_all()
	tuning = MinigamePool.load_tuning()
	catalog = BugCatalog.load_default()
	if AutoTest.enabled:
		MinigameStats.clear()
	for d in pool:
		ids.append(String(d.id))
	runner = SprintRunner.new()
	runner.tuning = tuning
	add_child(runner)
	runner.sprint_started.connect(func(_d: MinigameDef) -> void: _started += 1)
	runner.sprint_started.connect(_check_pause)
	runner.sprint_finished.connect(_on_sprint_finished)
	runner.sprint_scored.connect(func(_d: MinigameDef, sc: float, _ok: bool) -> void: _scores.append(sc))
	Debug.watch("баги", func() -> String: return str(record.bug_ids) if record else "")
	runner.plan_finished.connect(_on_plan_finished)

	Debug.watch("спринт", func() -> String:
		var d := runner.current_def()
		return "%d/%d %s" % [runner.index + 1, runner.plan.size() if runner.plan else 0, d.id if d else ""])

	if AutoTest.enabled:
		# `--cards` оставляет карточки для скриншотов, `--lose` даёт штампы багов.
		var args := AutoTest.parse_args(OS.get_cmdline_user_args())
		# Под автотестом `t` и сид не из сохранённого дебаг-меню (там то, что игралось руками),
		# а `--t=<0..1>` и `--seed=<n>`, по умолчанию 0 и 1: проверка не зависит от плейтеста.
		Debug.minigame_t = float(str(args["t"])) if args.has("t") else 0.0
		Debug.minigame_seed = int(str(args["seed"])) if args.has("seed") else 1
		Debug.skip_cards = not args.has("cards")
		release_queue = args.has("release-queue") or args.has("cards")
		if args.has("lose"):
			AutoTest.bot_mode = AutoTest.BotMode.LOSE
		# `--minigame=<id>` гоняет одну мини-игру ботом вместо плана: WIN, потом LOSE.
		if Debug.skip_cards:
			AutoTest.require("sprint runner checks")
		if args.has("minigame"):
			Debug.minigame_id = str(args["minigame"])
			Debug.minigame_loop = false
			_run_single()
			if args.has("pause"):
				# `--pause` (с `--cards`): через секунду поставить мини-игру на паузу под скриншот.
				AutoTest.bot_mode = AutoTest.BotMode.OFF
				await get_tree().create_timer(1.0 + tuning.intro_seconds).timeout
				if runner._minigame != null:
					runner._minigame.pause()
		else:
			_run_plan()
	elif Debug.minigame_single:
		_run_single()
	else:
		_run_plan()


func _on_sprint_finished(d: MinigameDef, success: bool) -> void:
	_finished += 1
	record.add_sprint(success)
	if not success:
		# Запись пополняется после карточки результата: штамп должен показать новый баг.
		catalog.apply_fail.call_deferred(d, record)


func _run_plan() -> void:
	single = false
	record = GameRecord.create(Game.Genre.PLATFORMER, Game.Tech.BIT8, Debug.minigame_seed, "Тест раннера")
	var rng := RandomNumberGenerator.new()
	rng.seed = Debug.minigame_seed
	var plan := SprintPlanner.release_plan(pool,rng) if release_queue else SprintPlanner.plan(8, Game.Genre.PLATFORMER, Game.Tech.BIT8, pool, tuning, rng)
	if release_queue:
		record.arcade_slot = plan.size()-1
	if AutoTest.enabled:
		AutoTest.note("plan: %s" % [plan.ids()])
	runner.run(plan, Debug.minigame_t, true, Debug.minigame_seed * 1000, "Тест раннера")


func _run_single() -> void:
	single = true
	record = GameRecord.create(Game.Genre.PLATFORMER, Game.Tech.BIT8, Debug.minigame_seed, "Одна мини-игра")
	var def := MinigamePool.find(pool + MinigamePool.load_protos(), StringName(Debug.minigame_id))
	if def == null:
		_run_plan()
		return
	var plan := SprintPlan.new()
	plan.defs = [def]
	var seed_ := Debug.minigame_seed * 1000 + (randi_range(0, 999) if Debug.minigame_loop else 0)
	runner.run(plan, Debug.minigame_t, false, seed_, "Одна мини-игра")


func _on_plan_finished(results: Array[bool]) -> void:
	if AutoTest.enabled and single and not Debug.skip_cards and not Engine.get_write_movie_path().is_empty():
		AutoTest.frames_left = 1
	elif AutoTest.enabled and Debug.skip_cards:
		_check(results)
	elif single and Debug.minigame_loop:
		_run_single()


func _expect(ok: bool, what: String) -> void:
	if not ok:
		AutoTest.fail("sprint runner: " + what)


func _check(results: Array[bool]) -> void:
	var n := 1 if single else (7 if release_queue else 8)
	var what := Debug.minigame_id if single else "план"
	match _check_phase:
		0:
			_expect(results.size() == n, "%s WIN: %d результатов, не %d" % [what, results.size(), n])
			_expect(not results.has(false), "%s WIN: есть провал %s" % [what, results])
			_expect(_started == n and _finished == n, "WIN: сигналов %d/%d" % [_started, _finished])
			_expect(_scores.size() == n and _scores.min() >= tuning.clean_score, "%s WIN: счёт %s ниже чистого %.2f" % [what, _scores, tuning.clean_score])
			AutoTest.note("%s WIN: счёт %s" % [what, _scores])
			_scores.clear()
			_check_phase = 1
			AutoTest.bot_mode = AutoTest.BotMode.LOSE
			if single:
				_run_single()
			else:
				_run_plan()
		1:
			_expect(results.size() == n, "%s LOSE: %d результатов, не %d" % [what, results.size(), n])
			_expect((results.count(true) == 1 and results[-1]) if record.arcade_slot >= 0 else not results.has(true), "%s LOSE: есть успех %s" % [what, results])
			_expect(_started == 2 * n and _finished == 2 * n, "LOSE: сигналов %d/%d" % [_started, _finished])
			_expect(_scores.size() == n and _scores.max() <= tuning.bug_score, "%s LOSE: счёт %s выше верного бага %.2f" % [what, _scores, tuning.bug_score])
			AutoTest.note("%s LOSE: счёт %s" % [what, _scores])
			# Журнал статистики: по строке на каждую сыгранную мини-игру, WIN без бага, LOSE с багом.
			var stats := MinigameStats.rows()
			_expect(stats.size() == 2 * n, "статистика: строк %d, не %d" % [stats.size(), 2 * n])
			if stats.size() == 2 * n:
				var first: Dictionary = stats[0]
				var last: Dictionary = stats[2 * n - 1]
				_expect(not first["bug"] and bool(last["bug"]) == (record.arcade_slot < 0) and float(last["score"]) <= tuning.bug_score
						and String(last["minigame"]) != "" and float(last["time_spent"]) > 0.0
						and int(last["sprints"]) == n, "статистика: %s … %s" % [first, last])
			if not single and not release_queue:
				# План из 8 провалов платформера × 8-bit даёт ровно восемь багов: по одному на пять
				# аспектов, второй баг графики за её второй спринт (#38), баг жанра и баг
				# технологии 8-bit (#37).
				var want: Array[StringName] = [&"frame_drops", &"audio_stutter", &"sticky_input", &"pink_placeholders", &"unreachable_coins", &"wild_physics", &"sprite_flicker", &"alien_palette"]
				for id in want:
					_expect(record.has_bug(id), "LOSE: в записи нет бага %s: %s" % [id, record.bug_ids])
				_expect(record.bug_ids.size() == want.size(), "LOSE: багов %d, не %d: %s" % [record.bug_ids.size(), want.size(), record.bug_ids])
				_expect(is_equal_approx(record.quality(), 0.0), "LOSE: качество %.2f, не 0" % record.quality())
			_check_phase = 2
			AutoTest.bot_mode = AutoTest.BotMode.WIN
			AutoTest.fulfill("sprint runner checks")
			AutoTest.note("sprint runner checks done: %s, %d sprints, frames_left=%d, fps=%d" % [what, 2 * n, AutoTest.frames_left, Engine.get_frames_per_second()])


## Пауза мини-игры (#42): таймер стоит, ввод выключен, после продолжения идёт дальше.
## Под ботом бот паузу не ставит, тест зовёт `pause()` сам на первом спринте одной мини-игры.
func _check_pause(_d: MinigameDef) -> void:
	if not AutoTest.enabled or not single or _check_phase != 0:
		return
	for i in 20:
		await get_tree().process_frame
	var m := runner._minigame
	if m == null or not m.running:
		return
	m.pause()
	var left := m.time_left
	for i in 10:
		await get_tree().process_frame
	_expect(m.paused and not m.running and is_equal_approx(m.time_left, left) and not m.is_processing_unhandled_input(),
			"пауза: таймер %.2f → %.2f, running %s" % [left, m.time_left, m.running])
	m.resume()
	await get_tree().process_frame
	await get_tree().process_frame
	_expect(not m.paused and m.running and m.time_left < left, "продолжение после паузы")
