extends Minigame
## Coordinates in metres relative to the runway, with positive y down.
enum Phase { WALK, RECOVER, FINISH }

const Depth := preload("res://scripts/minigames/arcade_depth.gd")
const LEG := 0.60
const CONTACT_TIME := 0.24
var stage: Depth
var phase := Phase.WALK
var age := 0.0
var period: float
var stride_time: float
var stride_scale: float
var contact_age := CONTACT_TIME
var contact_strength := 0.0
var limp: float
var tip_angle: float
var rear_catch_window: float
var lean := 0.03
var angular_speed := 0.08
var camera_x := -0.16
var fall_direction := 1.0
var recovery: float
var finish_line: float
var planted := 0.0
var support := 0
var swing_start := -0.36
var hip_start := -0.16
var collapsed_hip := Vector2.ZERO
var collapsed_foot := Vector2.ZERO
var falls := 0
var steps := 0
var stamp := MiniSfx.hit(145.0)
var clatter := MiniSfx.miss(150.0)


func _on_start() -> void:
	stride_scale = def.param(&"stride_scale",t,1.45)
	period = def.param(&"period",t,0.98)*stride_scale
	stride_time = period
	limp = def.param(&"limp",t,0.17)
	rear_catch_window = def.param(&"rear_catch_window",t,0.38)
	tip_angle = def.param(&"tip",t,0.69)
	recovery = def.param(&"recovery",t,1.35)
	finish_line = def.param(&"distance",t,12)
	if Style.terminal():
		stage = Depth.new()
		stage.setup(self)
	add_child(stamp)
	add_child(clatter)
	queue_redraw()


func _hip() -> Vector2:
	var k := age/stride_time
	var lurch := sin(lean)*0.38 + sin(PI*minf(k,1))*0.045*_side()
	return Vector2(lerpf(hip_start,planted+0.60*stride_scale,clampf(k,0,1.1))+lurch,
			-0.88+_compression()+0.17*absf(sin(lean))+0.12*sin(TAU*k)*_side()+0.19*smoothstep(0.82,1.1,k))


func _compression() -> float:
	var k := minf(1,contact_age/CONTACT_TIME)
	return 0.13*contact_strength*sin(PI*k)*(1-k)


func _side() -> float:
	return 1.0 if support == 0 else -1.0


func _swing() -> Vector2:
	var k := age/stride_time
	return Vector2(lerpf(swing_start,planted+0.83*stride_scale,smoothstep(0,0.84,k)),
			-0.035-(0.30+0.11*_side())*sqrt(stride_scale)*sin(PI*clampf(k/0.98,0,1)))


func _unhandled_input(event: InputEvent) -> void:
	if running and not paused and not event.is_echo() and GameInput.is_a(event):
		_plant()
		get_viewport().set_input_as_handled()


func _plant() -> void:
	if phase != Phase.WALK:
		return
	var foot := _swing()
	var hip := _hip()
	contact_strength = clampf((foot.x-planted)/(0.83*stride_scale),0.25,1.0)
	contact_age = 0.0
	var forward_step := foot.x > planted
	swing_start = planted
	planted = foot.x
	hip_start = hip.x-sin(lean)*0.38
	# A late plant carries rotation forward; a short catch applies an opposing impulse.
	var timing_error := age/stride_time-0.73
	if forward_step and lean < 0 and angular_speed < 0:
		# A forward foothold lets the player arrest a backward rotation earlier.
		var rear_load := smoothstep(0.10,0.65,-lean/tip_angle)
		timing_error += rear_load*rear_catch_window
	angular_speed += clampf(4.5*timing_error,-0.75,0.85)
	support = 1-support
	stride_time = period*(1.0-limp*_side())*rng.randf_range(0.91,1.09)
	steps += 1
	age = 0
	stamp.pitch_scale = 0.9 if support == 0 else 1.1
	stamp.volume_db = lerpf(-8.0,-1.0,contact_strength)
	stamp.play()
	if planted >= finish_line:
		phase = Phase.FINISH
	queue_redraw()


func _fall() -> void:
	fall_direction = signf(lean)
	collapsed_hip = _hip()
	collapsed_foot = _swing()
	phase = Phase.RECOVER
	age = 0
	falls += 1
	clatter.play()
	queue_redraw()


func _on_tick(delta: float) -> void:
	age += delta
	contact_age = minf(CONTACT_TIME,contact_age+delta)
	match phase:
		Phase.WALK:
			var load := _side()*0.85*sin(PI*minf(age/stride_time,1))+0.29
			# Staying on one foot keeps moving weight ahead of the support.
			load += smoothstep(0.95,1.65,age/stride_time)
			var gait_delta := delta/stride_scale
			angular_speed += (1.2*lean+load-0.32*angular_speed)*gait_delta
			lean += angular_speed*gait_delta
			if absf(lean) >= tip_angle:
				_fall()
		Phase.RECOVER:
			if age >= recovery:
				lean = 0.03
				angular_speed = 0.08
				hip_start = planted-0.16
				swing_start = planted-0.36
				phase = Phase.WALK
				age = 0
		Phase.FINISH:
			if age >= 0.65:
				finish_score(_score())
	var follow := _hip().x if phase == Phase.WALK else planted
	camera_x = lerpf(camera_x,follow,1.0-exp(-4.0*delta))
	queue_redraw()


func _countdown_active() -> bool:
	return phase != Phase.FINISH


func _score() -> float:
	mistakes = falls
	var progress := clampf(planted / finish_line, 0.0, 1.0)
	return progress * time_limit / (time_limit + falls * recovery)


func _bot_step(_delta: float) -> bool:
	# Include one missed step so the winning run also exercises recovery in place.
	if steps == 3 and falls == 0:
		return false
	var catch_time := clampf(0.75-0.50*lean-0.33*angular_speed,0.51,0.95)
	if AutoTest.bot_mode == AutoTest.BotMode.WIN and phase == Phase.WALK and age >= stride_time*catch_time:
		_plant()
	return false


func summary() -> String:
	return "метров %.1f из %.1f, шагов %d, падений %d" % [clampf(planted, 0, finish_line), finish_line, steps, falls]  # i18n: skip


func _on_finish(_success: bool) -> void:
	if AutoTest.enabled:
		AutoTest.note("walk_rig: steps=%d falls=%d distance=%.2f" % [steps,falls,planted])


func _part(face: PackedVector2Array, ink: Color, depth: float, z: float) -> void:
	if stage:
		stage.prism(face,ink,depth,z)
	else:
		draw_colored_polygon(face,ink)


func _rod(a: Vector2,b: Vector2,width: float,ink: Color,z: float) -> void:
	var side := a.direction_to(b).orthogonal()*width/2
	_part(PackedVector2Array([a-side,b-side,b+side,a+side]),ink,width*0.32,z)


func _bearing(at: Vector2, axis: Vector2, radius: float, ink: Color, z: float) -> void:
	var ring := PackedVector2Array()
	for i in 12:
		ring.append(at+axis.rotated(TAU*i/12)*radius)
	_part(ring,ink,radius*0.30,z)
	_rod(at-axis*radius*0.55,at+axis*radius*0.55,radius*0.68,Style.SURFACE_2,z+2)


func _leg(hip: Vector2,foot: Vector2,unit: float,ink: Color,z: float) -> void:
	var axis := hip.direction_to(foot)
	var length := hip.distance_to(foot)
	var bend := sqrt(maxf(0,pow(LEG*unit,2)-length*length*0.25))
	var knee := (hip+foot)*0.5+Vector2(axis.y,-axis.x)*bend
	var thigh := hip.direction_to(knee)
	var side := thigh.orthogonal()
	var metal := ink.lerp(Style.BG,0.42)
	# Two cheeks fork out from the hip and close around the knee pin.
	for sign_: int in [-1,1]:
		var shoulder := hip.lerp(knee,0.32)+side*sign_*unit*0.062
		_rod(hip,shoulder,unit*0.047,metal,z)
		_rod(shoulder,knee,unit*0.038,ink,z+1)
	var shin := knee.direction_to(foot)
	_rod(knee,foot,unit*0.055,metal,z)
	# The ram runs across the knee joint: its exposed rod changes length as the knee bends.
	var anchor := hip.lerp(knee,0.68)
	var lug := knee.lerp(foot,0.78)-shin.orthogonal()*unit*0.036
	var ram := anchor.direction_to(lug)
	var nose := anchor+ram*minf(unit*0.20,anchor.distance_to(lug)*0.8)
	_rod(anchor,lug,unit*0.026,ink,z+2)
	_rod(anchor,nose,unit*0.065,metal,z+3)
	_rod(nose-ram*unit*0.023,nose,unit*0.078,ink,z+4)
	_rod(lug,knee.lerp(foot,0.78),unit*0.032,metal,z+3)
	var sole := PackedVector2Array()
	for pt: Vector2 in [Vector2(-0.09,0.024),Vector2(-0.083,-0.023),Vector2(-0.012,-0.056),
			Vector2(0.054,-0.032),Vector2(0.15,-0.012),Vector2(0.155,0.018),Vector2(0.118,0.03)]:
		sole.append(foot+pt*unit)
	_part(sole,ink,unit*0.038,z+5)
	_bearing(hip,thigh,unit*0.061,metal,z+6)
	_bearing(knee,thigh,unit*0.070,ink,z+6)
	_bearing(foot,shin,unit*0.039,metal,z+6)


func _chassis(pelvis: Vector2, axle: Vector2, unit: float) -> void:
	var up := Vector2(axle.y,-axle.x)
	var beam := axle*unit
	var mast := up*unit
	var dark := Style.INK.lerp(Style.BG,0.50)
	var weight := pelvis+mast*0.25
	# Open triangular cradle keeps a clear silhouette through the whole stride.
	_rod(pelvis-beam*0.15,weight-beam*0.065,unit*0.043,dark,32)
	_rod(pelvis+beam*0.15,weight+beam*0.065,unit*0.043,Style.INK_2,32)
	_rod(pelvis-beam*0.15,pelvis+beam*0.15,unit*0.080,dark,34)
	var housing := PackedVector2Array([weight-beam*0.16,weight-beam*0.12+mast*0.08,
			weight+beam*0.15+mast*0.08,weight+beam*0.19+mast*0.04,weight+beam*0.16-mast*0.045,weight-beam*0.14-mast*0.045])
	_part(housing,Style.INK,unit*0.045,36)
	for i in 3:
		var vent := weight+beam*(i*0.052-0.07)
		_rod(vent,vent+mast*0.043+beam*0.012,unit*0.018,dark,38)
	_bearing(pelvis,axle,unit*0.048,Style.INK_2,38)


func _draw() -> void:
	if period <= 0:
		return
	var unit := minf(size.y*0.46,size.x*0.23)
	var hip := _hip()
	var swing := _swing()
	var roll := lean
	if phase == Phase.RECOVER:
		var k := age/recovery
		var drop := smoothstep(0,0.32,k)
		var rise := smoothstep(0.48,1,k)
		roll = lerpf(lean,fall_direction*1.25,drop)*(1-rise)
		hip = collapsed_hip.lerp(Vector2(planted+fall_direction*0.56,-0.16),drop).lerp(Vector2(planted-0.16,-0.88),rise)
		swing = collapsed_foot.lerp(Vector2(planted+fall_direction*0.93,0),drop).lerp(Vector2(planted-0.36,-0.035),rise)
	elif phase == Phase.FINISH:
		hip = Vector2(hip_start,-0.86+_compression())
		swing = Vector2(swing_start,0)
	var floor_y := size.y*0.74
	var origin := Vector2(size.x*0.36-camera_x*unit,floor_y-unit*0.032)
	var ground := Vector2(origin.x,floor_y)
	if stage:
		stage.begin_frame()
	var runway := Rect2(0,floor_y,size.x,unit*0.10)
	if stage:
		stage.plate(runway,Style.INK_3,12,-30)
	else:
		draw_rect(runway,Style.INK_3)
	for i in range(maxi(0,floori(-origin.x/unit)),ceili((size.x-origin.x)/unit)):
		var at := ground+Vector2.RIGHT*i*unit
		draw_line(at,at+Vector2.DOWN*13,Style.INK_2,2)
		draw_string(Style.mono_font(),at+Vector2(4,44),str(i),HORIZONTAL_ALIGNMENT_LEFT,-1,18,Style.INK_2)
	var finish_x := origin.x+finish_line*unit
	draw_line(Vector2(finish_x,floor_y),Vector2(finish_x,floor_y-unit*0.9),Style.SUCCESS,4)
	draw_rect(Rect2(finish_x,floor_y-unit*0.9,unit*0.15,unit*0.08),Style.SUCCESS)
	var pelvis := origin+hip*unit
	var axle := Vector2.RIGHT.rotated(roll)
	for i in 2:
		var depth_offset := Vector2(-0.035,-0.025)*unit if i == 0 else Vector2.ZERO
		var socket := pelvis+axle*(i-0.5)*unit*0.18+depth_offset
		var foot := Vector2(planted,0) if i == support else swing
		var ink := Style.accent(1) if i == 0 else Style.INK
		_leg(socket,origin+foot*unit+depth_offset,unit,ink,i*16)
	_chassis(pelvis,axle,unit)
	if stage:
		stage.end_frame()
	if contact_age < CONTACT_TIME:
		var k := contact_age/CONTACT_TIME
		var point := ground+Vector2.RIGHT*planted*unit
		for side: int in [-1,1]:
			var spread := side*unit*(0.14+0.24*k*contact_strength)
			var mark := point+Vector2(spread,-unit*0.055*sin(PI*k))
			draw_line(mark,mark+Vector2(side*unit*0.035,-2),Color(Style.INK,1-k),3,true)
	var bar := Rect2(size.x*0.12,size.y*0.91,size.x*0.76,8)
	draw_rect(bar,Style.INK_3)
	draw_rect(Rect2(bar.position,Vector2(bar.size.x*clampf(planted / finish_line, 0.0, 1.0),bar.size.y)),Style.INK)
	draw_string(Style.mono_font(),bar.position-Vector2(0,10),"%.1f / %.0f m" % [clampf(planted,0,finish_line),finish_line],HORIZONTAL_ALIGNMENT_LEFT,-1,22,Style.INK)
