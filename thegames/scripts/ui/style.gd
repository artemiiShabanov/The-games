class_name Style
extends RefCounted
## Единая точка визуального кода в коде: токены из `docs/STYLE.md`. Цвета, размеры шрифта,
## радиусы, отступы, геометрия, фабрики стилей и тема оболочки. Сцены и скрипты берут
## значения отсюда и не держат своих литералов. Правка STYLE.md тянет правку здесь.

# --- Палитра --------------------------------------------------------------------------------

## База оболочки в двух видах (2026-12-07): светлая везде, тёмная на время разработки релиза
## (спринты, проверка игры, багфикс), чтобы эта часть игры читалась как отдельный режим.
## Переключает `set_dark`; токены ниже это текущие значения, экраны берут их при сборке, а
## то, что рисуется каждый кадр (мини-игры), подхватывает сразу. Порядок в массивах: `bg`,
## `surface`, `surface-2`, `ink`, `ink-2`, `ink-3`.
const LIGHT_BASE: Array[Color] = [Color("#F4F1EC"), Color("#FFFFFF"), Color("#ECE8E1"), Color("#1C1B19"),
		Color("#6F6A62"), Color("#A8A39A")]
const DARK_BASE: Array[Color] = [Color("#151412"), Color("#23211E"), Color("#34312C"), Color("#F4F1EC"),
		Color("#ADA79D"), Color("#716C63")]
## Проба стиля «терминал» для разработки релиза (2026-12-07, не решение): зелёный фосфор на
## чёрном, моноширинный шрифт, прямые углы с тонкой рамкой, без мармелада. `dev_style` выбирает
## его вместо тёмной базы; смысловые цвета и акценты свои, терминальные, палитра игрока в
## нём не участвует. Порядок цветов как в `LIGHT_BASE`, `_raw` и `_raw_accents`.
const TERMINAL_DEFAULT_ACCENT := Color("#FFE3A7")
const TERMINAL_BASE: Array[Color] = [Color("#030604"), Color("#070D08"), Color("#0F1F12"), Color("#6CFF8E"),
		Color("#3BB25A"), Color("#1F6B34")]
const TERMINAL_COLORS: Array[Color] = [Color("#4DE8E0"), Color("#6CFF8E"), Color("#B8FF6C"), Color("#FF5468"),
		Color("#FFB627"), Color("#FF8A3C")]
const TERMINAL_ACCENTS: Array[Color] = [Color("#FFB627"), Color("#4DE8E0"), Color("#FF5468"), Color("#E8FFE8"),
		Color("#C77DFF")]
const DEV_STYLES: Array[String] = ["тёмный", "терминал"]  # i18n: skip
## Стиль разработки релиза: номер в `DEV_STYLES`.
static var dev_style := 0
static var terminal_accent := TERMINAL_DEFAULT_ACCENT
## Светлый фон оболочки вне зависимости от режима: пиксельная студия и дебаг-меню.
const PAPER := Color("#F4F1EC")
const STUDIO_INK := Color("#1E2A4A")
static var dark := false
static var BG := Color("#F4F1EC")
## Плотная (плейтест 2026-11-11): все панели непрозрачные, студия сквозь них не просвечивает.
static var SURFACE := Color("#FFFFFF")
static var SURFACE_SOLID := Color("#FFFFFF")
static var SURFACE_2 := Color("#ECE8E1")
static var INK := Color("#1C1B19")
static var INK_2 := Color("#6F6A62")
static var INK_3 := Color("#A8A39A")
## Смысловые цвета и акценты палитры как есть, до подстройки под тёмный режим: `focus`,
## `money`, `success`, `danger`, `accent`, `bug`.
static var _raw: Array[Color] = [Color("#006EB8"), Color("#1A7444"), Color("#00B49B"), Color("#7E1E2A"),
		Color("#CB2F43"), Color("#C16B27")]
static var _raw_accents: Array[Color] = [Color("#CB2F43"), Color("#1C4286"), Color("#A6A159"), Color("#E2B540"),
		Color("#78CDD0")]
## На тёмном цвет не темнее этой яркости (HSV) и чуть менее насыщен: тёмно-синий и бордовый
## палитры на тёмной карточке не читались бы.
const DARK_MIN_VALUE := 0.85
const DARK_SATURATION := 0.82
## Смысловые цвета и акценты мини-игр приходят из палитры, которую игрок выбирает в настройках
## (`UiPalette`, `resources/palettes/`, 2026-11-17); база выше общая для всех палитр. Значения
## здесь это палитра по умолчанию «Бумага» до `use_palette`.
static var FOCUS := Color("#006EB8")
static var MONEY := Color("#1A7444")
static var SUCCESS := Color("#00B49B")
static var DANGER := Color("#7E1E2A")
static var BUG := Color("#C16B27")
## Фирменный красный лампы Studio Running (2026-11-18): главная кнопка экрана, лампа, хэштеги,
## активная вкладка, метки. Не значит «плохо»: для этого `DANGER`.
static var ACCENT := Color("#CB2F43")
## Подложки пилюль последствий (концепт `06-meta-event`, #63): плюс, минус, ограничение.
## Светлые тона `money`, `danger`, `focus`, считаются из палитры.
static var TINT_PLUS := tint(MONEY)
static var TINT_MINUS := tint(DANGER)
static var TINT_LOCK := tint(FOCUS)
static var TINT_ACCENT := tint(ACCENT)

const PALETTE_DIR := "res://resources/palettes/"
## Порядок палитр в настройках; первая по умолчанию.
const PALETTE_IDS: Array[StringName] = [&"paper", &"fog", &"lacquer", &"contrast"]
static var palette: UiPalette


## Светлая подложка того же тона для пилюли с текстом этого цвета.
static func tint(c: Color) -> Color:
	return c.lerp(SURFACE_SOLID, 0.8 if dark else 0.88)


## Тёмный режим оболочки на время разработки релиза. Тема окна перестраивается сразу; уже
## собранные экраны остаются как были, поэтому переключать на границе экранов.
static func set_dark(on: bool) -> void:
	if dark == on:
		return
	dark = on
	_apply()
	_refresh_theme()


static func _refresh_theme() -> void:
	# Автолоад по имени узла, не по глобальному имени: в скриптах без автолоадов его нет.
	var tree := Engine.get_main_loop() as SceneTree
	var theme_node := tree.root.get_node_or_null(^"UiTheme") if tree != null else null
	if theme_node != null and theme_node.is_inside_tree() and theme_node.is_node_ready():
		theme_node.call(&"apply")


static func set_terminal_accent(color: Color) -> void:
	color.a = 1.0
	if color == terminal_accent:
		return
	terminal_accent = color
	if terminal():
		_apply()
		_refresh_theme()


## Вариант фосфора для оболочки. Цвета игровых фигур и предупреждений имеют свою палитру.
static func terminal_base() -> Array[Color]:
	if terminal_accent == TERMINAL_BASE[3]:
		return TERMINAL_BASE
	var colors: Array[Color] = []
	for i in TERMINAL_BASE.size():
		var base := TERMINAL_BASE[i]
		var saturation := clampf(terminal_accent.s * base.s / TERMINAL_BASE[3].s, 0.0, 1.0)
		var value := base.v if i < 3 else base.v * terminal_accent.v
		colors.append(Color.from_hsv(terminal_accent.h, saturation, value))
	return colors


## Идёт ли сейчас разработка в стиле «терминал».
static func terminal() -> bool:
	return dark and dev_style == 1


## Сменить стиль разработки; если разработка идёт, перекрашивает сразу.
static func set_dev_style(i: int) -> void:
	i = clampi(i, 0, DEV_STYLES.size() - 1)
	if dev_style == i:
		return
	dev_style = i
	if dark:
		dark = false
		set_dark(true)


## Цвет палитры под текущий режим: на тёмном подтянут до `DARK_MIN_VALUE`.
static func _lit(c: Color) -> Color:
	if not dark or c.v >= DARK_MIN_VALUE:
		return c
	return Color.from_hsv(c.h, c.s * DARK_SATURATION, DARK_MIN_VALUE, c.a)


## Раскладывает базу режима и цвета палитры по токенам.
static func _apply() -> void:
	var base := (terminal_base() if dev_style == 1 else DARK_BASE) if dark else LIGHT_BASE
	BG = base[0]
	SURFACE = base[1]
	SURFACE_SOLID = base[1]
	SURFACE_2 = base[2]
	INK = base[3]
	INK_2 = base[4]
	INK_3 = base[5]
	FOCUS = _lit(_raw[0])
	MONEY = _lit(_raw[1])
	SUCCESS = _lit(_raw[2])
	DANGER = _lit(_raw[3])
	ACCENT = _lit(_raw[4])
	BUG = _lit(_raw[5])
	TINT_PLUS = tint(MONEY)
	TINT_MINUS = tint(DANGER)
	TINT_LOCK = tint(FOCUS)
	TINT_ACCENT = tint(ACCENT)
	for i in mini(accents.size(), _raw_accents.size()):
		accents[i] = _lit(_raw_accents[i])
	if terminal():
		FOCUS = TERMINAL_COLORS[0]
		MONEY = TERMINAL_COLORS[1]
		SUCCESS = TERMINAL_COLORS[2]
		DANGER = TERMINAL_COLORS[3]
		ACCENT = TERMINAL_COLORS[4]
		BUG = TERMINAL_COLORS[5]
		for i in mini(accents.size(), TERMINAL_ACCENTS.size()):
			accents[i] = TERMINAL_ACCENTS[i]
		TINT_PLUS = tint(MONEY)
		TINT_MINUS = tint(DANGER)
		TINT_LOCK = tint(FOCUS)
		TINT_ACCENT = tint(ACCENT)


static func load_palette(id: StringName) -> UiPalette:
	var path := PALETTE_DIR + String(id) + ".tres"
	if not ResourceLoader.exists(path):
		path = PALETTE_DIR + String(PALETTE_IDS[0]) + ".tres"
	return load(path) as UiPalette


## Раскладывает палитру по токенам. Тему окна перестраивает `UiTheme.apply()`; то, что
## рисуется каждый кадр (мини-игры), подхватывает сразу, остальное при следующей сборке экрана.
static func use_palette(id: StringName) -> void:
	var p := load_palette(id)
	if p == null:
		return
	palette = p
	_raw.assign([p.focus, p.money, p.success, p.danger, p.accent, p.bug])
	if p.accents.size() > 0:
		_raw_accents.assign(Array(p.accents))
		accents.assign(Array(p.accents))
	_apply()


## Имя акцента словом в среднем роде («синее») для правил «Реши».
static func accent_name(i: int) -> String:
	if palette == null or palette.accent_names.is_empty():
		return ""
	return Lang.t(palette.accent_names[wrapi(i, 0, palette.accent_names.size())])


## Притенение студии фоном под карточкой, экраном или окном (плейтест 2026-11-11).
const STUDIO_DIM := Color(0.11, 0.1, 0.09, 0.2)
const STUDIO_DIM_SECONDS := 0.3
## Тень над студией на время разработки релиза и время, за которое она стягивается к центру.
const FOCUS_SHADE := Color(0.05, 0.047, 0.043, 0.8)
const FOCUS_SECONDS := 0.7
## Вход в разработку после конструктора (2026-12-07): долгое погружение с гулом и дрожью.
## Доли его длины: к `FOCUS_DIVE_CLOSE` тень закрыта, на `FOCUS_DIVE_HIT` удар гула и конец
## дрожи; дрожь экрана до `FOCUS_DIVE_SHAKE_PX` пикселей, название игры кеглем `FOCUS_DIVE_FONT`.
const FOCUS_DIVE_SECONDS := 2.6
const FOCUS_DIVE_CLOSE := 0.6
const FOCUS_DIVE_HIT := 0.82
const FOCUS_DIVE_SHAKE_PX := 7.0
const FOCUS_DIVE_FONT := 96

## Виды прокачки (плейтест 2026-11-11, #79): технология, жанр, возможность по `UpgradeDef.Kind`.
## Цвет вида: полоса сверху карточки и текст пилюли; подложка пилюли светлая того же тона.
## Не пересекаются со смысловыми `money`, `danger`, `bug`, `focus`.
const KIND_COLORS: Array[Color] = [Color("#6A4CE0"), Color("#D99A0B"), Color("#1F9488")]
const KIND_TINTS: Array[Color] = [Color("#ECE7FC"), Color("#FBF0D6"), Color("#DCF1EE")]


static func kind_color(kind: int) -> Color:
	return KIND_COLORS[clampi(kind, 0, KIND_COLORS.size() - 1)]


static func kind_tint(kind: int) -> Color:
	return KIND_TINTS[clampi(kind, 0, KIND_TINTS.size() - 1)]


## Акценты мини-игр a1..a5 из палитры (`use_palette`); здесь «Бумага» по умолчанию.
static var accents: Array[Color] = [Color("#CB2F43"), Color("#1C4286"), Color("#A6A159"), Color("#E2B540"), Color("#78CDD0")]


static func accent(i: int) -> Color:
	return accents[wrapi(i, 0, accents.size())]


# --- Типографика, размеры при 1080p ----------------------------------------------------------

const FONT_VERB := 140
const FONT_H1 := 56
const FONT_H2 := 32
const FONT_BODY := 24
const FONT_CAPTION := 18
const LINE_HEIGHT_BODY := 1.4

# --- Геометрия -----------------------------------------------------------------------------

const SCREEN := Vector2i(1920, 1080)
const GRID := 8
const R_CARD := 24
const R_CTL := 16
const R_PILL := 999
const GAP_CARDS := 24
const PAD_CARD := 32
const EDGE := 96
const CARD_SIZE := Vector2(260, 190)
const CAROUSEL_WIDTH := 1200
const ESTIMATE_WIDTH := 500
const FEED_WIDTH := 880
const PEEK := 60
const BUTTON_HEIGHT := 72
## Карточка спринта поверх студии: отступы по бокам EDGE, сверху под шапку, снизу под
## пилюли подсказок (2026-11-18 карточка поднята: было 112 и 72).
const SPRINT_CARD_TOP := 80
const SPRINT_CARD_BOTTOM := 104
## Отступ пилюль подсказок от низа экрана: посередине поля под карточкой с её толщиной.
const HINTS_BOTTOM := 28
const PILL_HEIGHT := 40
## Середина шапки над карточкой спринта: пилюли названия слева и точек справа.
const HEADER_Y := 40

# --- Фокус и движение ------------------------------------------------------------------------

const FOCUS_WIDTH := 3
const FOCUS_OFFSET := 6
const FOCUS_SCALE := 1.06
const FOCUS_MOVE_SECONDS := 0.12
const SCREEN_SLIDE_PX := 24
const CARD_RISE_SECONDS := 0.3
const CARD_DROP_SECONDS := 0.24
const SWITCH_SECONDS := 0.24
const SHAKE_PX := 4
const DIM_LOCKED := 0.4
## Лампа «в эфире» из логотипа Studio Running (`RunningLamp`): радиус, ширина ореола, период
## дыхания и яркость в самой тусклой точке.
const LAMP_RADIUS := 7.0
const LAMP_HALO := 6.0
const LAMP_BREATH_SECONDS := 2.4
const LAMP_DIM := 0.4
## Толщина карточки экрана и модальной карточки вместо тени (мармелад, 2026-11-09).
const CARD_THICKNESS := 6.0


# --- Шрифт чисел и формат денег ---------------------------------------------------------------

static var _mono: Font


## Моноширинный системный шрифт для смет и чисел (STYLE: до выбора своего шрифта).
static func mono_font() -> Font:
	if _mono == null:
		var f := SystemFont.new()
		f.font_names = PackedStringArray(["Menlo", "Monaco", "Consolas", "DejaVu Sans Mono", "monospace"])
		f.font_weight = 700
		f.subpixel_positioning = TextServer.SUBPIXEL_POSITIONING_DISABLED
		_mono = f
	return _mono


## «$ 12 000»: группы по три через тонкий пробел, минус перед знаком доллара; на английском
## «$12,000» и «−$12,000» (2026-11-18).
static func format_money(n: int) -> String:
	var digits := str(absi(n))
	var out := ""
	var count := 0
	for i in range(digits.length() - 1, -1, -1):
		out = digits[i] + out
		count += 1
		if count % 3 == 0 and i > 0:
			out = ("," if Lang.english() else " ") + out
	if Lang.english():
		return ("−$" if n < 0 else "$") + out
	return ("− $ " if n < 0 else "$ ") + out


## Цена покупки: «бесплатно» вместо «$ 0» (жанры и технологии с 2026-11-17).
static func format_price(n: int) -> String:
	return Lang.t("бесплатно") if n == 0 else format_money(n)


# --- Фабрики стилей ------------------------------------------------------------------------

## Плоская заливка с радиусом и, если задан цвет рамки, рамкой толщины `FOCUS_WIDTH` снаружи.
static func flat(color: Color, radius: int, border: Color = Color.TRANSPARENT, pad: int = 10) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = color
	sb.set_corner_radius_all(radius if not terminal() else 0)
	sb.set_content_margin_all(pad)
	# Терминал: тёмные плашки без скруглений в тонкой зелёной рамке.
	if terminal() and border.a <= 0.0 and color.a > 0.5 and color.get_luminance() < 0.2:
		sb.set_border_width_all(2)
		sb.border_color = INK_3
	if border.a > 0.0:
		sb.set_border_width_all(FOCUS_WIDTH)
		sb.border_color = border
		sb.set_expand_margin_all(FOCUS_WIDTH)
	return sb


## Рамка фокуса по STYLE: снаружи объекта, зазор `FOCUS_OFFSET`, радиус объекта плюс зазор.
static func focus_ring(object_radius: int) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.draw_center = false
	sb.set_border_width_all(FOCUS_WIDTH)
	sb.border_color = FOCUS
	sb.set_corner_radius_all(object_radius + FOCUS_OFFSET if not terminal() else 0)
	sb.set_expand_margin_all(FOCUS_OFFSET + FOCUS_WIDTH)
	return sb


## Карточка: белая подложка, без тени (мармелад: от фона отделяет толщина `JellyLift`).
static func card(solid := false) -> StyleBoxFlat:
	return flat(SURFACE_SOLID if solid else SURFACE, R_CARD, Color.TRANSPARENT, PAD_CARD)


## Карточка внутри белой карточки (смета, прокачка): `surface-2`, без тени.
static func inner_card() -> StyleBoxFlat:
	return flat(SURFACE_2, R_CARD, Color.TRANSPARENT, PAD_CARD)


## Тема оболочки: применяется к корневому окну автолоадом `UiTheme`, все Control наследуют.
## Ховера нет: hover равен normal. Пока без шрифта: гротеск выбирается отдельно.
static func make_theme() -> Theme:
	var t := Theme.new()
	t.default_font_size = FONT_BODY
	# Жирный скруглённый гротеск (мармелад, 2026-11-09).
	t.default_font = Jelly.fun_font(700)

	t.set_color("font_color", "Label", INK)
	t.set_color("font_color", "RichTextLabel", INK)
	t.set_color("default_color", "RichTextLabel", INK)

	var btn := flat(INK, R_CTL, Color.TRANSPARENT, 16)
	var btn_pressed := flat(INK_2, R_CTL, Color.TRANSPARENT, 16)
	var btn_disabled := flat(SURFACE_2, R_CTL, Color.TRANSPARENT, 16)
	t.set_stylebox("normal", "Button", btn)
	t.set_stylebox("hover", "Button", btn)
	t.set_stylebox("pressed", "Button", btn_pressed)
	t.set_stylebox("disabled", "Button", btn_disabled)
	t.set_stylebox("focus", "Button", focus_ring(R_CTL))
	t.set_color("font_color", "Button", SURFACE_SOLID)
	t.set_color("font_hover_color", "Button", SURFACE_SOLID)
	t.set_color("font_pressed_color", "Button", SURFACE_SOLID)
	t.set_color("font_focus_color", "Button", SURFACE_SOLID)
	t.set_color("font_disabled_color", "Button", INK_3)
	t.set_font_size("font_size", "Button", 28)

	t.set_stylebox("panel", "PanelContainer", card())
	t.set_stylebox("panel", "Panel", card())

	var field := flat(SURFACE_2, R_CTL, Color.TRANSPARENT, 12)
	t.set_stylebox("normal", "LineEdit", field)
	t.set_stylebox("focus", "LineEdit", focus_ring(R_CTL))
	t.set_color("font_color", "LineEdit", INK)
	t.set_color("font_placeholder_color", "LineEdit", INK_3)
	t.set_color("caret_color", "LineEdit", INK)

	t.set_stylebox("slider", "HSlider", flat(SURFACE_2, 4, Color.TRANSPARENT, 0))
	t.set_stylebox("grabber_area", "HSlider", flat(FOCUS, 4, Color.TRANSPARENT, 0))
	t.set_stylebox("grabber_area_highlight", "HSlider", flat(FOCUS, 4, Color.TRANSPARENT, 0))

	t.set_stylebox("panel", "PopupMenu", flat(SURFACE_SOLID, R_CTL, Color.TRANSPARENT, 8))
	t.set_stylebox("hover", "PopupMenu", flat(SURFACE_2, 8, Color.TRANSPARENT, 6))
	t.set_color("font_color", "PopupMenu", INK)
	t.set_color("font_hover_color", "PopupMenu", INK)
	return t
