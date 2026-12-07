extends Node
## Автолоад `UiTheme`: вешает тему оболочки из `Style.make_theme()` на корневое окно, так
## что каждый Control в проекте наследует её без своих .tres. Перестроить после смены
## палитры: `UiTheme.apply()`. Заодно следит, мышь или клавиатура сейчас у игрока
## (`GameInput.note`).


func _ready() -> void:
	# Настройки игры (#81): шины звука, окно, движение, подписи; первым делом на старте.
	Options.boot()
	apply()
	# Последнее устройство ввода для пилюль (#83): сигнал окна видит событие до того, как его
	# съест какой-нибудь экран.
	get_tree().root.window_input.connect(GameInput.note)
	# Ручки мармелада общие для всех сцен; Debug готов только после своего `_ready`.
	Jelly.register_debug.call_deferred()
	_register_debug.call_deferred()


func apply() -> void:
	get_tree().root.theme = Style.make_theme()


## Строки развёртки поверх кадра в стиле «терминал» (проба 2026-12-07): тёмные линии через
## три пикселя и затемнение к углам. Только пока идёт разработка.
const SCAN_SHADER := """
shader_type canvas_item;
render_mode unshaded;

void fragment() {
	float line = step(0.66, fract(FRAGCOORD.y / 3.0));
	vec2 d = UV - vec2(0.5);
	float vignette = smoothstep(0.35, 0.9, length(d * vec2(1.0, 0.8))) * 0.55;
	COLOR = vec4(vec3(0.0), clamp(line * 0.22 + vignette, 0.0, 1.0));
}
"""
var _scan: ColorRect


func _process(_delta: float) -> void:
	var want := Style.terminal()
	if _scan == null:
		if not want:
			return
		var layer := CanvasLayer.new()
		layer.layer = 95
		add_child(layer)
		_scan = ColorRect.new()
		_scan.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_scan.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var shader := Shader.new()
		shader.code = SCAN_SHADER
		var mat := ShaderMaterial.new()
		mat.shader = shader
		_scan.material = mat
		layer.add_child(_scan)
	_scan.visible = want


## Палитра в дебаг-меню (раздел «Оболочка»): то же, что строка «Палитра» в настройках.
func _register_debug() -> void:
	var ids: Array = []
	for id in Style.PALETTE_IDS:
		ids.append(String(id))
	Debug.add_choice(&"Оболочка", "Палитра", ids, func() -> String: return String(Options.palette),
			_set_palette, true)
	SalesGrade.register_debug()
	# Проба стиля разработки (2026-12-07): «тёмный» или «терминал».
	Debug.add_choice(&"Оболочка", "Стиль разработки", Style.DEV_STYLES,  # i18n: skip
			func() -> String: return Style.DEV_STYLES[Style.dev_style],
			func(v: String) -> void: Style.set_dev_style(maxi(Style.DEV_STYLES.find(v), 0)), true)


func _set_palette(v: String) -> void:
	Options.palette = StringName(v)
	Options.apply()
