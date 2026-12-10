extends Control

func _ready() -> void:
	if AutoTest.enabled:
		Profile.use_test_file()
	var screen := RecordArcade.new()
	add_child(screen)
	screen.closed.connect(func() -> void: get_tree().change_scene_to_file("res://scenes/main_menu.tscn"))
	if AutoTest.enabled:
		AutoTest.require("record arcade")
		_check.call_deferred(screen)


func _check(screen: RecordArcade) -> void:
	var ids := {}
	for def in screen.games:
		ids[def.id] = true
	if ids.size() != 15:
		AutoTest.fail("record arcade: неверный состав")
	for i in screen.games.size():
		screen._choose(i)
		screen._start_round()
		await get_tree().process_frame
		var game := screen._game
		if game.def != screen.games[i] or not game.running:
			AutoTest.fail("record arcade: запуск " + str(i))
		game.finish_score(0.75)
		await get_tree().process_frame
		if screen.total != 750 or screen.round_number != 2:
			AutoTest.fail("record arcade: порог следующего раунда")
		screen._start_round()
		await get_tree().process_frame
		screen._game.finish_score(0.4)
		await get_tree().process_frame
		if screen.total != 1150 or screen.round_number != 2:
			AutoTest.fail("record arcade: конец серии")
		screen._choose(i)
		screen._start_round()
		await get_tree().process_frame
		screen._game.menu_requested.emit()
		await get_tree().process_frame
		if not screen._catalog or Profile.load_saved().arcade_bests.get(screen.games[i].id) != 1150:
			AutoTest.fail("record arcade: сохранение или выход")
	AutoTest.fulfill("record arcade")
