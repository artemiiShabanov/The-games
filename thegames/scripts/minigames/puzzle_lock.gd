extends "res://scripts/minigames/puzzle_trial.gd"

# Each part rides its own captive slide. The key can travel out of the right-hand slot.
const HOMES := [Vector2i(0,2),Vector2i(3,2),Vector2i(2,4),Vector2i(0,4)]
const SIZES := [Vector2i(2,1),Vector2i(1,2),Vector2i(2,1),Vector2i(2,1)]
const AXES := [Vector2i.RIGHT,Vector2i.DOWN,Vector2i.LEFT,Vector2i.UP]
const STOPS := [5,1,1,1]
var offsets := [0,0,0,0]
var shown := [0.0,0.0,0.0,0.0]
var mirror := false


func _deal() -> void:
	choices = 4
	mirror = rng.randi_range(0,1) == 1


func _act(direction: int) -> void:
	var next := int(offsets[selection])+direction
	if next < 0 or next > int(STOPS[selection]):
		reject = 0.22
		return
	var box := Rect2i(HOMES[selection]+AXES[selection]*next,SIZES[selection])
	for i in 4:
		if i != selection and box.intersects(Rect2i(HOMES[i]+AXES[i]*offsets[i],SIZES[i])):
			reject = 0.22
			return
	offsets[selection] = next
	click_sound.play()
	if offsets[0] == STOPS[0]:
		_win()


func _bot_move() -> void:
	for i in [3,2,1,0]:
		if offsets[i] < STOPS[i]:
			selection = i
			_act(1)
			return


func _on_tick(delta: float) -> void:
	for i in 4:
		shown[i] = move_toward(shown[i],float(offsets[i]),delta*6)
	super(delta)


func _draw() -> void:
	if choices == 0:
		return
	if stage:
		stage.begin_frame()
	var cell := minf(size.y*0.135,size.x*0.105)
	var origin := size/2-Vector2(2.8,2.52)*cell
	var table := Rect2(origin-Vector2.ONE*9,Vector2.ONE*(5*cell+18))
	_plate(table,Style.SURFACE_2,20,-45)
	for i in 6:
		draw_line(origin+Vector2(i,0)*cell,origin+Vector2(i,5)*cell,Color(Style.INK,0.14),1)
		draw_line(origin+Vector2(0,i)*cell,origin+Vector2(5,i)*cell,Color(Style.INK,0.14),1)
	_label(origin+Vector2(5.1,2.6)*cell,"→",Style.INK,36)
	for i in 4:
		var pos := Vector2(HOMES[i])+Vector2(AXES[i])*float(shown[i])
		var dims := Vector2(SIZES[i])
		if mirror:
			pos.y = 5-pos.y-dims.y
		var rect := Rect2(origin+pos*cell,dims*cell).grow(-5)
		var ink := Color("#e6b24e") if i == 0 else Style.accent(1).lerp(Style.BG,0.35+i*0.09)
		_plate(rect,ink,14,i)
		if selection == i:
			draw_rect(rect,Style.DANGER if reject > 0 else Style.INK,false,4)
		var dir := Vector2(AXES[i])
		if mirror:
			dir.y = -dir.y
		var center := rect.get_center()
		draw_line(center-dir*19,center+dir*19,Style.BG,4,true)
		draw_polyline(PackedVector2Array([center+dir*7-dir.orthogonal()*9,center+dir*19,center+dir*7+dir.orthogonal()*9]),Style.BG,4,true)
	if stage:
		stage.end_frame()
	_label(Vector2(24,size.y-28),tr("← → деталь     ↑ по стрелке     ↓ обратно"),Style.INK_2)
