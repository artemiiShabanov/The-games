extends "res://scripts/minigames/charge_trial.gd"

enum Phase { BUILD, FALL, CROSS, SLIP, REVIEW }
const SPAN := 1.0
var supports: Array[float] = [0.0]
var spans: Array[float] = []
var phase := Phase.BUILD
var age := 0.0
var tolerance: float
var misses := 0


func _on_start() -> void:
	super()
	tolerance = def.param(&"landing",t,0.10)
	for i in 5:
		supports.append(supports.back() + rng.randf_range(0.44,0.90))
	queue_redraw()


func _can_charge() -> bool:
	return phase == Phase.BUILD


func _launch() -> void:
	phase = Phase.FALL
	age = 0


func _on_tick(delta: float) -> void:
	super(delta)
	age += delta
	var n := spans.size()
	match phase:
		Phase.FALL:
			if age >= 0.32:
				age = 0
				if absf(supports[n]+power*SPAN-supports[n+1]) <= tolerance:
					phase = Phase.CROSS
					contact_sound.play()
				else:
					misses += 1
					phase = Phase.SLIP
		Phase.CROSS:
			if age >= 0.52:
				spans.append(power*SPAN)
				phase = Phase.REVIEW if spans.size() == supports.size()-1 else Phase.BUILD
				power = 0
				age = 0
		Phase.SLIP:
			if age >= 0.45:
				phase = Phase.BUILD
				power = 0
				age = 0
		Phase.REVIEW:
			if age >= 0.9:
				finish_score(_score())


func _countdown_active() -> bool:
	return phase != Phase.REVIEW and not (time_left <= 0 and phase in [Phase.FALL,Phase.CROSS])


func _score() -> float:
	return maxf(0, float(spans.size())/(supports.size()-1) - mistake_loss(misses,3))


func _bot_step(_delta: float) -> bool:
	if not _can_charge():
		return false
	var n := spans.size()
	var desired := supports[n+1]-supports[n] if AutoTest.bot_mode == AutoTest.BotMode.WIN else 0.2
	if not charging and age >= 0.28:
		_start_charge()
	elif charging and power >= desired:
		_release_charge()
	return false


func _deck(a: Vector2,b: Vector2,color: Color) -> void:
	var normal := a.direction_to(b).orthogonal()*6
	var outline := PackedVector2Array([a+normal,b+normal,b-normal,a-normal])
	if stage:
		stage.prism(outline,color,10,8)
	else:
		draw_colored_polygon(outline,color)


func _draw() -> void:
	if supports.size() < 2:
		return
	if stage:
		stage.begin_frame()
	var unit := minf(size.x*0.84/(supports.back()+tolerance*2),size.y*0.55)
	var origin := Vector2((size.x-unit*supports.back())/2,size.y*0.65)
	var n := spans.size()
	for i in supports.size():
		var at := origin+Vector2.RIGHT*supports[i]*unit
		var half := unit*tolerance
		var foot := Rect2(at+Vector2(-half,4),Vector2(half*2,size.y*0.22))
		var ink := Style.INK_2 if i <= n+1 else Style.INK_3
		if stage:
			stage.plate(foot,ink,18,-22)
		else:
			draw_rect(foot,ink)
		draw_line(at-Vector2.RIGHT*half,at+Vector2.RIGHT*half,Style.INK if i == n+1 else ink,4)
		if i < n:
			_deck(at,at+Vector2.RIGHT*spans[i]*unit,Style.accent(1))
	var pivot := origin+Vector2.RIGHT*supports[n]*unit
	var ball := pivot
	if n < supports.size()-1:
		var angle := -PI/2
		if phase == Phase.FALL:
			angle = lerpf(-PI/2,0,pow(clampf(age/0.32,0,1),2))
		elif phase in [Phase.CROSS,Phase.SLIP]:
			angle = 0
		var base := pivot
		if phase == Phase.SLIP:
			var k := clampf(age/0.45,0,1)
			var distance := (supports[n+1]-supports[n])*unit
			angle = k*k*PI*0.48
			if power*unit > distance:
				# The far pier becomes the fulcrum of an overlong span.
				base += (Vector2.RIGHT-Vector2.from_angle(angle))*distance
			else:
				base.y += k*k*70
		if power > 0.002:
			_deck(base,base+Vector2.from_angle(angle)*power*unit,
					Style.DANGER if phase == Phase.SLIP else Style.INK)
		if phase == Phase.CROSS:
			ball.x += (supports[n+1]-supports[n])*unit*smoothstep(0,0.52,age)
	ball.y -= 19
	if stage:
		stage.orb(ball,14,Style.accent(0),ball.x/14)
		stage.end_frame()
	else:
		draw_circle(ball,14,Style.accent(0))
	draw_string(Style.mono_font(),Vector2(26,size.y-32),"%d / %d" % [n,supports.size()-1],HORIZONTAL_ALIGNMENT_LEFT,-1,24,Style.INK)
