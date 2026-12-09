extends "res://scripts/minigames/puzzle_trial.gd"

const N := 4
var suspects: Array[Vector2i] = []
var remaining: Array[Vector2i] = []
var beams: Array[Array] = []
var defect := Vector2i.ZERO
var shots: Array[int] = []
var results: Array[bool] = []
var failed := false


func _deal() -> void:
	beams.clear()
	for i in N:
		beams.append([Vector2i(0,i),Vector2i.RIGHT,N])
		beams.append([Vector2i(i,0),Vector2i.DOWN,N])
	for slope in [-1,1]:
		for intercept in range(-N,N*2):
			var cells: Array[Vector2i] = []
			for x in N:
				var y := int(slope)*x+intercept
				if y >= 0 and y < N:
					cells.append(Vector2i(x,y))
			if cells.size() > 1:
				beams.append([cells[0],Vector2i(1,slope),cells.size()])
	# The first two share a row; the other two share a column.
	# Each pair can be distinguished by one more scan.
	suspects.assign([Vector2i(0,0),Vector2i(1,0),Vector2i(2,1),Vector2i(2,3)])
	var turns := rng.randi_range(0,3)
	for i in suspects.size():
		var p := suspects[i]
		for turn in turns:
			p = Vector2i(3-p.y,p.x)
		suspects[i] = p
	remaining.assign(suspects)
	defect = suspects[rng.randi_range(0,3)]
	shots.clear()
	results.clear()
	failed = false
	choices = beams.size()
	selection = 0


func _crosses(index: int,cell: Vector2i) -> bool:
	var beam := beams[index]
	for i in int(beam[2]):
		if cell == beam[0]+beam[1]*i:
			return true
	return false


func _act(direction: int) -> void:
	if failed:
		_deal()
		return
	if direction < 0:
		selection = posmod(selection-1,choices)
		return
	if selection in shots:
		reject = 0.3
		return
	var echo := _crosses(selection,defect)
	shots.append(selection)
	results.append(echo)
	for i in range(remaining.size()-1,-1,-1):
		if _crosses(selection,remaining[i]) != echo:
			remaining.remove_at(i)
	confirm_sound.play()
	if remaining.size() == 1:
		_win()
	elif shots.size() == 2:
		failed = true


func _bot_move() -> void:
	var best := -1
	for i in choices:
		var count := 0
		for p in remaining:
			count += int(_crosses(i,p))
		var split := mini(count,remaining.size()-count)
		if split > best:
			best = split
			selection = i
	_act(1)


func _draw() -> void:
	if choices == 0:
		return
	var cell := minf(size.y*0.145,size.x*0.108)
	var origin := size/2-Vector2.ONE*cell*1.5
	if stage:
		stage.begin_frame()
	for y in N:
		for x in N:
			var p := Vector2i(x,y)
			var at := origin+Vector2(p)*cell
			var ink := Style.SURFACE_2
			if p in remaining:
				ink = Style.SUCCESS if solved else Style.accent(1)
			var rect := Rect2(at-Vector2.ONE*cell*0.42,Vector2.ONE*cell*0.84)
			_plate(rect,ink,9,0)
			if p in remaining:
				draw_arc(at,cell*0.20,0,TAU,32,Style.BG,4,true)
			elif p in suspects:
				draw_line(at-Vector2.ONE*10,at+Vector2.ONE*10,Style.INK_3,3)
				draw_line(at+Vector2(10,-10),at+Vector2(-10,10),Style.INK_3,3)
	if stage:
		stage.end_frame()
	for i in shots.size()+1:
		var preview := i == shots.size()
		if preview and (solved or failed):
			break
		var beam := beams[selection if preview else shots[i]]
		var dir := Vector2(beam[1])
		var start := origin+Vector2(beam[0])*cell
		var end := start+dir*(int(beam[2])-1)*cell
		var ink := Style.INK if preview else (Style.SUCCESS if results[i] else Style.DANGER)
		draw_dashed_line(start-dir*cell*0.4,end+dir*cell*0.4,ink,3,10)
		if not preview:
			_label(start-dir*cell*0.55,"+" if results[i] else "−",ink)
	var hint := tr("← → луч     Пробел снимок")
	if failed:
		hint = tr("Осталось несколько ячеек. Пробел — новая попытка")
	_label(Vector2(24,size.y-28),hint+"     %d / 2" % shots.size(),Style.INK_2)
