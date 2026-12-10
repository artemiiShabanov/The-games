class_name JellyUi
extends CanvasLayer
## Прототип мармелада для интерфейса (ветка proto/jelly). Один слой поверх кадра: элементы
## регистрируются `Jelly.attach(control)`, слой каждый кадр считает их пружины и одним шейдером
## искажает уже отрисованный кадр в их областях. Поэтому деформируются целиком подложка, текст,
## рамка и тень, а сами `Control` и их раскладка не меняются. Элемент сам реагирует на своё
## движение (отстаёт и гнётся при рывке, качается после остановки), на рост (перелёт масштаба),
## на курсор (линза и наклон к нему), на нажатие мышью (сжатие) и на `Jelly.poke` (вздрог при
## фокусе). Покоящиеся элементы в шейдер не идут; когда двигаться нечему, слой выключен и кадр
## не пересэмплируется.

const LAYER := 90
const MAX_BODIES := 24
## Наибольший сдвиг края элемента от вздрога масштабом, пикселей.
const POKE_PX := 6.0
## Запас вокруг окна, в котором элементы под ним кадр не искажают, пикселей.
const VETO_GROW := 3.0
const SHADER := """
shader_type canvas_item;
render_mode unshaded;
uniform sampler2D screen_tex : hint_screen_texture, filter_linear;
uniform vec2 canvas_size = vec2(1920.0, 1080.0);
uniform int count = 0;
uniform vec4 bodies[120];
uniform vec4 clips[24]; // границы видимой области каждого тела в координатах холста

float rr_sdf(vec2 u, vec2 h, float r) {
	vec2 q = abs(u) - h + vec2(r);
	return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - r;
}

bool inside_clip(vec2 point, vec4 clip_rect) {
	return all(greaterThanEqual(point, clip_rect.xy)) && all(lessThan(point, clip_rect.zw));
}

// Обратное отображение тела: из точки кадра в точку, откуда брать цвет.
vec2 warp(vec2 src, vec4 A, vec4 B, vec4 C, vec4 D) {
	vec2 h = A.zw;
	vec2 u = src - A.xy;
	float bl = length(C.xy);
	if (bl > 0.01) {
		vec2 perp = vec2(-C.y, C.x) / bl;
		float ext = abs(perp.x) * h.x + abs(perp.y) * h.y;
		float t = clamp(dot(u, perp) / max(ext, 1.0), -1.0, 1.0);
		u -= C.xy * (1.0 - t * t);
	}
	u = mat2(vec2(B.x, B.z), vec2(B.y, B.w)) * u;
	if (abs(C.w) > 0.0001) {
		vec2 v = u - D.xy;
		float sig = min(0.7 * min(h.x, h.y), 70.0);
		u = D.xy + v * (1.0 - C.w * exp(-dot(v, v) / (sig * sig)));
	}
	return A.xy + u;
}

void fragment() {
	vec2 p = UV * canvas_size;
	vec2 src = p;
	// Тела отсортированы по глубине. Вложенное искажает уже искажённое родителем, а соседи одной
	// глубины считаются от одной точки, и берётся самое сильное: иначе соседняя строка
	// искажала уже искажённое соседом, и элементы разъезжались (плейтест 2026-11-11).
	float level = -1.0;
	vec2 base = p;
	float best = 0.0;
	for (int i = 0; i < count; i++) {
		vec4 A = bodies[i * 5];
		vec4 B = bodies[i * 5 + 1];
		vec4 C = bodies[i * 5 + 2];
		vec4 D = bodies[i * 5 + 3];
		vec4 W = bodies[i * 5 + 4];
		float depth = floor(D.z * 0.5);
		if (depth != level) {
			level = depth;
			base = src;
			best = 0.0;
		}
		float m = abs(D.w);
		vec2 du = abs(base - A.xy) - A.zw;
		if (max(du.x, du.y) > m * 2.0 + 24.0) {
			continue;
		}
		// Точка берётся из искажённого места, если она внутри элемента (при сжатии там
		// проступает фон из-за края) или искажённое место внутри элемента (при растяжении
		// элемент выходит за край). Иначе кадр как есть. Плавного поля за краем нет: при сжатии
		// оно выворачивало полосу за краем зеркалом.
		vec4 clip_rect = clips[i];
		if (!inside_clip(p, clip_rect) || !inside_clip(base, clip_rect)) {
			continue;
		}
		vec2 mapped = warp(base, A, B, C, D);
		if (!inside_clip(mapped, clip_rect)) {
			continue;
		}
		// Окно поверх элемента (W, центр и полуразмер): точки кадра под окном элемент не
		// трогает и из-под окна цвет не берёт, иначе его вмятина кривила само окно.
		if (W.z > 0.0) {
			vec2 e0 = abs(p - W.xy) - W.zw;
			vec2 e1 = abs(mapped - W.xy) - W.zw;
			if (max(e0.x, e0.y) < 0.0 || max(e1.x, e1.y) < 0.0) {
				continue;
			}
		}
		float d0 = rr_sdf(base - A.xy, A.zw, C.z);
		float d1 = rr_sdf(mapped - A.xy, A.zw, C.z);
		// Сглаженная кромка (до полутора пикселей снаружи) считается элементом, иначе при
		// сжатии она оставалась призраком за краем.
		float w = max(1.0 - smoothstep(0.8, 1.8, d0), 1.0 - smoothstep(0.8, 1.8, d1));
		if (w > best) {
			best = w;
			src = mix(base, mapped, w);
		}
	}
	vec2 duv = vec2(dFdx(SCREEN_UV.x) / dFdx(UV.x), dFdy(SCREEN_UV.y) / dFdy(UV.y));
	COLOR = texture(screen_tex, SCREEN_UV + (src - p) / canvas_size * duv);
}
"""


class Body:
	var ref: WeakRef
	var radius := 16.0
	var margin := 24.0
	var ring := false
	## Насколько видимый контур выходит за прямоугольник (рамка фокуса рисуется снаружи).
	var expand := 0.0
	## Реагирует ли на курсор линзой: большим контейнерам нельзя, линза на полэкрана кривит всё.
	var hover := true
	## Сила реакции на курсор: вмятина и вздрог при наведении.
	var hover_gain := 1.0
	## Множитель отклика на рывок: карточке во весь экран нужен сильнее, иначе не видно.
	var motion_gain := 1.0
	var hovered := false
	## Бортик под элементом: искажение берёт его вместе с элементом, иначе при сжатии он двоится.
	var lift: WeakRef
	var extra := 0.0
	var depth := 0
	var clip_rect := Rect2()
	var scroll_item := false
	var render_offset_applied := false
	var ready := false
	var center := Vector2.ZERO
	var half := Vector2.ZERO
	var vel := Vector2.ZERO
	var scale := 0.0
	var scale_rate := 0.0
	## Отставание (пиксели), его скорость; пульс масштаба общий и разнонаправленный по осям.
	var lag := Vector2.ZERO
	var lag_v := Vector2.ZERO
	var r := 0.0
	var r_v := 0.0
	var q := 0.0
	var q_v := 0.0
	var lens := 0.0
	var lens_v := 0.0
	var lens_at := Vector2.ZERO
	## Наклон к курсору: цель отставания; изгибает только движение сверх него.
	var lean := Vector2.ZERO
	## Прямоугольник окон, нарисованных поверх элемента: в нём элемент кадр не искажает.
	var veto := Rect2()

	func control() -> Control:
		return ref.get_ref() as Control

	func energy() -> float:
		return lag.length() + lag_v.length() * 0.05 + (absf(r) + absf(q)) * 200.0 + (absf(r_v) + absf(q_v)) * 10.0 + lens * 200.0


var bodies: Array[Body] = []
## Окна и экраны поверх остального по порядку открытия: под верхним из них, в его
## прямоугольнике, элементы на курсор не реагируют (`Jelly.cover`, `Jelly.panel`).
var _covers: Array[WeakRef] = []
var _rect: ColorRect
var _material: ShaderMaterial
var _pressed: Body


func _init() -> void:
	layer = LAYER
	name = "JellyUi"
	_rect = ColorRect.new()
	_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var shader := Shader.new()
	shader.code = SHADER
	_material = ShaderMaterial.new()
	_material.shader = shader
	_rect.material = _material
	_rect.visible = false
	add_child(_rect)


func attach(c: Control, radius: float, margin: float, ring: bool, expand := 0.0, hover := true, hover_gain := 1.0, motion_gain := 1.0) -> void:
	for b in bodies:
		if b.control() == c:
			return
	var b := Body.new()
	b.ref = weakref(c)
	b.radius = radius
	b.margin = margin
	b.ring = ring
	b.expand = expand
	b.hover = hover
	b.hover_gain = hover_gain
	b.motion_gain = motion_gain
	# Бортик мог появиться раньше регистрации (карусель подкладывает его до `attach`).
	for child in c.get_children():
		if child is JellyLift:
			b.lift = weakref(child)
	bodies.append(b)


func add_cover(c: Control) -> void:
	for w in _covers:
		if w.get_ref() == c:
			return
	_covers.append(weakref(c))


## Верхнее окно под точкой: открытое позже лежит выше. `null`, если точка не под окном.
func _cover_at(pos: Vector2) -> Control:
	for i in range(_covers.size() - 1, -1, -1):
		var c := _covers[i].get_ref() as Control
		if c == null or not c.is_inside_tree() or not c.is_visible_in_tree():
			continue
		if (c.get_global_transform_with_canvas() * Rect2(Vector2.ZERO, c.size)).has_point(pos):
			return c
	return null


func poke(c: Control, strength: float) -> void:
	var b := _find(c)
	if b == null:
		return
	var tu := Jelly.tuning()
	b.r_v += tu.ui_poke * strength
	b.q_v += tu.ui_poke * strength * 1.4


func set_lift(c: Control, l: Node) -> void:
	var b := _find(c)
	if b != null:
		b.lift = weakref(l)


func is_hovered(c: Control) -> bool:
	var b := _find(c)
	return b != null and b.hovered


func _find(c: Control) -> Body:
	for b in bodies:
		if b.control() == c:
			return b
	return null


## Нажатие мышью сжимает верхний элемент под курсором, отпускание отпускает его с перелётом.
func _input(event: InputEvent) -> void:
	var mb := event as InputEventMouseButton
	if mb == null or mb.button_index != MOUSE_BUTTON_LEFT or not Jelly.on():
		return
	var tu := Jelly.tuning()
	if mb.pressed:
		_pressed = _top_at(mb.position)
		if _pressed != null:
			_pressed.r_v -= tu.ui_press
			_pressed.q_v += tu.ui_press * 0.5
			var l := _pressed.lift.get_ref() as JellyLift if _pressed.lift != null else null
			if l != null:
				l.press()
	elif _pressed != null:
		_pressed.r_v += tu.ui_press * 0.6
		_pressed = null


func _top_at(pos: Vector2) -> Body:
	var best: Body = null
	var cover := _cover_at(pos)
	for b in bodies:
		var c := b.control()
		if c == null or not c.is_visible_in_tree() or b.ring or not b.hover:
			continue
		# Элемент под открытым окном курсора не чувствует: только само окно и то, что в нём.
		if cover != null and c != cover and not cover.is_ancestor_of(c):
			continue
		if b.clip_rect.has_point(pos) and Rect2(b.center - b.half, b.half * 2.0).has_point(pos) and (best == null or b.depth >= best.depth):
			best = b
	return best


func _process(delta: float) -> void:
	if delta <= 0.0:
		return
	var alive: Array[Body] = []
	for b in bodies:
		if b.control() != null:
			alive.append(b)
	bodies = alive
	_covers = _covers.filter(func(w: WeakRef) -> bool: return w.get_ref() != null)
	if not Jelly.on():
		for b in bodies:
			_clear_render_offset(b)
		_rect.visible = false
		return
	var tu := Jelly.tuning()
	var mouse := get_viewport().get_mouse_position()
	var active: Array[Body] = []
	var clip_cache: Dictionary[CanvasItem, Rect2] = {}
	var viewport_rect := get_viewport().get_visible_rect()
	for b in bodies:
		var c := b.control()
		if not c.is_visible_in_tree():
			_clear_render_offset(b)
			b.ready = false
			continue
		b.clip_rect = _visible_area(c.get_parent() as CanvasItem, viewport_rect, clip_cache)
		_track(b, c, delta, tu, mouse)
		# Строка списка рисуется один раз прямо в своём контейнере. При смещении
		# края Godot открывает настоящий фон и сам отсекает карточку и её детей.
		if b.scroll_item:
			if b.energy() > 0.15:
				_apply_render_offset(b, c, tu)
			else:
				_clear_render_offset(b)
			continue
		if b.energy() > 0.15 and b.clip_rect.has_area() and b.clip_rect.intersects(
				Rect2(b.center - b.half, b.half * 2.0 + Vector2.DOWN * b.extra).grow(b.margin)):
			b.veto = _veto_of(c)
			# Целиком под окном: искажать нечего.
			if not b.veto.encloses(Rect2(b.center - b.half, b.half * 2.0).grow(VETO_GROW)):
				active.append(b)
	active.sort_custom(func(a: Body, b: Body) -> bool: return a.depth < b.depth)
	if active.size() > MAX_BODIES:
		active.resize(MAX_BODIES)
	_upload(active, tu)


func _track(b: Body, c: Control, delta: float, tu: JellyTuning, mouse: Vector2) -> void:
	var xf := c.get_global_transform_with_canvas()
	var rect := xf * Rect2(Vector2.ZERO, c.size)
	# Бортик входит в область искажения, но не в движение: его рост не рывок.
	var l := b.lift.get_ref() as JellyLift if b.lift != null else null
	# С запасом на кадр: бортик обновляется после слоя и при нажатии быстро меняется.
	b.extra = (l.spring.value + absf(l.spring.velocity) * delta + 1.0) * xf.get_scale().y if l != null and l.visible else 0.0
	var center := rect.get_center()
	var half := rect.size / 2.0 + Vector2.ONE * b.expand
	var scale := maxf(half.length(), 1.0)
	if not b.ready or center.distance_to(b.center) > 600.0:
		b.ready = true
		b.center = center
		b.half = half
		b.scale = scale
		b.vel = Vector2.ZERO
		b.scale_rate = 0.0
		b.depth = _depth(c)
		b.scroll_item = _in_scroll(c)
		return
	var vel := (center - b.center) / delta
	var rate := (scale - b.scale) / delta / scale
	# Рывок отдаётся телу долей скорости: элемент отстаёт и потом догоняет с качанием.
	b.lag_v -= (vel - b.vel) * tu.ui_inertia * b.motion_gain
	b.r_v -= (rate - b.scale_rate) * tu.ui_scale_inertia
	b.q_v -= (rate - b.scale_rate) * tu.ui_scale_inertia * 0.6
	b.vel = vel
	b.scale_rate = rate
	b.center = center
	b.half = half
	b.scale = scale
	var hovered := b.hover and not b.ring and Rect2(center - half, half * 2.0).has_point(mouse) and _top_at(mouse) == b
	var lean := Vector2.ZERO
	if hovered and not b.hovered:
		# Курсор заехал: элемент вздрагивает.
		b.r_v -= tu.ui_poke * 0.5 * b.hover_gain
		b.q_v += tu.ui_poke * 0.4 * b.hover_gain
	b.hovered = hovered
	if hovered:
		lean = (mouse - center) * tu.ui_lean
		b.lens_at = (mouse - center).clamp(-half, half)
	var subs := 2
	var dt := delta / subs
	for i in subs:
		b.lean = lean
		b.lag_v += ((lean - b.lag) * tu.ui_stiffness - b.lag_v * tu.ui_damping) * dt
		b.lag += b.lag_v * dt
		b.r_v += (-b.r * tu.ui_stiffness - b.r_v * tu.ui_damping) * dt
		b.r += b.r_v * dt
		b.q_v += (-b.q * tu.ui_stiffness * 1.3 - b.q_v * tu.ui_damping) * dt
		b.q += b.q_v * dt
		b.lens_v += (((tu.ui_hover_lens * b.hover_gain if hovered else 0.0) - b.lens) * 200.0 - b.lens_v * 26.0) * dt
		b.lens += b.lens_v * dt
	var cap := 0.2 * minf(half.x, half.y) * minf(b.motion_gain, 1.5)
	if b.lag.length() > cap:
		b.lag = b.lag.normalized() * cap
	b.r = clampf(b.r, -0.15, 0.15)
	b.q = clampf(b.q, -0.15, 0.15)
	b.lens = maxf(b.lens, 0.0)


static func _in_scroll(c: Control) -> bool:
	var parent := c.get_parent() as CanvasItem
	while parent != null:
		if parent is ScrollContainer:
			return true
		parent = parent.get_parent() as CanvasItem
	return false


## Меняем только отрисовку, чтобы контейнер и пружина измеряли исходную раскладку.
func _apply_render_offset(b: Body, c: Control, tu: JellyTuning) -> void:
	var half := b.half.max(Vector2.ONE)
	var pulse := Vector2(b.r + b.q, b.r - b.q).clamp(-Vector2.ONE * POKE_PX / half, Vector2.ONE * POKE_PX / half)
	var stretch := Vector2.ONE + b.lag.abs() / half * tu.ui_stretch
	var scales := (Vector2.ONE + pulse) * stretch / Vector2(sqrt(stretch.y), sqrt(stretch.x))
	var xf := c.get_global_transform_with_canvas()
	var offset := xf.affine_inverse().basis_xform(b.lag * tu.ui_bend)
	c.offset_transform_scale = scales
	c.offset_transform_position = offset
	c.offset_transform_enabled = true
	b.render_offset_applied = true


func _clear_render_offset(b: Body) -> void:
	if b.render_offset_applied:
		b.control().offset_transform_enabled = false
		b.render_offset_applied = false


func _upload(active: Array[Body], tu: JellyTuning) -> void:
	_rect.visible = not active.is_empty()
	if active.is_empty():
		return
	var data := PackedVector4Array()
	data.resize(MAX_BODIES * 5)
	var clips := PackedVector4Array()
	clips.resize(MAX_BODIES)
	for i in active.size():
		var b := active[i]
		# Вздрог масштабом не дальше `POKE_PX` у края: на широкой строке те же проценты сдвигали
		# края и текст на десятки пикселей (плейтест 2026-11-11, «Полный экран»).
		var px := (b.q + b.r) * b.half.x
		var py := (b.r - b.q) * b.half.y
		px = clampf(px, -POKE_PX, POKE_PX)
		py = clampf(py, -POKE_PX, POKE_PX)
		var forward := Transform2D(Vector2(1.0 + px / maxf(b.half.x, 1.0), 0.0), Vector2(0.0, 1.0 + py / maxf(b.half.y, 1.0)), Vector2.ZERO)
		# Вытягивание только по осям, каждое со сжатием поперёк: по диагонали прямоугольник
		# выглядел бы перекошенным, а не мармеладным.
		var ex := absf(b.lag.x) / maxf(b.half.x, 1.0) * tu.ui_stretch
		var ey := absf(b.lag.y) / maxf(b.half.y, 1.0) * tu.ui_stretch
		var sx := (1.0 + ex) / sqrt(1.0 + ey)
		var sy := (1.0 + ey) / sqrt(1.0 + ex)
		forward = Transform2D(Vector2(sx, 0.0), Vector2(0.0, sy), Vector2.ZERO) * forward
		var inv := forward.affine_inverse()
		# Изгиб по главной оси движения.
		var dyn := b.lag - b.lean
		var bend := Vector2(dyn.x, 0.0) if absf(dyn.x) > absf(dyn.y) else Vector2(0.0, dyn.y)
		bend *= tu.ui_bend
		data[i * 5] = Vector4(b.center.x, b.center.y + b.extra / 2.0, b.half.x, b.half.y + b.extra / 2.0)
		data[i * 5 + 1] = Vector4(inv.x.x, inv.y.x, inv.x.y, inv.y.y)
		# Линза с минусом: курсор не приближает, а вминает элемент.
		data[i * 5 + 2] = Vector4(bend.x, bend.y, minf(b.radius + b.expand, minf(b.half.x, b.half.y)), -b.lens)
		# z: глубина вдвое плюс признак рамки фокуса (шейдер группирует соседей по глубине).
		data[i * 5 + 3] = Vector4(b.lens_at.x, b.lens_at.y, b.depth * 2.0 + (1.0 if b.ring else 0.0), b.margin)
		clips[i] = Vector4(b.clip_rect.position.x, b.clip_rect.position.y, b.clip_rect.end.x, b.clip_rect.end.y)
		var vc := b.veto.get_center()
		var vh := b.veto.size / 2.0
		data[i * 5 + 4] = Vector4(vc.x, vc.y, vh.x, vh.y) if b.veto.has_area() else Vector4(0.0, 0.0, -1.0, -1.0)
	_material.set_shader_parameter("clips", clips)
	_material.set_shader_parameter("bodies", data)
	_material.set_shader_parameter("count", active.size())
	_material.set_shader_parameter("canvas_size", get_viewport().get_visible_rect().size)


## Общий прямоугольник окон (`_covers`), нарисованных поверх `c`: чужих, не вложенных в него
## и идущих позже по порядку отрисовки. С запасом на сглаженный край и бортик окна снизу.
func _veto_of(c: Control) -> Rect2:
	var out := Rect2()
	for w in _covers:
		var cover := w.get_ref() as Control
		if cover == null or cover == c or not cover.is_inside_tree() or not cover.is_visible_in_tree():
			continue
		if c.is_ancestor_of(cover) or not _drawn_after(cover, c):
			continue
		var xf := cover.get_global_transform_with_canvas()
		var rect := (xf * Rect2(Vector2.ZERO, cover.size)).grow(VETO_GROW)
		for child in cover.get_children():
			var l := child as JellyLift
			if l != null and l.visible:
				rect.size.y += l.spring.value * xf.get_scale().y
		out = rect if not out.has_area() else out.merge(rect)
	return out


## Рисуется ли `a` поверх `b`: слой холста выше, а в одном слое позже в дереве (потомок позже
## предка). `z_index` не учитывается: окна им не пользуются.
static func _drawn_after(a: Node, b: Node) -> bool:
	var la := _layer_of(a)
	var lb := _layer_of(b)
	if la != lb:
		return la > lb
	var pa := _chain(a)
	var pb := _chain(b)
	for i in mini(pa.size(), pb.size()):
		if pa[i] != pb[i]:
			return pa[i].get_index(true) > pb[i].get_index(true)
	return pa.size() > pb.size()


static func _layer_of(n: Node) -> int:
	while n != null:
		if n is CanvasLayer:
			return (n as CanvasLayer).layer
		n = n.get_parent()
	return 0


## Предки узла от корня дерева до него самого.
static func _chain(n: Node) -> Array[Node]:
	var out: Array[Node] = []
	while n != null:
		out.append(n)
		n = n.get_parent()
	out.reverse()
	return out


## Карточки одного списка разделяют область отсечения; пересчитываем её при каждом кадре прокрутки.
static func _visible_area(parent: CanvasItem, viewport_rect: Rect2, cache: Dictionary[CanvasItem, Rect2]) -> Rect2:
	if parent == null:
		return viewport_rect
	if cache.has(parent):
		return cache[parent]
	var rect := _visible_area(parent.get_parent() as CanvasItem, viewport_rect, cache)
	if parent is Control and parent.clip_contents:
		rect = rect.intersection(parent.get_global_transform_with_canvas() * Rect2(Vector2.ZERO, parent.size))
	cache[parent] = rect
	return rect


static func _depth(c: Node) -> int:
	var d := 0
	var n := c.get_parent()
	while n != null:
		d += 1
		n = n.get_parent()
	return d
