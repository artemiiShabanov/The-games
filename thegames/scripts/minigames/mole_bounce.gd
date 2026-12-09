extends Minigame
## One hammer stroke starts a spark. Each standing tile redirects it once.

const Depth := preload("res://scripts/minigames/arcade_depth.gd")
const DIRECTIONS: Array[Vector2] = [Vector2.UP, Vector2.RIGHT, Vector2.DOWN, Vector2.LEFT]
const KEYS: Array[StringName] = [GameInput.UP, GameInput.RIGHT, GameInput.DOWN, GameInput.LEFT]

var links: Array[int] = [-1,-1,-1,-1]
var standing: Array[bool] = [false,false,false,false]
var rounds := 0
var goal: int
var gap: float
var hop: float
var points := 0
var streak := 0
var wait := 0.0
var source := -1
var target := -1
var flight := 0.0
var last_hit := -1
var last_award := 0
var since_hit := 1.0
var ready_time := 0.0
var stage: Depth
var chime: AudioStreamPlayer


func _on_start() -> void:
	goal = roundi(def.param(&"boards",t,5))
	hop = def.param(&"hop",t,0.22)
	gap = def.param(&"gap",t,0.36)
	if Style.terminal():
		stage = Depth.new()
		stage.setup(self)
	chime = MiniSfx.hit(392.0)
	add_child(chime)
	_deal()


func _deal() -> void:
	var order: Array[int] = [0,1,2,3]
	for i in range(3,0,-1):
		var j := rng.randi_range(0,i)
		var swap := order[i]
		order[i] = order[j]
		order[j] = swap
	for i in 4:
		standing[order[i]] = i < 3
		links[order[i]] = order[(i+1)%4]
	ready_time = 0.0
	streak = 0
	queue_redraw()


func _port(i: int) -> Vector2:
	var center := size / 2
	return center if i < 0 else center + DIRECTIONS[i] * minf(size.y*0.31,size.x*0.29)


func _unhandled_input(event: InputEvent) -> void:
	if not running or event.is_echo():
		return
	var action := GameInput.action_of(event)
	var port := KEYS.find(action)
	if port >= 0 and event.is_action_pressed(action):
		_strike(port)
		get_viewport().set_input_as_handled()


func _mouse_action(button: MouseButton, pos: Vector2) -> StringName:
	return dir_action(size/2,pos) if button == MOUSE_BUTTON_LEFT else &""


func _strike(port: int) -> void:
	if target >= 0 or wait > 0 or time_left <= 0 or not standing[port]:
		return
	source = -1
	target = port
	flight = 0.0
	streak = 0
	queue_redraw()


func _on_tick(delta: float) -> void:
	since_hit += delta
	if target >= 0:
		flight += delta
		if flight >= hop:
			var hit := target
			standing[hit] = false
			last_hit = hit
			since_hit = 0.0
			streak += 1
			last_award = streak
			points += streak
			chime.pitch_scale = pow(2.0,(streak-1)/3.0)
			chime.play()
			source = hit
			target = links[hit] if standing[links[hit]] else -1
			flight = 0.0
			if not standing.has(true):
				rounds += 1
				wait = gap
	elif wait > 0:
		wait = maxf(0,wait-delta)
		if wait == 0:
			if rounds >= goal:
				finish_score(_score())
			elif time_left > 0:
				_deal()
	else:
		ready_time += delta
	queue_redraw()


func _on_time_limit_reached() -> void:
	if target < 0 and wait <= 0:
		finish_score(_score())


func _score() -> float:
	return float(points) / (goal*6)


func _bot_step(_delta: float) -> bool:
	if target >= 0 or wait > 0 or ready_time < 0.65:
		return false
	var win := AutoTest.bot_mode == AutoTest.BotMode.WIN
	if not win and rounds > 0:
		return false
	for i in 4:
		if not standing[i]:
			continue
		var starts_chain := not standing[links.find(i)]
		var ends_chain := not standing[links[i]]
		if (win and starts_chain) or (not win and ends_chain):
			_strike(i)
			break
	return false



func _draw() -> void:
	if goal <= 0:
		return
	var ink := Style.accent(0)
	if stage:
		stage.begin_frame()
	for i in 4:
		var at := _port(i)
		var rim := Style.INK_3
		if stage:
			stage.arc_band(at,53,6,0,TAU,rim,10)
		else:
			draw_arc(at,53,0,TAU,48,rim,4,true)
		if not standing[i]:
			continue
		var forward := at.direction_to(_port(links[i]))
		var side := forward.orthogonal()
		# Raised rear edge, short nose, engraved chevron facing the next socket.
		var tile := PackedVector2Array([at-forward*40-side*37,at-forward*40+side*37,
				at+forward*24+side*32,at+forward*45,at+forward*24-side*32])
		if stage:
			stage.prism(tile,Style.accent(1),15,4)
		else:
			draw_colored_polygon(tile,Style.accent(1))
		draw_polyline(PackedVector2Array([at-forward*14-side*16,at+forward*12,at-forward*14+side*16]),Style.BG,6,true)

	if target >= 0:
		var a := _port(source)
		var b := _port(target)
		var k := clampf(flight/hop,0,1)
		var spark := a.lerp(b,k)
		draw_line(a.lerp(b,maxf(0,k-0.25)),spark,ink,6,true)
		if stage:
			stage.orb(spark,14,ink,k*PI)
		else:
			draw_circle(spark,14,ink)
	if stage:
		stage.end_frame()
	if last_hit >= 0 and since_hit < gap:
		var k := since_hit/gap
		var at := _port(last_hit)
		for j in 12:
			var pos := at + Vector2.from_angle(j*TAU/12)*(18+55*k)
			draw_rect(Rect2(pos,Vector2.ONE*(7-4*k)),Color(ink,1-k))
		draw_string(Style.mono_font(),at+Vector2(45,-25-18*k),"+%d" % last_award,HORIZONTAL_ALIGNMENT_LEFT,-1,30,ink)
	draw_string(Style.mono_font(),Vector2(32,size.y-32),"%02d / %02d" % [mini(rounds+1,goal),goal],HORIZONTAL_ALIGNMENT_LEFT,-1,22,Style.INK_2)
	draw_string(Style.mono_font(),Vector2(size.x-140,46),"%03d" % points,HORIZONTAL_ALIGNMENT_LEFT,-1,30,Style.INK)
