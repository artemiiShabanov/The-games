class_name CardFrame
extends PanelContainer
## Большая карточка поверх студии (STYLE: отступы 96 по бокам, 112 сверху под шапку, 72
## снизу; без тени, с толщиной снизу): в ней идут спринты и демки (решения 2026-11-05 и 2026-11-06). Всплывает снизу за
## `CARD_RISE_SECONDS` с перелётом, уезжает вниз за `CARD_DROP_SECONDS`; `Debug.skip_cards`
## сводит анимации к одному кадру. Содержимое кладётся в `content`, размер которого равен
## внутренней области карточки.

const TERMINAL_REFRESH_SECONDS := 0.18

var content: Control
var shown := false
var terminal_window := false
## Свой прямоугольник вместо экранного (#78: панель релиза на полэкрана справа).
var rect_override := Rect2()
## Выезжать справа и уезжать вправо, а не снизу.
var from_right := false
## Выезжает слева, а не снизу (панель релиза главного экрана, релизы справа).
var from_left := false


func _init() -> void:
	add_theme_stylebox_override("panel", Style.card())
	clip_contents = true
	visible = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	content = Control.new()
	content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(content)


func _ready() -> void:
	var parent := get_parent_control()
	if parent != null:
		parent.resized.connect(layout)
	layout()
	# Мармелад: карточка тянется и пружинит при всплытии и уходе (на курсор не реагирует), от
	# фона её отделяет толщина. Бортик соседом перед ней: карточка режет содержимое
	# (`clip_contents`) и срезала бы его.
	Jelly.attach_frame(self)
	_add_lip.call_deferred()


## Отложенно: в своём `_ready` родитель ещё занят детьми и не примет соседа.
func _add_lip() -> void:
	if get_parent() != null:
		JellyLift.add_under(self, Style.R_CARD, Style.CARD_THICKNESS)


## Прямоугольник карточки на экране родителя размером `parent_size`.
static func rect_in(parent_size: Vector2) -> Rect2:
	return Rect2(Style.EDGE, Style.SPRINT_CARD_TOP, parent_size.x - 2 * Style.EDGE,
			parent_size.y - Style.SPRINT_CARD_TOP - Style.SPRINT_CARD_BOTTOM)


## Внутренняя область карточки на базовом экране `Style.SCREEN`, без отступов подложки.
static func inner_size() -> Vector2:
	return rect_in(Vector2(Style.SCREEN)).size - Vector2(2 * Style.PAD_CARD, 2 * Style.PAD_CARD)


func layout() -> void:
	var r := _rect()
	size = r.size
	position = r.position if shown else _hidden_pos(r)


func _rect() -> Rect2:
	return rect_override if rect_override.has_area() else rect_in(_parent_size())


## Внутренняя область этой карточки, без отступов подложки.
func inner() -> Vector2:
	var margin := 1 if terminal_window else Style.PAD_CARD
	return _rect().size - Vector2.ONE * (margin * 2)


## Вся карточка служит окном программы, включая прежние наружные поля.
func use_terminal_window() -> void:
	terminal_window = true
	var panel := Style.flat(Style.BG, 0, Color.TRANSPARENT, 1)
	panel.set_border_width_all(1)
	add_theme_stylebox_override("panel", panel)


## Новое окно сразу на месте, лёгкая подложка быстро растворяется.
func terminal_refresh(sound := true) -> void:
	if Debug.skip_cards:
		return
	if sound:
		var cue := MiniSfx.terminal_load()
		add_child(cue)
		cue.finished.connect(cue.queue_free)
		cue.play()
	if not Options.motion:
		return
	var overlay := ColorRect.new()
	overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay.color = Color(Style.BG, 0.64)
	content.add_child(overlay)
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var reveal := overlay.create_tween().set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	reveal.tween_property(overlay, "modulate:a", 0.0, TERMINAL_REFRESH_SECONDS)
	reveal.tween_callback(overlay.queue_free)


func _hidden_pos(r: Rect2) -> Vector2:
	if from_left:
		return Vector2(-r.size.x - Style.EDGE, r.position.y)
	return Vector2(_parent_size().x + Style.EDGE, r.position.y) if from_right else Vector2(r.position.x, _parent_size().y)


## Всплыть снизу; `sound` звук оболочки `intro`.
func raise_card(sound := true) -> void:
	var r := _rect()
	size = r.size
	visible = true
	shown = true
	if terminal_window:
		position = r.position
		terminal_refresh(sound)
		await get_tree().process_frame
		return
	if sound:
		ShellSounds.play(&"intro")
	if Debug.skip_cards:
		position = r.position
		await get_tree().process_frame
		return
	position = _hidden_pos(r)
	var tw := create_tween().set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BACK)
	tw.tween_property(self, "position", r.position, Style.CARD_RISE_SECONDS)
	await tw.finished


## Уехать вниз и скрыться.
func drop_card() -> void:
	shown = false
	if Debug.skip_cards or terminal_window:
		visible = false
		await get_tree().process_frame
		return
	var tw := create_tween().set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_CUBIC)
	tw.tween_property(self, "position", _hidden_pos(_rect()), Style.CARD_DROP_SECONDS)
	await tw.finished
	visible = false


## Тряска по горизонтали на `SHAKE_PX` (STYLE: удар при провале).
func shake_card() -> void:
	var x0 := position.x
	var tw := create_tween()
	for i in range(4):
		tw.tween_property(self, "position:x", x0 + Style.SHAKE_PX * (1 if i % 2 == 0 else -1), 0.04)
	tw.tween_property(self, "position:x", x0, 0.04)


func _parent_size() -> Vector2:
	var parent := get_parent_control()
	return parent.size if parent != null else Vector2(Style.SCREEN)
