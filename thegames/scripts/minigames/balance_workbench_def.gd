extends MinigameDef

## Номинал, масть, направленный множитель (1 — без эффекта), уровень карты.
@export var cards: Array[Vector4i] = []
@export var opening_hand := 4
@export var chain_limit := 16
@export var suit_percent := 160
@export var value_percent := 200
@export var redraw_seconds := 2.0
@export var review_seconds := 1.35
@export var thresholds := PackedInt32Array([48, 96, 156, 224])
@export var hard_thresholds := PackedInt32Array([56, 114, 185, 265])
