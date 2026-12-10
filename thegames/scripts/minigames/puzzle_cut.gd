extends "res://scripts/minigames/puzzle_trial.gd"

const Silhouettes := preload("res://scripts/minigames/cut_silhouettes.gd")
const ROUNDS := 3
const EPS := 0.0001
var outline := PackedVector2Array()
var lengths := PackedFloat64Array()
var pool: Array = []
var form := ""
var perimeter := 0.0
var cursor := 0.0
var first := -1.0
var marker_dir := Vector2.RIGHT
var pieces: Array[PackedVector2Array] = []
var left_share := 0.5
var weighing := -1.0
var grades: Array[float] = []
var invalid_cuts := 0
var speed: float
var verdict_time: float
var bot_marks := PackedFloat32Array()


func _deal() -> void:
	speed = def.param(&"cursor_speed",t,1.3)
	verdict_time = def.param(&"weigh_time",t,2.9)
	if pool.is_empty():
		pool = Silhouettes.FORMS.keys()
	form = pool.pop_at(rng.randi_range(0,pool.size()-1))
	outline = Silhouettes.make(form,rng)
	var bounds := _bounds(outline)
	for i in outline.size():
		outline[i] = (outline[i]-bounds.get_center()) / maxf(bounds.size.x,bounds.size.y)
	lengths.clear()
	perimeter = 0
	for i in outline.size():
		lengths.append(perimeter)
		perimeter += outline[i].distance_to(outline[(i+1)%outline.size()])
	cursor = rng.randf()*perimeter
	first = -1
	marker_dir = _tangent(_edge(cursor))
	pieces.clear()
	bot_marks.clear()
	bot_pause = 0
	weighing = -1


func _bounds(poly: PackedVector2Array) -> Rect2:
	var bounds := Rect2(poly[0],Vector2.ZERO)
	for p in poly:
		bounds = bounds.expand(p)
	return bounds


func _edge(distance: float) -> int:
	for i in range(1,lengths.size()):
		if distance < lengths[i]:
			return i-1
	return lengths.size()-1


func _point(distance: float) -> Vector2:
	var i := _edge(distance)
	return outline[i].move_toward(outline[(i+1)%outline.size()],distance-lengths[i])


func _area(poly: PackedVector2Array) -> float:
	var twice := 0.0
	for i in poly.size():
		twice += poly[i].cross(poly[(i+1)%poly.size()])
	return absf(twice)*0.5


func _arc(a: float,b: float) -> PackedVector2Array:
	var path := PackedVector2Array([_point(a)])
	var distance := fposmod(b-a,perimeter)
	var i := (_edge(a)+1)%outline.size()
	for n in outline.size():
		var along := fposmod(lengths[i]-a,perimeter)
		if along >= distance-EPS:
			break
		if along > EPS:
			path.append(outline[i])
		i = (i+1)%outline.size()
	path.append(_point(b))
	return path


func _split(a: float,b: float) -> Array[PackedVector2Array]:
	var result: Array[PackedVector2Array] = []
	var start := _point(a)
	var end := _point(b)
	if start.distance_to(end) < EPS or _edge(a) == _edge(b):
		return result
	if not Geometry2D.is_point_in_polygon((start+end)/2,outline):
		return result
	for i in outline.size():
		var p := outline[i]
		var q := outline[(i+1)%outline.size()]
		# A chord touching another vertex or running along a side is ambiguous.
		if p.distance_to(start)>EPS and p.distance_to(end)>EPS and Geometry2D.get_closest_point_to_segment(p,start,end).distance_to(p)<EPS:
			return result
		var cross_at = Geometry2D.segment_intersects_segment(start,end,p,q)
		if cross_at != null and start.distance_to(cross_at)>EPS and end.distance_to(cross_at)>EPS:
			return result
	for pair: Vector2 in [Vector2(a,b),Vector2(b,a)]:
		var part := _arc(pair.x,pair.y)
		if part.size()<3 or _area(part)<EPS or Geometry2D.triangulate_polygon(part).is_empty():
			return []
		result.append(part)
	return result


func _unhandled_input(event: InputEvent) -> void:
	if not running or paused or weighing >= 0 or event.is_echo():
		return
	if GameInput.is_a(event):
		_act(1)
	elif GameInput.is_b(event):
		_act(-1)
	else:
		return
	get_viewport().set_input_as_handled()


func _act(direction: int) -> void:
	if weighing >= 0:
		return
	if direction < 0:
		first = -1
	elif first < 0:
		first = cursor
		click_sound.play()
	else:
		var parts := _split(first,cursor)
		if parts.is_empty():
			invalid_cuts += 1
			reject = 0.35
			return
		if _bounds(parts[0]).get_center().x > _bounds(parts[1]).get_center().x:
			parts.reverse()
		pieces = parts
		left_share = _area(parts[0])/(_area(parts[0])+_area(parts[1]))
		grades.append(clampf(1-2*absf(left_share-0.5),0,1))
		weighing = 0
		click_sound.play()
	queue_redraw()


func _countdown_active() -> bool:
	return weighing < 0


func summary() -> String:
	var percentages: PackedStringArray = []
	for grade in grades:
		percentages.append(str(roundi(50.0 * grade)))
	return "малые доли, %%: %s; неверных разрезов %d" % [", ".join(percentages), invalid_cuts]  # i18n: skip


func _score() -> float:
	mistakes = invalid_cuts
	var total := 0.0
	for grade in grades:
		total += grade
	return total/ROUNDS


func _on_tick(delta: float) -> void:
	reject = maxf(0,reject-delta)
	if weighing >= 0:
		var before := weighing
		weighing += delta
		if before < 0.98 and weighing >= 0.98:
			confirm_sound.play()
		if weighing >= verdict_time:
			if grades.size() == ROUNDS:
				finish_score(_score())
			else:
				_deal()
	else:
		var motion := Input.get_vector(GameInput.LEFT,GameInput.RIGHT,GameInput.UP,GameInput.DOWN)
		if motion != Vector2.ZERO:
			_slide(motion.normalized(),delta*speed*motion.length())
	queue_redraw()


func _tangent(edge: int) -> Vector2:
	return outline[edge].direction_to(outline[(edge+1)%outline.size()])


# At a vertex only follow an outgoing edge that advances in screen space.
# A held arrow stops at a local extremum instead of wrapping around the tip.
func _slide(direction: Vector2, distance: float) -> void:
	for step in outline.size()+1:
		if distance <= 0:
			break
		var forward := _edge(cursor)
		var backward := forward
		if cursor == lengths[forward]:
			backward = posmod(forward-1,outline.size())
		var along := _tangent(forward)
		var against := -_tangent(backward)
		var sign_ := 1 if along.dot(direction) >= against.dot(direction) else -1
		var tangent := along if sign_ == 1 else against
		if tangent.dot(direction) <= 0.00001:
			break
		marker_dir = tangent
		var end_index := (forward+1)%outline.size() if sign_ == 1 else backward
		var dest := lengths[end_index]
		var available := fposmod((dest-cursor)*sign_,perimeter)
		if distance < available:
			cursor = fposmod(cursor+sign_*distance,perimeter)
			break
		cursor = dest
		distance -= available


func _bot_step(delta: float) -> bool:
	if AutoTest.bot_mode != AutoTest.BotMode.WIN or weighing >= 0:
		return false
	if bot_marks.is_empty():
		bot_marks = _bot_cut()
	if bot_marks.size() != 2:
		return false
	var dest := bot_marks[0 if first < 0 else 1]
	var arc := wrapf(dest-cursor,-perimeter/2,perimeter/2)
	if absf(arc) > speed*delta:
		cursor = fposmod(cursor+signf(arc)*speed*delta,perimeter)
		marker_dir = _tangent(_edge(cursor))*signf(arc)
	else:
		cursor = dest
		bot_pause += delta
		if bot_pause >= 0.4:
			_act(1)
			bot_pause = 0
	return false


func _bot_cut() -> PackedFloat32Array:
	# Try different boundary origins: a near-half-area chord can cross the
	# opening of a hooked object. Only accept a chord legal for the player.
	var total := _area(outline)
	var desired := 0.47 if grades.is_empty() else 0.5
	for index in 48:
		var a := perimeter*fposmod(0.017+index*0.381966,1)
		var lo := 0.0
		var hi := perimeter
		for i in 15:
			var span := (lo+hi)*0.5
			var b := fposmod(a+span,perimeter)
			if _area(_arc(a,b)) < total*desired:
				lo = span
			else:
				hi = span
		var b := fposmod(a+(lo+hi)*0.5,perimeter)
		if _split(a,b).size() == 2:
			return PackedFloat32Array([a,b])
	return PackedFloat32Array()


func _shape(poly: PackedVector2Array,ink: Color,unit: float) -> void:
	if stage:
		stage.prism(poly,ink,unit*0.015,0)
	else:
		draw_colored_polygon(poly,ink)


func _draw() -> void:
	if outline.is_empty():
		return
	var unit := minf(size.x*0.57,size.y*0.74)
	var center := Vector2(size.x*0.5,size.y*0.44)
	if stage:
		stage.begin_frame()
	if weighing < 0:
		var poly := Transform2D(0,Vector2.ONE*unit,0,center)*outline
		_shape(poly,Style.accent(1).lerp(Style.BG,0.22),unit)
		var pos := center+_point(cursor)*unit
		var dir := marker_dir
		if first >= 0:
			var start := center+_point(first)*unit
			var ink := Style.INK if not _split(first,cursor).is_empty() else Style.DANGER
			draw_dashed_line(start,pos,ink,3,10)
			draw_circle(start,7,Style.INK)
		draw_circle(pos,8,Style.DANGER if reject>0 else Style.INK)
		var tip := pos+dir*27
		draw_line(pos,tip,Style.INK,3,true)
		draw_polyline(PackedVector2Array([tip-dir*10+dir.orthogonal()*6,tip,tip-dir*10-dir.orthogonal()*6]),Style.INK,3,true)
	else:
		_draw_balance(center,unit)
	if stage:
		stage.end_frame()
	var round_number := grades.size() + int(weighing < 0)
	_label(Vector2(24,78),"%d / %d" % [round_number,ROUNDS],Style.INK_2)
	if weighing < 0:
		_label(Vector2(24,size.y-28),tr("Стрелки — вдоль края     Пробел отметить     Ctrl отменить"),Style.INK_2)


func _draw_balance(center: Vector2,unit: float) -> void:
	var land := clampf((weighing-0.55)/0.43,0,1)
	var after := maxf(0,weighing-0.98)
	var tilt := (0.5-left_share)*0.54*(1-exp(-after*3.2)*cos(after*9))
	tilt += 0.055*exp(-after*3.5)*sin(after*12)
	var pivot := Vector2(size.x*0.5,size.y*0.82)
	var arm := minf(size.x*0.265,unit*0.69)
	var beam := Vector2.RIGHT.rotated(tilt)*arm
	var pan_half := arm*0.74
	var max_bounds := Vector2.ZERO
	for part in pieces:
		max_bounds = max_bounds.max(_bounds(part).size)
	var fit := minf(unit*0.82,minf(pan_half*1.72/max_bounds.x,size.y*0.37/max_bounds.y))
	var tripod := PackedVector2Array([pivot,pivot+Vector2(-24,42),pivot+Vector2(24,42)])
	draw_colored_polygon(tripod,Style.INK_2)
	draw_line(pivot-beam,pivot+beam,Style.INK,6,true)
	for i in 2:
		var side := 2*i-1
		var hinge := pivot+beam*side
		var pan := hinge+Vector2.UP*size.y*0.105
		draw_line(hinge,pan,Style.INK_2,5)
		draw_line(pan-Vector2.RIGHT*pan_half,pan+Vector2.RIGHT*pan_half,Style.INK,5)
		var part := pieces[i]
		var bounds := _bounds(part)
		var lift := smoothstep(0,0.55,weighing)
		var scale_px := lerpf(unit,fit,lift)
		var contact := Vector2(bounds.get_center().x,bounds.end.y)
		var seat := pan-Vector2.DOWN*2
		var above := seat-Vector2.DOWN*size.y*0.11
		var where := (center+contact*unit).lerp(above,lift).lerp(seat,land*land)
		var transformed := Transform2D(0,Vector2.ONE*scale_px,0,where-contact*scale_px)*part
		_shape(transformed,Style.accent(i).lerp(Style.BG,0.15),unit)
		if after > 0.75:
			var percent := roundi(left_share*100)
			_label(pan+Vector2(-32,36),"%d %%" % (percent if i==0 else 100-percent),Style.INK)
