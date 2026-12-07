class_name NewStudio
extends Control
## Экран «Новая студия» (#61, плейтест 2026-11-10), спека `docs/specs/run.md`. Та же большая
## карточка `CardFrame`, что у конструктора: слева две карусели (`CardColumns`) жанра и
## технологии, справа карточка студии на месте сметы. Пара уже разыграна (`RunState.draw_start`);
## экран её показывает прокруткой, которую запускает игрок (2026-12-06): кнопка «Разыграть жанр»
## крутит колонку жанра по нескольким кругам карточек с замедлением, затем «Разыграть
## технологию» вторую; на остановке карточка вздрагивает,
## подпись «Стартовый жанр», а остальные карточки колонки закрываются вуалью с пилюлей «закрыто»
## (2026-12-06): видно, что на старте открыта только выпавшая пара. Под колонками плашка: пока
## крутится, «Случай выбирает…», после остановки «Остальные жанры и технологии закрыты…». В
## карточке студии строки «Жанр» и «Технология» заполняются по мере остановки. Справа логотип (`StudioLogo`) и название студии (`StudioNames`),
## бюджет и кнопка «Основать студию», закрытая до конца розыгрыша; кнопка розыгрыша слева под
## колонками, а карточки неразыгранной колонки закрыты обложками «?». Ввод: R другое
## название и логотип вместе, ␣ или клик жмут кнопку (во время прокрутки ставят колонку на место). Сеттинга здесь нет: первая игра
## собирается дальше в обычном конструкторе, где открыты только выпавшие жанр и технология.

signal founded(studio_name: String, logo: StudioLogo)

const KINDS: Array[CatalogEntry.Kind] = [CatalogEntry.Kind.GENRE, CatalogEntry.Kind.TECH]
const LABELS: Array[String] = ["Жанр", "Технология"]
const STOPPED: Array[String] = ["Стартовый жанр", "Стартовая технология"]
## Плашка под колонками: что происходит, пока крутится, и что значит результат.
const NOTE_SPIN := "Случай выбирает, с чем студия начнёт"
const NOTE_DONE := "Остальные жанры и технологии закрыты до улучшений"
const NOTE_BOTTOM := 28.0
## Кнопка розыгрыша слева, под колонками; плашка стоит над ней.
const ROLL_BUTTON := Vector2(420, 80)
const ROLL_GAP := 12.0
## Сколько раз карточки каталога повторены в колонке: прокрутка идёт по кругам.
const LAPS := 4
## Время прокрутки колонки, с.
const SPIN_SECONDS: Array[float] = [1.8, 1.8]
## Кнопка, пока колонка ждёт своего нажатия.
const ROLL_NAMES: Array[String] = ["Разыграть жанр", "Разыграть технологию"]
## С какой доли прокрутки шаги колонки анимируются.
const SMOOTH_FROM := 0.55
## Ширина двух колонок: карточки того же размера, что у конструктора с тремя.
const COLUMNS_WIDTH := 760.0
const LOGO_SIZE := 220.0
const NAME_FONT := 44

var genre := Game.Genre.PLATFORMER
var tech := Game.Tech.BIT8
var cash := 0
var rng := RandomNumberGenerator.new()
var names: StudioNames
var studio_name := ""
var logo: StudioLogo
var spinning := true

var card: CardFrame
var _catalogs: Array[Catalog] = []
var _columns: CardColumns
var _start: Array[int] = []
var _target: Array[int] = []
var _done: Array[bool] = []
var _time := 0.0
## Какая колонка на очереди (0 жанр, 1 технология, 2 обе разыграны) и крутится ли она сейчас.
var _col := 0
var _rolling := false
var _logo_view: StudioLogoView
var _name_label: Label
var _button: PanelContainer
var _button_label: Label
var _button_lift: JellyLift
var _founded := false
var _note: PanelContainer
var _roll_button: PanelContainer
var _roll_label: Label
var _roll_lift: JellyLift
var _inner := Vector2.ZERO
## Обложки «?» карточек по колонкам: до розыгрыша колонки её карточек не видно.
var _covers: Array[Array] = []
var _left_width := 0.0
## Строки «Жанр» и «Технология» в карточке студии: значение появляется, когда колонка встала.
var _pair_values: Array[Label] = []


## Хозяин зовёт до добавления в дерево: выпавшая пара, бюджет, сид.
func setup(genre_: Game.Genre, tech_: Game.Tech, cash_: int, seed_: int) -> void:
	genre = genre_
	tech = tech_
	cash = cash_
	rng.seed = seed_
	names = StudioNames.load_default()
	studio_name = names.make(rng)
	logo = StudioLogo.make(names, rng)


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	if names == null:
		setup(genre, tech, cash, 1)
	_build()
	_refresh_studio(false)
	_refresh_button()
	card.raise_card()


# --- Прокрутка --------------------------------------------------------------------------------

func _process(delta: float) -> void:
	if not _rolling:
		return
	var col := _col
	_time += delta
	var p := clampf(_time / SPIN_SECONDS[col], 0.0, 1.0)
	# ease-out: быстро в начале, медленно к остановке.
	var eased := 1.0 - pow(1.0 - p, 3.0)
	var k := _start[col] + int(floor(eased * (_target[col] - _start[col])))
	if k != _columns.index[col]:
		_columns.index[col] = k
		# Пока шаги чаще анимации карточек, колонка встаёт сразу: иначе карточки ловятся
		# на полпути разного размера. На замедлении карточки плывут.
		_columns.refresh(p > SMOOTH_FROM)
		ShellSounds.play(&"tick")
	if p >= 1.0:
		_stop(col)


## Разыграть очередную колонку: сначала жанр, потом технологию, каждую своим нажатием.
func roll() -> void:
	if _rolling or _col >= KINDS.size() or _founded:
		return
	_rolling = true
	_time = 0.0
	ShellSounds.play(&"intro")
	_roll_lift.press()
	# Колонка открывается: карточки видны, пока крутятся.
	for cover: Control in _covers[_col]:
		cover.visible = false
	_refresh_button()
	_refresh_note(false)


func _stop(col: int) -> void:
	_done[col] = true
	_columns.index[col] = _target[col]
	_columns.set_caption(col, tr(STOPPED[col]))
	# На старте открыта только выпавшая карточка: остальные в колонке закрываются.
	for i in _columns.cards[col].size():
		if i != _target[col]:
			CardColumns.set_card_lock(_columns.cards[col][i] as Control, &"start")
	_columns.refresh(true)
	Jelly.poke(_columns.cards[col][_target[col]] as Control, 3.0)
	_pair_values[col].text = _pair_title(col)
	_pair_values[col].add_theme_color_override("font_color", Style.INK)
	Jelly.poke(_pair_values[col].get_parent().get_parent().get_parent() as Control, 1.0)
	ShellSounds.play(&"hit")
	# Очередь следующей колонки или конец розыгрыша.
	_rolling = false
	_col = col + 1
	spinning = _col < KINDS.size()
	_columns.focus_col = _col if spinning else -1
	_columns.refresh(true)
	if not spinning:
		ShellSounds.play(&"done")
	_refresh_button()
	_refresh_note(true)


## Название выпавшего жанра или технологии, как на карточке.
func _pair_title(col: int) -> String:
	var cat := _catalogs[col]
	var i := maxi(cat.index_of(int(genre) if col == 0 else int(tech)), 0)
	return Lang.t(cat.entries[i].title)


## Плашка под колонками: пока крутится, что происходит; после остановки, что это значит.
func _refresh_note(pop: bool) -> void:
	(_note.get_child(0) as Label).text = tr(NOTE_DONE if not spinning else NOTE_SPIN)
	_note.add_theme_stylebox_override("panel", _note_box(Style.INK_2 if spinning else Style.INK))
	_note.reset_size()
	_place_note()
	if pop:
		Jelly.poke(_note, 2.0)


## Плашка над кнопкой розыгрыша; когда розыгрыш кончен и кнопки нет, на её месте.
func _place_note() -> void:
	var lift := ROLL_BUTTON.y + ROLL_GAP if spinning else 0.0
	_note.position = Vector2((_left_width - _note.size.x) / 2.0, _inner.y - NOTE_BOTTOM - lift - _note.size.y)


func _note_box(color: Color) -> StyleBoxFlat:
	var sb := Style.flat(color, Style.R_PILL, Color.TRANSPARENT, 0)
	sb.content_margin_left = 24
	sb.content_margin_right = 24
	sb.content_margin_top = 8
	sb.content_margin_bottom = 8
	return sb


## Поставить обе колонки на выпавшее сразу (бот, пропуск).
func finish_spin() -> void:
	while spinning:
		_stop(_col)


# --- Ввод -------------------------------------------------------------------------------------

func _unhandled_input(event: InputEvent) -> void:
	# Выбор может синхронно увести экран из дерева, поэтому вьюпорт берётся заранее.
	var viewport := get_viewport()
	if _founded:
		return
	var key := event as InputEventKey
	if key != null and key.pressed and not key.echo and key.keycode == KEY_R:
		regenerate()
		MouseUi.consume(viewport)
		return
	if MouseUi.is_click(event):
		if (spinning and MouseUi.hit(_roll_button, event)) or (not spinning and MouseUi.hit(_button, event)):
			_press()
			MouseUi.consume(viewport)
		return
	if not event.is_echo() and GameInput.is_a(event):
		_press()
		MouseUi.consume(viewport)


## ␣ или клик по кнопке: разыграть очередную колонку, остановить ту, что крутится, основать.
func _press() -> void:
	if _rolling:
		_stop(_col)
	elif spinning:
		roll()
	else:
		found()


## R: другое название и другой логотип.
func regenerate() -> void:
	studio_name = names.another(studio_name, rng)
	logo = logo.another(names, rng)
	ShellSounds.play(&"tick")
	_refresh_studio(true)


func found() -> void:
	if _founded or spinning:
		return
	_founded = true
	ShellSounds.play(&"done")
	Jelly.poke(_button, -2.0)
	_button_lift.press()
	founded.emit(studio_name, logo)


# --- Построение --------------------------------------------------------------------------------

func _build() -> void:
	var header := HintPill.header(tr("Новая студия"))
	header.position = Vector2(Style.EDGE, Style.HEADER_Y - Style.PILL_HEIGHT / 2.0)
	add_child(header)
	var right := HBoxContainer.new()
	right.alignment = BoxContainer.ALIGNMENT_END
	right.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	right.offset_left = Style.EDGE
	right.offset_right = -Style.EDGE
	right.offset_top = Style.HEADER_Y - Style.PILL_HEIGHT / 2.0
	right.offset_bottom = right.offset_top + Style.PILL_HEIGHT
	right.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(right)
	var money := HintPill.header(Style.format_money(cash))
	var money_label := money.get_child(0) as Label
	money_label.add_theme_font_override("font", Style.mono_font())
	money_label.add_theme_color_override("font_color", Style.MONEY)
	right.add_child(money)

	card = CardFrame.new()
	add_child(card)
	var inner := CardFrame.inner_size()
	var left_width := inner.x - Style.ESTIMATE_WIDTH - Style.GAP_CARDS
	_left_width = left_width
	var cards: Array[Array] = []
	for col in KINDS.size():
		var cat := Catalog.load_kind(KINDS[col])
		_catalogs.append(cat)
		var column_cards: Array = []
		var column_covers: Array = []
		for lap in LAPS:
			for e in cat.entries:
				var c := Constructor.entry_card(e)
				CardColumns.inner_of(c).add_child(CardColumns.center_pill("закрыто", &"start"))
				var cover := _mystery_cover()
				c.add_child(cover)
				column_covers.append(cover)
				column_cards.append(c)
		_covers.append(column_covers)
		cards.append(column_cards)
		var n := cat.entries.size()
		var value := int(genre) if col == 0 else int(tech)
		_start.append(rng.randi_range(0, n - 1))
		_target.append((LAPS - 1) * n + maxi(cat.index_of(value), 0))
		_done.append(false)
	_columns = CardColumns.new()
	_columns.build(LABELS, cards, Vector2(COLUMNS_WIDTH, inner.y))
	_columns.position.x = (left_width - COLUMNS_WIDTH) / 2.0
	_columns.index = _start.duplicate()
	_columns.focus_col = 0
	card.content.add_child(_columns)
	_columns.refresh(false)
	_build_studio(card.content, Vector2(left_width + Style.GAP_CARDS, 0), Vector2(Style.ESTIMATE_WIDTH, inner.y))
	# Плашка поверх низа колонок, по центру под ними.
	_note = HintPill.make("")
	var note_label := _note.get_child(0) as Label
	note_label.add_theme_color_override("font_color", Style.SURFACE_SOLID)
	note_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_note.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_inner = inner
	_note.resized.connect(_place_note)
	card.content.add_child(_note)
	# Кнопка розыгрыша там же, где крутится: слева под колонками.
	_roll_button = PanelContainer.new()
	_roll_button.custom_minimum_size = ROLL_BUTTON
	_roll_button.size = ROLL_BUTTON
	_roll_button.position = Vector2((left_width - ROLL_BUTTON.x) / 2.0, inner.y - NOTE_BOTTOM - ROLL_BUTTON.y)
	_roll_button.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_roll_label = _label("", Style.FONT_H2, Style.SURFACE_SOLID)
	_roll_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_roll_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_roll_button.add_child(_roll_label)
	card.content.add_child(_roll_button)
	_roll_lift = Jelly.button(_roll_button)
	_refresh_note(false)

	var hints := HBoxContainer.new()
	hints.alignment = BoxContainer.ALIGNMENT_CENTER
	hints.add_theme_constant_override("separation", 16)
	hints.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	hints.offset_top = -(Style.PILL_HEIGHT + Style.HINTS_BOTTOM)
	hints.offset_bottom = -Style.HINTS_BOTTOM
	hints.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hints.add_child(HintPill.make("R название и логотип"))
	hints.add_child(HintPill.make(GameInput.hint(GameInput.A, tr("нажать"))))
	add_child(hints)
	MouseUi.pass_through(self)


## Обложка карточки до розыгрыша: серая с вопросом, что под ней, не видно.
func _mystery_cover() -> Panel:
	var cover := Panel.new()
	cover.add_theme_stylebox_override("panel", Style.flat(Style.SURFACE_2, Style.R_CARD, Color.TRANSPARENT, 0))
	cover.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cover.size = Style.CARD_SIZE
	var q := _label("?", 96, Style.INK_3)
	q.add_theme_font_override("font", Jelly.fun_font(800))
	q.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	q.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	q.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	cover.add_child(q)
	return cover


## Карточка студии на месте сметы: логотип, название, бюджет, кнопка.
func _build_studio(content: Control, at: Vector2, size_: Vector2) -> void:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", Style.inner_card())
	panel.position = at
	panel.size = size_
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	content.add_child(panel)
	Jelly.attach(panel, Style.R_CARD, 20.0, false, 0.0, true, 0.6)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 12)
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(column)
	column.add_child(_label("Новая студия", Style.FONT_H2, Style.INK_2))
	column.add_child(_spacer(16))
	var logo_row := HBoxContainer.new()
	logo_row.alignment = BoxContainer.ALIGNMENT_CENTER
	logo_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(logo_row)
	_logo_view = StudioLogoView.new()
	_logo_view.custom_minimum_size = Vector2(LOGO_SIZE, LOGO_SIZE)
	logo_row.add_child(_logo_view)
	column.add_child(_spacer(8))
	_name_label = _label("", NAME_FONT, Style.INK)
	_name_label.add_theme_font_override("font", Jelly.fun_font(800))
	_name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_name_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_name_label.max_lines_visible = 2
	_name_label.custom_minimum_size = Vector2(0, int(NAME_FONT * 1.3) * 2)
	_name_label.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	column.add_child(_name_label)
	var hint := _label("R другое название и логотип", Style.FONT_CAPTION, Style.INK_3)
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(hint)
	var filler := Control.new()
	filler.size_flags_vertical = Control.SIZE_EXPAND_FILL
	filler.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(filler)
	# С чем студия начинает: значения появляются, когда колонки встают.
	for col in LABELS.size():
		var row := HBoxContainer.new()
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		column.add_child(row)
		var rc := _label(LABELS[col], Style.FONT_BODY, Style.INK_2)
		rc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(rc)
		var rv := _label("…", Style.FONT_BODY, Style.INK_3)
		rv.add_theme_font_override("font", Jelly.fun_font(800))
		row.add_child(rv)
		_pair_values.append(rv)
	column.add_child(_spacer(8))
	var budget := HBoxContainer.new()
	budget.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(budget)
	var bc := _label("Бюджет", Style.FONT_H2, Style.INK)
	bc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	budget.add_child(bc)
	var bv := _label(Style.format_money(cash), Style.FONT_H2, Style.MONEY)
	bv.add_theme_font_override("font", Style.mono_font())
	budget.add_child(bv)
	column.add_child(_spacer(8))
	_button = PanelContainer.new()
	_button.custom_minimum_size = Vector2(0, Style.BUTTON_HEIGHT)
	_button.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_button_label = _label("", Style.FONT_H2, Style.SURFACE_SOLID)
	_button_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_button_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_button.add_child(_button_label)
	column.add_child(_button)
	_button_lift = Jelly.button(_button)


func _refresh_studio(animate: bool) -> void:
	_name_label.text = studio_name
	_logo_view.set_logo(logo, animate)
	if animate:
		Jelly.poke(_name_label.get_parent().get_parent() as Control, 1.0)


## Две кнопки. Слева под колонками розыгрыш: «Разыграть жанр», «Разыграть технологию», пока
## колонка крутится, серая «Выпадает…» (нажатие ставит колонку на место); после розыгрыша её
## нет. Справа «Основать студию»: закрыта, пока пара не разыграна.
func _refresh_button() -> void:
	var can_roll := spinning and not _rolling
	_roll_button.visible = spinning
	if spinning:
		_roll_label.text = "Выпадает…" if _rolling else ROLL_NAMES[_col]
		_roll_button.add_theme_stylebox_override("panel", Style.flat(Style.ACCENT if can_roll else Style.BG, Style.R_CTL, Color.TRANSPARENT, 0))
		_roll_label.add_theme_color_override("font_color", Style.SURFACE_SOLID if can_roll else Style.INK_3)
	_roll_lift.focused = can_roll
	if can_roll:
		Jelly.poke(_roll_button)
	var can_found := not spinning
	_button_label.text = "Основать студию"
	_button.add_theme_stylebox_override("panel", Style.flat(Style.ACCENT if can_found else Style.BG, Style.R_CTL, Color.TRANSPARENT, 0))
	_button_label.add_theme_color_override("font_color", Style.SURFACE_SOLID if can_found else Style.INK_3)
	_button_lift.focused = can_found
	if can_found:
		Jelly.poke(_button)


func _label(text: String, font_size: int, color: Color) -> Label:
	return CardColumns.label(text, font_size, color)


func _spacer(h: int) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(0, h)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return c
