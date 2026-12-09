extends Minigame
## «Прыгай» (runner, платформер), каталог `docs/specs/minigames_catalog.md`.
## Точка бежит сама по линии, A прыжок, высота по длине нажатия (отпустил раньше: короче),
## впереди ямы и столбики. Добежать до конца дорожки. Счёт (2026-11-18): доля пробежанной
## дорожки минус штраф по порогу `GRACE` за каждое падение, предела падений нет. Хитбоксы
## меньше картинки, чтобы прощать касания (плейтест 2026-11-05). С `t` препятствия плотнее, появляются широкие ямы и столбики
## подряд. Абстрактно, в стиле оболочки: линия, круг, прямоугольники.
## Параметры от `t` в `resources/minigames/runner.tres`: speed, gap, combo_share.

enum Kind { PIT, PILLAR }

class Obstacle:
	var kind := Kind.PIT
	var x := 0.0
	var w := 100.0

## 12,5 с оценки 2026-11-18 («длинно»: 16 с дорожки), запас таймера под падения прежний.
const RUN_SECONDS := 12.5
## Счёт: падение стоит столько. Прежний «еле прошёл» это одно падение, 0,8.
## Сколько ошибок стоят мало (`Minigame.mistake_loss`, 2026-11-19): каждая следующая резко
## поднимает шанс бага.
const GRACE := 1
const DOT_R := 28.0
const DOT_SCREEN_X := 0.3
const JUMP_DISTANCE := 300.0
const JUMP_HEIGHT := 170.0
const PIT_W := Vector2(90.0, 120.0)
const PIT_LANDING := 80.0
const WIDE_PIT := 0.8
const PILLAR_W := 40.0
const PILLAR_H := 100.0
const PILLAR_ROW_GAP := 260.0
const GROUND_FROM_BOTTOM := 230.0
const FALL_SECONDS := 0.5
const SAFE_SECONDS := 0.91
## Отпустил A в подъёме: вертикальная скорость режется, прыжок короче.
const JUMP_CUT := 0.45
const STRETCH_SECONDS := 0.25
const SQUASH_SECONDS := 0.18
## Доля радиуса, которая считается телом: меньше картинки, касания прощаются.
const HIT_R := 0.495
const BOT_LOOKAHEAD := 140.0

var speed := 420.0
var gap := 480.0
var combo_share := 0.0

var obstacles: Array[Obstacle] = []
var track_length := 0.0
var world_x := 0.0
var dot_y := 0.0
var vel_y := 0.0
var grounded := true
var falls := 0
var fall_left := 0.0
var fall_kind := Kind.PIT
var fall_from := Vector2.ZERO
var safe_left := 0.0
var air_time := 0.0
var land_time := 1.0
var reached := false
var _review := false
var _review_until := 0.0
var _arcs: Array[PackedVector2Array] = []
var _paths: Array[PackedVector2Array] = []
var _impact_points := PackedVector2Array()
var _landing_x := 0.0
var _trail_end := -10.0
var _jump_sound: AudioStreamPlayer
var _fall_sound: AudioStreamPlayer
var _finish_sound: AudioStreamPlayer
## Прототип желе (ветка proto/jelly): вид поверх того же геймплея, `Jelly.on()` выбирает рисунок.
var jelly: RunnerJelly


const ArcadeDepth := preload("res://scripts/minigames/arcade_depth.gd")
var _stage: ArcadeDepth


func _on_start() -> void:
	if Style.terminal():
		_stage = ArcadeDepth.new()
		_stage.setup(self)
		_paths.append(PackedVector2Array([Vector2.ZERO]))
	speed = def.param(&"speed", t, 420.0)
	gap = def.param(&"gap", t, 480.0)
	combo_share = def.param(&"combo_share", t, 0.0)
	track_length = RUN_SECONDS * speed
	_build_track()
	# Прыжок и приземление упругие: один шлёп, приземление тяжелее и тише.
	_jump_sound = MiniSfx.squish(150.0)
	_fall_sound = MiniSfx.miss()
	_finish_sound = MiniSfx.win()
	add_child(_jump_sound)
	add_child(_fall_sound)
	add_child(_finish_sound)
	_setup_jelly()
	queue_redraw()


func _setup_jelly() -> void:
	Jelly.register_debug()
	var pits: Array[Vector2] = []
	var pillars: Array[Vector2] = []
	for o in obstacles:
		if o.kind == Kind.PIT:
			pits.append(Vector2(o.x, o.x + o.w))
		else:
			pillars.append(Vector2(o.x, o.w))
	jelly = RunnerJelly.new()
	jelly.setup(pits, pillars, track_length, DOT_R, PILLAR_H, rng.randi())
	jelly.ground_y = size.y - GROUND_FROM_BOTTOM


## Центр точки в координатах мира желе: X по дорожке, Y экранный.
func _dot_world() -> Vector2:
	var ground_y := size.y - GROUND_FROM_BOTTOM
	if fall_left > 0.0:
		var p := 1.0 - fall_left / FALL_SECONDS
		return Vector2(fall_from.x + (20.0 if fall_kind == Kind.PIT else -40.0) * p, ground_y - DOT_R + fall_from.y + 120.0 * p * p)
	return Vector2(world_x, ground_y - DOT_R + dot_y)


## Желе живёт и после финиша, пока сцена на экране; на паузе стоит.
func _process(delta: float) -> void:
	super(delta)
	if jelly == null or paused:
		return
	jelly.ground_y = size.y - GROUND_FROM_BOTTOM
	jelly.step(delta, _dot_world())
	if not running:
		queue_redraw()


## Препятствия по дорожке с промежутком `gap`; с `t` широкие ямы и столбики подряд.
func _build_track() -> void:
	var x := speed * 1.5
	while x < track_length - speed * 1.5:
		var pit := rng.randf() < 0.6
		var combo := rng.randf() < combo_share
		if pit:
			var w := rng.randf_range(PIT_W.x, PIT_W.y)
			if combo:
				# Вместо двух ям подряд одна широкая: `WIDE_PIT` от их общей длины с площадкой
				# между ними (плейтест 2026-11-14, #131).
				w = WIDE_PIT * (w + PIT_LANDING + rng.randf_range(PIT_W.x, PIT_W.y))
			_add(Kind.PIT, x, w)
			x += w
		else:
			_add(Kind.PILLAR, x, PILLAR_W)
			if combo:
				_add(Kind.PILLAR, x + PILLAR_W + PILLAR_ROW_GAP, PILLAR_W)
				x += PILLAR_W * 2.0 + PILLAR_ROW_GAP
			else:
				x += PILLAR_W
		x += gap * rng.randf_range(0.85, 1.15)


func _add(kind: Kind, x: float, w: float) -> void:
	var o := Obstacle.new()
	o.kind = kind
	o.x = x
	o.w = w
	obstacles.append(o)


func _unhandled_input(event: InputEvent) -> void:
	if not running or event.is_echo():
		return
	if GameInput.is_a(event):
		_jump()
		get_viewport().set_input_as_handled()
	elif event.is_action_released(GameInput.A) and not grounded and vel_y < 0.0:
		vel_y *= JUMP_CUT


func _jump() -> void:
	if not grounded or fall_left > 0.0 or reached or _review:
		return
	var airtime := JUMP_DISTANCE / speed
	vel_y = -4.0 * JUMP_HEIGHT / airtime
	grounded = false
	air_time = 0.0
	if Style.terminal():
		_arcs.append(PackedVector2Array([Vector2(world_x, dot_y)]))
	_jump_sound.play()
	jelly.jump(world_x)


func _on_tick(delta: float) -> void:
	if _review:
		if elapsed >= _review_until:
			finish_score(_score())
		return
	safe_left = maxf(safe_left - delta, 0.0)
	land_time += delta
	if reached:
		queue_redraw()
		return
	if fall_left > 0.0:
		fall_left -= delta
		if fall_left <= 0.0:
			_respawn()
		queue_redraw()
		return
	world_x += speed * delta
	if not grounded:
		var airtime := JUMP_DISTANCE / speed
		var g := 8.0 * JUMP_HEIGHT / (airtime * airtime)
		vel_y += g * delta
		dot_y += vel_y * delta
		air_time += delta
		if dot_y >= 0.0:
			jelly.land(world_x, vel_y)
			sfx(MiniSfx.Kind.SQUISH, 80.0, 1.0, -5.0)
			dot_y = 0.0
			vel_y = 0.0
			grounded = true
			land_time = 0.0
			_landing_x = world_x
			_trail_end = elapsed
		if Style.terminal() and not _arcs.is_empty():
			var points := _arcs[-1]
			if grounded or world_x - points[-1].x >= 9:
				points.append(Vector2(world_x,dot_y))
				_arcs[-1] = points
	if _stage:
		_paths[-1].append(Vector2(minf(world_x,track_length),dot_y))
	if safe_left <= 0.0:
		_check_collisions()
	if world_x >= track_length:
		reached = true
		_finish_sound.play()
		jelly.finish()
		_on_time_limit_reached()
	queue_redraw()


## Счёт: доля дорожки минус падения.
## Итог для сцены оценки мини-игр (`minigame_rating_test`).
func summary() -> String:
	return "дорожка %.0f %%, падений %d" % [100.0 * clampf(world_x / track_length, 0.0, 1.0), falls]  # i18n: skip


func _countdown_active() -> bool:
	return not _review


func _on_time_limit_reached() -> void:
	if Style.terminal():
		_review = true
		_review_until = elapsed + 3.0
		queue_redraw()
	else:
		super()


func _score() -> float:
	var progress := 1.0 if reached else clampf(world_x / track_length, 0.0, 1.0)
	return progress - mistake_loss(falls, GRACE)


func _on_finish(_success: bool) -> void:
	if AutoTest.enabled:
		AutoTest.note("runner: t %.2f, счёт %.2f, дорожка %.0f %%, падений %d, %.1f с" % [t, score, 100.0 * clampf(world_x / track_length, 0.0, 1.0), falls, elapsed])


## Бот: WIN прыгает, когда препятствие близко, LOSE бежит в ямы.
func _bot_step(_delta: float) -> bool:
	if AutoTest.bot_mode != AutoTest.BotMode.WIN or not grounded:
		return false
	for o in obstacles:
		var d := o.x - world_x
		# Широкую яму прыжок перекрывает впритык: отталкиваться ближе к краю.
		if d > 0.0 and d <= minf(BOT_LOOKAHEAD, JUMP_DISTANCE - o.w - 20.0):
			_jump()
			break
	return false


func _check_collisions() -> void:
	for o in obstacles:
		match o.kind:
			Kind.PIT:
				# Падает, только когда почти вся точка над пустотой.
				if grounded and world_x > o.x + DOT_R * (1.0 - HIT_R) and world_x < o.x + o.w - DOT_R * (1.0 - HIT_R):
					_fall(o)
					return
			Kind.PILLAR:
				var hit := DOT_R * HIT_R
				var pillar_top := -PILLAR_H + 8.0
				if world_x + hit > o.x + 4.0 and world_x - hit < o.x + o.w - 4.0 and dot_y + hit > pillar_top:
					_fall(o)
					return


func _fall(o: Obstacle) -> void:
	falls += 1
	fall_kind = o.kind
	fall_left = FALL_SECONDS
	fall_from = Vector2(world_x, dot_y)
	if Style.terminal():
		_impact_points.append(fall_from)
		_trail_end = elapsed
	_fall_sound.play()
	var pillar := -1
	if o.kind == Kind.PILLAR:
		pillar = jelly.pillars.find(Vector2(o.x, o.w))
	jelly.fall(_dot_world(), Vector2(o.x, o.x + o.w), pillar, falls - 1)
	# Точка возрождается сразу за препятствием (для двойной ямы: за второй).
	var end_x := o.x + o.w
	for other in obstacles:
		if other.x > o.x and other.x <= end_x + PIT_LANDING + 1.0 and other.kind == o.kind:
			end_x = maxf(end_x, other.x + other.w)
	world_x = end_x + 60.0


func _respawn() -> void:
	if _stage:
		_paths.append(PackedVector2Array([Vector2(world_x,0)]))
	jelly.respawn(Vector2(world_x, size.y - GROUND_FROM_BOTTOM - DOT_R))
	dot_y = 0.0
	vel_y = 0.0
	grounded = true
	safe_left = SAFE_SECONDS


# --- Рисование ----------------------------------------------------------------------------

func _draw() -> void:
	if def == null:
		return
	if Style.terminal() and track_length > 0:
		_draw_editor()
		return
	if Jelly.on() and jelly != null:
		_draw_jelly()
		return
	var ground_y := size.y - GROUND_FROM_BOTTOM
	var dot_sx := size.x * DOT_SCREEN_X
	var cam := world_x - dot_sx
	var left := cam
	var right := cam + size.x
	# Земля с ямами: рисуем отрезки между ямами.
	var segments: Array[Vector2] = []
	var cursor := left
	for o in obstacles:
		if o.kind != Kind.PIT or o.x + o.w < left or o.x > right:
			continue
		segments.append(Vector2(cursor, o.x))
		cursor = o.x + o.w
	segments.append(Vector2(cursor, minf(right, track_length + 400.0)))
	for s in segments:
		if s.y <= s.x:
			continue
		draw_line(Vector2(s.x - cam, ground_y), Vector2(s.y - cam, ground_y), Style.INK, 6.0, true)
	# Края ям и тень под ямой.
	for o in obstacles:
		if o.x + o.w < left or o.x > right:
			continue
		var sx := o.x - cam
		if o.kind == Kind.PIT:
			draw_line(Vector2(sx, ground_y), Vector2(sx, ground_y + 24.0), Style.INK, 6.0, true)
			draw_line(Vector2(sx + o.w, ground_y), Vector2(sx + o.w, ground_y + 24.0), Style.INK, 6.0, true)
			draw_rect(Rect2(sx, ground_y + 3.0, o.w, 40.0), Color(Style.INK, 0.06))
		else:
			var rect := Rect2(sx, ground_y - PILLAR_H, o.w, PILLAR_H)
			Style.flat(Style.accent(1), 8, Color.TRANSPARENT, 0).draw(get_canvas_item(), rect)
	# Финиш: столб с флажком.
	var fx := track_length - cam
	if fx > -100.0 and fx < size.x + 100.0:
		draw_line(Vector2(fx, ground_y), Vector2(fx, ground_y - 200.0), Style.accent(2), 6.0, true)
		draw_colored_polygon(PackedVector2Array([Vector2(fx, ground_y - 200.0), Vector2(fx + 70.0, ground_y - 175.0), Vector2(fx, ground_y - 150.0)]), Style.accent(2))
	# Точка: сплюснутая при приземлении, вытянутая в прыжке; падение тонет под землю.
	var pos := Vector2(dot_sx, ground_y - DOT_R + dot_y)
	var col := Style.accent(0)
	var sx_scale := 1.0
	var sy_scale := 1.0
	if fall_left > 0.0:
		var p := 1.0 - fall_left / FALL_SECONDS
		pos = Vector2(fall_from.x - cam + (20.0 if fall_kind == Kind.PIT else -40.0) * p, ground_y - DOT_R + fall_from.y + 120.0 * p * p)
		col = Style.accent(0).lerp(Style.INK_3, p)
		col.a = 1.0 - p
	elif not grounded and air_time < STRETCH_SECONDS:
		# Одно плавное вытягивание при отрыве, к вершине форма круглая.
		var k := sin(air_time / STRETCH_SECONDS * PI)
		sy_scale = 1.0 + 0.22 * k
		sx_scale = 1.0 - 0.14 * k
	elif grounded and land_time < SQUASH_SECONDS:
		# Заметное сплющивание при касании, быстро возвращается.
		var k := pow(1.0 - land_time / SQUASH_SECONDS, 1.5)
		sx_scale = 1.0 + 0.45 * k
		sy_scale = 1.0 - 0.4 * k
	if safe_left > 0.0 and int(safe_left * 12.0) % 2 == 0:
		col.a *= 0.4
	draw_set_transform(pos, 0.0, Vector2(sx_scale, sy_scale))
	draw_dot(Vector2.ZERO, DOT_R, col)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	_draw_hud()


func _draw_jelly() -> void:
	var cam := world_x - size.x * DOT_SCREEN_X
	var alpha := 1.0
	if fall_left > 0.0:
		# Об столбик тело растекается лужей и гаснет позже, в яме пропадает сразу.
		var k := fall_left / FALL_SECONDS
		alpha = clampf(k * 2.0, 0.0, 1.0) if fall_kind == Kind.PILLAR else k
	if safe_left > 0.0 and int(safe_left * 12.0) % 2 == 0:
		alpha *= 0.4
	jelly.draw(self, cam, size.x, alpha)
	_draw_hud()


## Прогресс дорожки сверху и падения справа; у желе метка падения вздрагивает.
func _draw_hud() -> void:
	var bar_x := size.x * 0.3
	var bar_w := size.x * 0.4
	draw_line(Vector2(bar_x, 60.0), Vector2(bar_x + bar_w, 60.0), Style.SURFACE_2, 4.0, true)
	draw_dot(Vector2(bar_x + bar_w * clampf(world_x / track_length, 0.0, 1.0), 60.0), 7.0, Style.INK)
	var pops: Array[float] = []
	if Jelly.on() and jelly != null:
		for p in jelly.pops:
			pops.append(clampf(p.value * 0.04, -0.5, 1.0))
	draw_mistakes(falls, 0, 0, pops)


func _caption(pos: Vector2, text: String, px: int, color: Color) -> void:
	draw_string(Style.mono_font(),pos,text,HORIZONTAL_ALIGNMENT_LEFT,-1,px,color)


func _cross(pos: Vector2, radius: float) -> void:
	draw_line(pos-Vector2.ONE*radius,pos+Vector2.ONE*radius,Style.DANGER,2,true)
	draw_line(pos+Vector2(-radius,radius),pos+Vector2(radius,-radius),Style.DANGER,2,true)


## Один профиль коллизий для рабочего вида, миниатюры и итогового обзора.
func _profile(origin: Vector2, scale_xy: Vector2, left: float, right: float, depth: float, width: float) -> void:
	var start := left
	for o in obstacles:
		if o.x+o.w <= left or o.x >= right:
			continue
		var x := maxf(left,o.x)
		var end := minf(right,o.x+o.w)
		if o.kind == Kind.PIT:
			_floor_segment(origin,scale_xy.x,start,x,depth,width)
			start = end
		else:
			var height := PILLAR_H*scale_xy.y
			var rect := Rect2(origin+Vector2(x*scale_xy.x,-height),Vector2((end-x)*scale_xy.x,height))
			if scale_xy == Vector2.ONE:
				_stage.block(rect,Style.accent(1).lerp(Style.BG,0.22),64,32)
				continue
			draw_rect(rect,Color(Style.accent(1),0.23))
			draw_rect(rect,Style.accent(1),false,width)
	_floor_segment(origin,scale_xy.x,start,right,depth,width)


func _floor_segment(origin: Vector2, zoom: float, start: float, end: float, depth: float, width: float) -> void:
	if end <= start:
		return
	var rect := Rect2(origin+Vector2(start*zoom,0),Vector2((end-start)*zoom,depth))
	if zoom == 1.0:
		_stage.block(rect,Style.INK.lerp(Style.BG,0.56),108,54)
		return
	draw_rect(rect,Color(Style.INK,0.12))
	draw_rect(rect,Color(Style.INK,0.55),false,width)
	draw_line(rect.position,rect.position+Vector2.RIGHT*rect.size.x,Style.INK,width,true)


func _draw_editor() -> void:
	var cam := world_x-size.x*DOT_SCREEN_X
	var floor_y := size.y-GROUND_FROM_BOTTOM
	_stage.begin_frame()
	_stage.aim_at_lane(Vector2(size.x*DOT_SCREEN_X,floor_y-DOT_R))
	draw_rect(Rect2(0,0,size.x,50),Style.SURFACE_2)
	_caption(Vector2(24,34),tr("Прыгай").to_upper(),25,Style.INK)
	_caption(Vector2(size.x-240,34),"section_%04x.lvl" % (rng.seed & 0xffff),18,Style.INK_2)
	if _review:
		_caption(Vector2(24,86),tr("Запись прогона"),21,Style.INK)
		_draw_map(Rect2(28,110,size.x-56,size.y-168),true,cam)
		_stage.end_frame()
		return
	var bottom := size.y-106
	for i in range(floori(cam/64),ceili((cam+size.x)/64)+1):
		var x := i*64-cam
		draw_line(Vector2(x,82),Vector2(x,bottom),Color(Style.INK,0.10))
		draw_line(Vector2(x,76),Vector2(x,82),Style.INK_2)
		if i >= 0 and i%4 == 0:
			_caption(Vector2(x+4,72),str(i),15,Style.INK_2)
	for y in range(int(floor_y),83,-64):
		draw_line(Vector2(0,y),Vector2(size.x,y),Color(Style.INK,0.10))
	_profile(Vector2(-cam,floor_y),Vector2.ONE,cam-size.x*0.25,minf(cam+size.x*1.25,track_length+240),30,2)
	var finish_x := track_length-cam
	if finish_x < size.x:
		draw_line(_stage.projected(Vector2(finish_x,floor_y)),_stage.projected(Vector2(finish_x,floor_y-105)),Style.SUCCESS,3)
		_caption(_stage.projected(Vector2(finish_x+6,floor_y-85)),"END",20,Style.SUCCESS)
	var origin := Vector2(-cam,floor_y-DOT_R)
	var fade := clampf(1-(elapsed-_trail_end)/0.42,0,1)
	if not _arcs.is_empty():
		var arc := _arcs[-1]
		var strength := 1.0 if not grounded and fall_left <= 0 else fade
		for i in range(1,arc.size(),2):
			draw_line(_stage.projected(origin+arc[i-1]),_stage.projected(origin+arc[i]),Color(Style.INK,strength*0.8),2,true)
	if land_time < 0.30 and fall_left <= 0:
		var at := Vector2(_landing_x-cam,floor_y)
		draw_line(_stage.projected(at-Vector2.RIGHT*21),_stage.projected(at+Vector2.RIGHT*21),Color(Style.SUCCESS,1-land_time/0.30),5)
	for impact in _impact_points:
		_cross(_stage.projected(origin+impact),8)
	var dot := _dot_world()-Vector2(cam,0)
	var ink := Color(Style.accent(0),0.45 if safe_left > 0 or fall_left > 0 else 1.0)
	_stage.orb(dot,DOT_R,ink,world_x/DOT_R)
	_stage.end_frame()
	_draw_map(Rect2(24,size.y-94,size.x-48,72),false,cam)


func _draw_map(rect: Rect2, report: bool, cam: float) -> void:
	draw_rect(rect,Style.SURFACE)
	draw_rect(rect,Style.INK_3,false,1)
	var zoom := Vector2((rect.size.x-24)/track_length,rect.size.y*0.57/(JUMP_HEIGHT+DOT_R))
	var origin := rect.position+Vector2(12,rect.size.y*0.74)
	_profile(origin,zoom,0,track_length,rect.size.y*0.09,1)
	if not report:
		var left := clampf(cam,0,track_length)
		var right := clampf(cam+size.x,0,track_length)
		var frame := Rect2(origin.x+left*zoom.x,rect.position.y+4,(right-left)*zoom.x,rect.size.y-8)
		draw_rect(frame,Color(Style.INK,0.07))
		draw_rect(frame,Style.INK,false,2)
		draw_circle(origin+Vector2(minf(world_x,track_length)*zoom.x,-4),4,Style.accent(0))
		return
	var offset := origin-Vector2(0,DOT_R*zoom.y)
	for arc in _paths:
		var line := PackedVector2Array()
		for point in arc:
			line.append(offset+point*zoom)
		if line.size() >= 2:
			draw_polyline(line,Style.accent(0),4,true)
		if not line.is_empty():
			draw_circle(line[-1],5,Style.INK)
	for impact in _impact_points:
		_cross(offset+impact*zoom,7)
