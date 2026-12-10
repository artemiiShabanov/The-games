extends "res://scripts/minigames/charge_trial.gd"

const RADIUS := 0.018
const COUNT := 3
const FRICTION := 1.0
var positions: Array[float] = []
var speeds: Array[float] = []
var starts: Array[float] = []
var shots := 0
var moving := false
var rest := 0.0
var high_zone: float


func _on_start() -> void:
	super()
	high_zone = def.param(&"zone",t,0.16)
	for i in COUNT:
		starts.append(0.29-i*0.095+rng.randf_range(-0.02,0.02))
		positions.append(starts[i])
		speeds.append(0)
	queue_redraw()


func _can_charge() -> bool:
	return not moving and shots < COUNT and time_left > 0


func _launch() -> void:
	speeds[shots] = sqrt(2*FRICTION*1.16*power)
	shots += 1
	moving = true
	rest = 0


func _on_tick(delta: float) -> void:
	super(delta)
	if moving:
		var steps := maxi(1,ceili(delta*120))
		for step in steps:
			_slide(delta/steps)
		moving = speeds.max() > 0
	else:
		rest += delta
		if shots == COUNT and rest >= 0.9:
			finish_score(_score())


func _slide(dt: float) -> void:
	for i in shots:
		var v := speeds[i]
		var end := maxf(0,v-FRICTION*dt)
		positions[i] += (v+end)*0.5*minf(dt,v/FRICTION)
		speeds[i] = end
		if positions[i] > 1:
			speeds[i] = 0
	# All shots travel toward the far edge. Resolve contacts from the newest
	# puck forward so an impulse can pass through several touching pucks.
	for i in range(shots-1,-1,-1):
		for j in range(i-1,-1,-1):
			if positions[j] > 1 or positions[i] > 1 or speeds[i] <= speeds[j]:
				continue
			if positions[j]-positions[i] >= 0 and positions[j]-positions[i] < 2*RADIUS:
				positions[i] = positions[j]-2*RADIUS
				var previous := speeds[j]
				speeds[j] = speeds[i]
				speeds[i] = previous
				contact_sound.play()


func _countdown_active() -> bool:
	return not (time_left <= 0 and moving)


func _value(x: float) -> int:
	if x > 1 or x < 0.50:
		return 0
	if x >= 1-high_zone:
		return 3
	return 2 if x >= 0.69 else 1


func _points() -> int:
	var total := 0
	for i in shots:
		total += _value(positions[i])
	return total


func _score() -> float:
	var points := _points()
	mistakes = COUNT - shots
	for i in shots:
		if _value(positions[i]) == 0:
			mistakes += 1
	var remaining := 1.0 - float(points) / (3 * COUNT)
	return 1.0 - remaining * remaining


func summary() -> String:
	return "бросков %d из %d, очков %d из %d" % [shots, COUNT, _points(), 3 * COUNT]  # i18n: skip


func _bot_step(delta: float) -> bool:
	if not _can_charge():
		return false
	# First leave a puck in range of a nudge. The next shot transfers its
	# remaining speed into that puck and takes its place just behind it.
	var targets := [0.953, 0.946, 0.875]
	var end: float = targets[shots]
	var desired := (end-starts[shots])/1.16 if AutoTest.bot_mode == AutoTest.BotMode.WIN else 0.99
	if not charging and rest >= 0.35:
		_start_charge()
	elif charging and power + delta*charge_rate*0.5 >= desired:
		_release_charge()
	return false


func _draw() -> void:
	if positions.is_empty():
		return
	var board := Rect2(size.x*0.09,size.y*0.36,size.x*0.82,size.y*0.28)
	if stage:
		stage.begin_frame()
		stage.plate(board,Style.SURFACE_2,20,-40)
	else:
		draw_rect(board,Style.SURFACE_2)
	var y := board.get_center().y
	var bands := [0.50,0.69,1-high_zone,1.0]
	for i in 3:
		var left := board.position.x+board.size.x*float(bands[i])
		var width := board.size.x*(float(bands[i+1])-float(bands[i]))
		var rect := Rect2(left,board.position.y,width,board.size.y)
		var ink := Style.accent(1).lerp(Style.BG,0.83-i*0.12)
		if stage:
			stage.plate(rect,ink,0,-38)
		else:
			draw_rect(rect,ink)
		draw_line(rect.position,Vector2(left,rect.end.y),Style.INK_2,2)
		draw_string(Style.mono_font(),Vector2(left,board.end.y+42),str(i+1),HORIZONTAL_ALIGNMENT_CENTER,width,24,Style.INK)
	draw_line(Vector2(board.end.x,board.position.y),board.end,Style.DANGER,4)
	var r := board.size.x*RADIUS
	for i in mini(shots+1,COUNT):
		if positions[i] > 1 or (i == shots and moving):
			continue
		var at := Vector2(board.position.x+positions[i]*board.size.x,y)
		var ink := Style.INK if i == shots else Style.accent(i%2)
		var outline := PackedVector2Array()
		for j in 24:
			outline.append(at+Vector2.from_angle(TAU*j/24)*r)
		if stage:
			stage.prism(outline,ink,9,10)
		else:
			draw_circle(at,r,ink)
		draw_arc(at,r*0.58,0,TAU,24,Style.BG,2,true)
		if i == shots:
			var pull := power if charging else 0.0
			draw_line(at-Vector2.RIGHT*(r+8),at-Vector2.RIGHT*(r+12+pull*68),Style.INK,5,true)
	if stage:
		stage.end_frame()
	var gauge := Rect2(board.position.x,board.position.y-54,board.size.x*0.32,12)
	draw_rect(gauge,Style.INK_3,false,2)
	draw_rect(Rect2(gauge.position,Vector2(gauge.size.x*(power if charging else 0.0),gauge.size.y)),Style.INK)
	draw_string(Style.mono_font(),Vector2(board.position.x,board.end.y+42),"%d / %d" % [mini(shots+1,COUNT),COUNT],HORIZONTAL_ALIGNMENT_LEFT,-1,24,Style.INK)
	draw_string(Style.mono_font(),Vector2(board.end.x-100,board.position.y-32),"%d / 9" % _points(),HORIZONTAL_ALIGNMENT_RIGHT,100,24,Style.INK)
