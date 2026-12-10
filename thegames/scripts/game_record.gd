class_name GameRecord
extends Resource
## Запись игры студии, спека `docs/specs/demos.md`: конфигурация релиза, сид уровня демки,
## список багов и результаты спринтов. Ресурс, чтобы сохраняться вместе с забегом.

@export var title := ""
@export var genre: Game.Genre = Game.Genre.PLATFORMER
@export var tech: Game.Tech = Game.Tech.BIT8
@export var setting: Game.Setting = Game.Setting.PIRATES
## Сид уровня демки: плейтест, лента и галерея показывают один уровень.
@export var seed: int = 0
@export var bug_ids: Array[StringName] = []
## Записи прежней версии исключали бесплатную партию из качества релиза.
@export var arcade_slot := -1
@export var sprint_results: Array[bool] = []
## Франшиза: номер части (1 новая игра), ремейк и родитель для сиквела и ремейка (#24).
@export var part := 1
@export var remake := false
@export var parent: GameRecord
## Отклик на релиз (спека успеха); хвост тикает между релизами.
@export var score: ReleaseScore
## Из вставок (#66): доля с хвоста (сумма долей, не больше `MetaTuning.max_tail_share`) и кому,
## хвост продан (больше не платит), бонусы к отклику этой игры.
@export var tail_share := 0.0
@export var share_to: PackedStringArray = []
@export var tail_sold := false
@export var bonus_critics := 0.0
@export var bonus_streamers := 0.0
@export var bonus_sales := 0.0
## Лента релиза собрана (#78): репутация за релиз и «ветеран» на тот момент, чтобы главный экран
## забега собрал ту же ленту заново.
@export var feed_built := false
@export var feed_rep := 0.0
@export var feed_veteran := false
## После релиза (#133): ставка на критиков (-1 нет, 0 разнесут, 1 сойдёт, 2 полюбят) и то,
## что волны отклика уже досмотрены до критиков (ставка закрыта, при продолжении слота волны
## показываются сразу).
@export var bet := -1
@export var bet_done := false
## Кадр демки с плейтеста (галерея, плейтест 2026-11-11): PNG в `user://`, пусто без кадра.
@export var shot := ""
## Кадры плейтеста для оборота обложки (`docs/specs/cover.md`): первый это `shot`.
@export var shots := PackedStringArray()
## Обложка коробки (`CoverData`): словарь простых значений; пусто, пока игрок её не собрал.
@export var cover := {}
## Картинка готовой коробки для галереи и карточки игры: PNG в `user://`, пусто без окна.
@export var cover_shot := ""
## Стоимость разработки (#139): достижение «Сладкая жизнь» сверяет её с первой неделей продаж.
@export var cost := 0


static func create(genre_: Game.Genre, tech_: Game.Tech, seed_: int, title_ := "", setting_ := Game.Setting.PIRATES) -> GameRecord:
	var r := GameRecord.new()
	r.genre = genre_
	r.tech = tech_
	r.setting = setting_
	r.seed = seed_
	r.title = title_
	return r


func add_bug(id: StringName) -> void:
	if not bug_ids.has(id):
		bug_ids.append(id)


func has_bug(id: StringName) -> bool:
	return bug_ids.has(id)


func add_sprint(success: bool) -> void:
	sprint_results.append(success)


## Имя франшизы: название первой части.
func franchise_title() -> String:
	var r := self
	while r.parent != null and not r.remake:
		r = r.parent
	return r.title


## Качество игры: успехи / спринты (спека мини-игр).
func quality() -> float:
	if sprint_results.is_empty():
		return 0.0
	var ok := 0
	var counted := 0
	for i in sprint_results.size():
		if i == arcade_slot:
			continue
		counted += 1
		if sprint_results[i]:
			ok += 1
	return float(ok) / maxi(1,counted)


func _to_string() -> String:
	return "%s (%s × %s, сид %d, баги %s, качество %.2f)" % [  # i18n: skip
		title, Game.genre_name(genre), Game.tech_name(tech), seed, bug_ids, quality()]
