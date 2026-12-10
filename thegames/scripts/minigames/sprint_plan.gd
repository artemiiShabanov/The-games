class_name SprintPlan
extends RefCounted
## Упорядоченный список мини-игр релиза. Строит `SprintPlanner`.

## Старые планы и одиночные запуски не содержат событий сборки.
var manual_slot := -1


func is_arcade(slot: int) -> bool:
	return manual_slot >= 0 and slot == defs.size()-1


## Обе архивные игры используют владельца текущего релиза, независимо от метки в ресурсе.
func bug_source(slot: int, genre: Game.Genre, tech: Game.Tech) -> MinigameDef:
	if slot != manual_slot and not is_arcade(slot):
		return defs[slot]
	var owner := MinigameDef.new()
	owner.kind = MinigameDef.Kind.TECH if slot == manual_slot else MinigameDef.Kind.GENRE
	owner.genre = genre
	owner.tech = tech
	return owner


func task_name(slot: int) -> String:
	if slot == manual_slot and slot >= 0:
		return tr("Ручной прогон")
	if is_arcade(slot):
		return tr("Аркадный перерыв")
	return defs[slot].owner_name()


var defs: Array[MinigameDef] = []


func size() -> int:
	return defs.size()


func ids() -> Array[StringName]:
	var out: Array[StringName] = []
	for d in defs:
		out.append(d.id)
	return out


func _to_string() -> String:
	var parts: PackedStringArray = []
	for d in defs:
		parts.append("%s[%s]" % [d.verb, d.owner_name()])
	return " → ".join(parts)
