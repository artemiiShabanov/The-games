extends "res://scripts/minigames/puzzle_trial.gd"

const A := Vector2i(1,1)
const B := Vector2i(3,3)
const TRACE := [Vector2i(1,1),Vector2i(1,0),Vector2i(1,2),Vector2i(0,2),Vector2i(2,2),Vector2i(2,3),Vector2i(2,3),Vector2i(3,3)]
var history: Array[int] = []
var board_turns := 0
var motion := 1.0


func _deal() -> void:
	choices = 4
	board_turns = rng.randi_range(0,3)


func _turn(p: Vector2i) -> Vector2i:
	for i in board_turns:
		p = Vector2i(4-p.y,p.x)
	return p


func _fold(p: Vector2i,edge: int) -> Vector2i:
	match edge:
		0: p.y = 2-p.y if p.y < 1 else p.y
		1: p.x = 6-p.x if p.x > 3 else p.x
		2: p.y = 6-p.y if p.y > 3 else p.y
		3: p.x = 2-p.x if p.x < 1 else p.x
	return p


func _point(p: Vector2i) -> Vector2:
	var here := _turn(p)
	for i in history.size():
		var end := _fold(here,history[i])
		if i == history.size()-1:
			return Vector2(here).lerp(Vector2(end),motion)
		here = end
	return Vector2(here)


func _connected() -> bool:
	var reached := [_turn(A)]
	for pass_index in 4:
		for i in range(0,TRACE.size(),2):
			var a := Vector2i(_point(TRACE[i]))
			var b := Vector2i(_point(TRACE[i+1]))
			if a in reached and b not in reached:
				reached.append(b)
			elif b in reached and a not in reached:
				reached.append(a)
	return _turn(B) in reached


func _act(direction: int) -> void:
	if direction < 0:
		if not history.is_empty():
			history.pop_back()
			motion = 1
			click_sound.play()
		return
	if history.size() >= 2 or selection in history or motion < 1:
		reject = 0.3
		return
	history.append(selection)
	motion = 0
	click_sound.play()


func _on_tick(delta: float) -> void:
	motion = move_toward(motion,1,delta*2.7)
	if not solved and history.size() == 2 and motion == 1 and _connected():
		_win()
	super(delta)


func _bot_move() -> void:
	selection = board_turns if history.is_empty() else (3+board_turns)%4
	_act(1)


func _draw() -> void:
	if choices == 0:
		return
	var cell := minf(size.y*0.16,size.x*0.12)
	var origin := size/2-Vector2.ONE*2*cell
	for y in 4:
		for x in 4:
			var poly := PackedVector2Array()
			for offset: Vector2i in [Vector2i.ZERO,Vector2i.RIGHT,Vector2i.ONE,Vector2i.DOWN]:
				poly.append(origin+_point(Vector2i(x,y)+offset)*cell)
			if absf((poly[1]-poly[0]).cross(poly[3]-poly[0])) > 1:
				draw_colored_polygon(poly,Color(Style.accent(1),0.18))
				poly.append(poly[0])
				draw_polyline(poly,Color(Style.INK,0.35),1.5,true)
	var starts := [Vector2(0,1),Vector2(3,0),Vector2(0,3),Vector2(1,0)]
	var ends := [Vector2(4,1),Vector2(3,4),Vector2(4,3),Vector2(1,4)]
	draw_dashed_line(origin+starts[selection]*cell,origin+ends[selection]*cell,Style.DANGER if reject>0 else Style.INK_2,3,10)
	for i in range(0,TRACE.size(),2):
		var a := origin+_point(TRACE[i])*cell
		var b := origin+_point(TRACE[i+1])*cell
		var ink := Style.SUCCESS if solved else Style.INK
		draw_line(a,b,ink,8,true)
		draw_circle(a,6,ink)
		draw_circle(b,6,ink)
		if solved:
			draw_circle(a.lerp(b,fmod(reveal*1.6,1)),7,Style.accent(1))
	if not solved and motion == 1 and history.size() < 2 and selection not in history:
		for i in range(0,TRACE.size(),2):
			var a := Vector2i(_point(TRACE[i]))
			var b := Vector2i(_point(TRACE[i+1]))
			var fa := _fold(a,selection)
			var fb := _fold(b,selection)
			if a != fa or b != fb:
				draw_dashed_line(origin+Vector2(fa)*cell,origin+Vector2(fb)*cell,Color(Style.INK,0.5),3,8)
	for contact: Vector2i in [A,B]:
		draw_arc(origin+Vector2(_turn(contact))*cell,13,0,TAU,32,Style.INK,3,true)
	_label(Vector2(24,size.y-28),tr("← → сгиб     Пробел сложить     ↓ развернуть")+"     %d / 2" % history.size(),Style.INK_2)
