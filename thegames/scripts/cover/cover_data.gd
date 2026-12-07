class_name CoverData
extends RefCounted
## Обложка коробки игры (`docs/specs/cover.md`) словарём из простых значений, чтобы пережить
## сохранение слота и профиля (`GameRecord.cover`, `GalleryEntry.cover`):
##
##   case: "#hex"                                  цвет пластика коробки
##   front, back: {color, color2: "#hex", fx: int, art: имя} фон стороны, эффект (`FX_NAMES`)
##                                                 и картинка из игры для эффекта «Из игры»
##   title: {font, color, style, x, y, size, rot}  название на лицевой, x и y в долях лица
##   stickers: [{id, side, x, y, size, rot, style}] стикеры: `id` из `CoverStickers.ids_for`
##   shots: [путь, путь]                           кадры плейтеста в двух окнах оборота
##
## На продажи обложка не влияет. Копирайт студии и окна кадров на обороте не убираются.

enum Side { FRONT, BACK }

const FX_NAMES: Array[String] = ["Цвет", "Градиент", "Полосы", "Точки", "Лучи", "Блёстки", "Голограмма", "Фольга", "Из игры"]
## Эффект «Из игры»: фоном картинка из ассетов игры, имя в `art` стороны (`CoverStickers.backgrounds`).
const FX_ART := 8
## Стиль стикера и названия.
const STYLE_NAMES: Array[String] = ["Без обводки", "Белая обводка", "Тёмная обводка", "Тень"]
## Все восемь это начертания шрифта оболочки Nunito (2026-12-07; системные «с засечками»,
## «машинка», «от руки» сняты: рядом с интерфейсом выглядели чужими).
const FONT_NAMES: Array[String] = ["Жирный", "Лёгкий", "Наклонный", "Узкий", "Широкий", "Ровный", "Плакат", "Строчный"]
const SHOT_SLOTS := 2

static var _fonts: Dictionary[int, Font] = {}


static func tuning() -> CoverTuning:
	return CoverTuning.get_default()


static func palette() -> Array[Color]:
	return tuning().colors


static func hex(c: Color) -> String:
	return "#" + c.to_html(false)


static func color(d: Dictionary, key: String, fallback := Color.WHITE) -> Color:
	var v: Variant = d.get(key, null)
	return Color.from_string(v, fallback) if v is String else fallback


## Номер цвета в палитре, ближайший к `c`.
static func palette_index(c: Color) -> int:
	var best := 0
	var best_d := INF
	var colors := palette()
	for i in colors.size():
		var d := Vector3(colors[i].r - c.r, colors[i].g - c.g, colors[i].b - c.b).length_squared()
		if d < best_d:
			best_d = d
			best = i
	return best


static func side(cover: Dictionary, s: int) -> Dictionary:
	var key := "front" if s == Side.FRONT else "back"
	if not cover.get(key) is Dictionary:
		cover[key] = {"color": hex(palette()[10]), "color2": hex(palette()[8]), "fx": 0}
	return cover[key]


static func title(cover: Dictionary) -> Dictionary:
	if not cover.get("title") is Dictionary:
		cover["title"] = {"font": 0, "color": hex(Color.WHITE), "style": 2, "x": 0.5, "y": 0.2, "size": 1.0, "rot": 0.0}
	return cover["title"]


static func stickers(cover: Dictionary) -> Array:
	if not cover.get("stickers") is Array:
		cover["stickers"] = []
	return cover["stickers"]


static func shots(cover: Dictionary) -> Array:
	if not cover.get("shots") is Array:
		cover["shots"] = []
	var list: Array = cover["shots"]
	while list.size() < SHOT_SLOTS:
		list.append("")
	return list


## Шрифт названия по номеру из `FONT_NAMES`. Свой файл в проекте один (Nunito), остальное его
## начертания и системные шрифты с запасными именами.
static func font(i: int) -> Font:
	i = posmod(i, FONT_NAMES.size())
	if _fonts.has(i):
		return _fonts[i]
	var f: Font
	match i:
		0:
			f = Jelly.fun_font(900)
		1:
			var v := _nunito(300)
			v.spacing_glyph = 3
			f = v
		2:
			var v := _nunito(800)
			v.variation_transform = Transform2D(Vector2(1, 0), Vector2(0.24, 1), Vector2.ZERO)
			f = v
		3:
			var v := _nunito(900)
			v.variation_transform = Transform2D(Vector2(0.68, 0), Vector2(0, 1), Vector2.ZERO)
			f = v
		4:
			var v := _nunito(800)
			v.variation_transform = Transform2D(Vector2(1.28, 0), Vector2(0, 1), Vector2.ZERO)
			v.spacing_glyph = 2
			f = v
		5:
			var v := _nunito(600)
			v.spacing_glyph = 1
			f = v
		6:
			var v := _nunito(1000)
			v.variation_transform = Transform2D(Vector2(0.82, 0), Vector2(0, 1), Vector2.ZERO)
			v.spacing_glyph = -1
			f = v
		_:
			var v := _nunito(900)
			v.spacing_glyph = -2
			f = v
	_fonts[i] = f
	return f


## Копия начертания Nunito под свои сдвиги: обёртка `FontVariation` поверх него сбрасывает
## ось жирности, и все шрифты выходили тонкими.
static func _nunito(weight: int) -> FontVariation:
	return (Jelly.fun_font(weight) as FontVariation).duplicate() as FontVariation


## Шрифты, которые набираются заглавными: тонкий вразрядку, узкий, широкий, плакат.
static func font_caps(i: int) -> bool:
	i = posmod(i, FONT_NAMES.size())
	return i == 1 or i == 3 or i == 4 or i == 6


## Название в регистре шрифта: заглавными, строчными («Строчный») или как есть.
static func font_text(i: int, text: String) -> String:
	if font_caps(i):
		return text.to_upper()
	return text.to_lower() if posmod(i, FONT_NAMES.size()) == 7 else text


## Тот же цвет на шаг светлее или темнее: второй цвет узора «тон в тон».
static func tone(c: Color, shift: float) -> Color:
	return c.darkened(shift) if c.get_luminance() > 0.35 else c.lightened(shift * 1.3)


static func _pick(rng: RandomNumberGenerator, weights: Array[float], count: int) -> int:
	var total := 0.0
	for i in mini(count, weights.size()):
		total += weights[i]
	var roll := rng.randf() * total
	for i in mini(count, weights.size()):
		roll -= weights[i]
		if roll <= 0.0:
			return i
	return 0


static func _contrast(c: Color) -> Color:
	return Color("#1C1B19") if c.get_luminance() > 0.55 else Color.WHITE


## Случайная обложка в духе оболочки (2026-12-07): одна подобранная пара «фон и цвет
## названия» из `CoverTuning.pairs`, узор тон в тон, спокойные эффекты чаще ярких, коробка
## чёрная, белая или в тон фона. Название ровно, без обводки (на картинке из игры и голограмме
## с тонкой обводкой); один крупный стикер по центру и до двух мелких, без сильных наклонов.
## `ids` это стикеры игры (`CoverStickers.ids_for`), `shot_paths` снятые кадры, `arts` фоны из
## игры (`CoverStickers.backgrounds`): с ними среди эффектов выпадает и «Из игры».
static func random(rng: RandomNumberGenerator, ids: PackedStringArray, shot_paths: PackedStringArray,
		arts := PackedStringArray()) -> Dictionary:
	var tune := tuning()
	var colors := palette()
	var cover := {}
	var pair := tune.pairs[rng.randi_range(0, tune.pairs.size() - 1)] if not tune.pairs.is_empty() else Vector2i(0, 1)
	var bg := colors[clampi(pair.x, 0, colors.size() - 1)]
	var ink := colors[clampi(pair.y, 0, colors.size() - 1)]
	var fx := _pick(rng, tune.fx_weights, FX_ART + 1 if not arts.is_empty() else FX_ART)
	# Градиент уходит дальше по светлоте, узоры едва отличаются от фона.
	var second := tone(bg, tune.tone_shift * (2.2 if fx == 1 else 1.0))
	var case_roll := rng.randf()
	cover["case"] = hex(Color("#1C1B19") if case_roll < 0.45 else (colors[0] if case_roll < 0.7 else bg.darkened(0.3)))
	cover["front"] = {"color": hex(bg), "color2": hex(second), "fx": fx}
	# Оборот спокойнее лицевой: тот же цвет, без коллекционных эффектов.
	cover["back"] = {"color": hex(bg), "color2": hex(second), "fx": fx if fx <= 3 else 0}
	if not arts.is_empty():
		cover["front"]["art"] = arts[rng.randi_range(0, arts.size() - 1)]
		cover["back"]["art"] = arts[rng.randi_range(0, arts.size() - 1)]
	var busy := fx == FX_ART or fx == 6
	cover["title"] = {
		"font": rng.randi_range(0, FONT_NAMES.size() - 1),
		"color": hex(ink if not busy else _contrast(bg)),
		"style": 0 if not busy else (2 if _contrast(bg).get_luminance() > 0.5 else 1),
		"x": 0.5, "y": rng.randf_range(0.16, 0.2),
		"size": rng.randf_range(1.0, 1.2), "rot": 0.0,
	}
	var list: Array = []
	if not ids.is_empty():
		var style := 0 if not busy else 1
		list.append({"id": ids[0], "side": Side.FRONT, "x": 0.5, "y": rng.randf_range(0.58, 0.62),
				"size": rng.randf_range(1.8, 2.1), "rot": 0.0, "style": style})
		for k in rng.randi_range(0, 2):
			var id := ids[rng.randi_range(0, ids.size() - 1)]
			var left := k % 2 == 0
			list.append({"id": id, "side": Side.FRONT,
					"x": rng.randf_range(0.16, 0.24) if left else rng.randf_range(0.76, 0.84),
					"y": rng.randf_range(0.44, 0.8), "size": rng.randf_range(0.55, 0.8),
					"rot": snappedf(rng.randf_range(-8.0, 8.0), 0.5), "style": style})
		list.append({"id": ids[rng.randi_range(0, ids.size() - 1)], "side": Side.BACK,
				"x": rng.randf_range(0.2, 0.8), "y": rng.randf_range(0.74, 0.8),
				"size": rng.randf_range(0.6, 0.8), "rot": 0.0, "style": style})
	cover["stickers"] = list
	var picked: Array = []
	for k in SHOT_SLOTS:
		picked.append(shot_paths[k % shot_paths.size()] if not shot_paths.is_empty() else "")
	cover["shots"] = picked
	return cover


## Обложка записи по умолчанию: случайная от сида игры, одна и та же при каждом вызове.
static func default_for(record: GameRecord) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([record.seed, record.title, "cover"])
	return random(rng, CoverStickers.ids_for(record.genre, record.tech), record.shots,
			CoverStickers.backgrounds(record.genre, record.tech))
