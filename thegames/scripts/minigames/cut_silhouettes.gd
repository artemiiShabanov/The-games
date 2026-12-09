extends RefCounted
## Closed control cages. Two rounds of corner cutting keep deep notches open
## while rounding the lips and shoulders of each object.
const FORMS := {
	"banana": [Vector2(-5,-1),Vector2(-4,1),Vector2(-2,2),Vector2(1,2),Vector2(4,0),Vector2(5,-3),Vector2(4,-3),Vector2(3,-1),Vector2(0,0),Vector2(-3,0),Vector2(-5,-2)],
	"pear": [Vector2(-3,3),Vector2(-4,1),Vector2(-3,-1),Vector2(-1,-3),Vector2(-1,-5),Vector2(1,-5),Vector2(1,-3),Vector2(3,-1),Vector2(4,2),Vector2(2,4),Vector2(-1,4)],
	"guitar": [Vector2(-3,4),Vector2(-4,2),Vector2(-2,0),Vector2(-3,-2),Vector2(-1,-3),Vector2(-0.5,-5),Vector2(1,-5),Vector2(1,-3),Vector2(3,-2),Vector2(2,0),Vector2(4,2),Vector2(3,4),Vector2(0,5)],
	"mitten": [Vector2(-3,4),Vector2(-3,1),Vector2(-4,-2),Vector2(-3,-4),Vector2(0,-5),Vector2(2,-4),Vector2(2,-1),Vector2(3,-2),Vector2(4,-2),Vector2(4,0),Vector2(2,2),Vector2(1,4)],
	"boot": [Vector2(-4,3),Vector2(-4,-4),Vector2(-1,-4),Vector2(-1,0),Vector2(1,1),Vector2(4,1),Vector2(5,3),Vector2(3,4),Vector2(-4,4)],
	"spoon": [Vector2(-1,5),Vector2(-0.6,0),Vector2(-2,-1),Vector2(-3,-3),Vector2(-2,-5),Vector2(1,-5),Vector2(3,-3),Vector2(2,-1),Vector2(0.6,0),Vector2(1,5)],
	"horseshoe": [Vector2(-4,-3),Vector2(-2,-3),Vector2(-2,1),Vector2(0,2),Vector2(2,1),Vector2(2,-3),Vector2(4,-3),Vector2(4,2),Vector2(2,4),Vector2(-1,5),Vector2(-4,3)],
	"mushroom": [Vector2(-5,0),Vector2(-4,-2),Vector2(-1,-4),Vector2(2,-4),Vector2(5,-1),Vector2(5,0),Vector2(1,0),Vector2(2,4),Vector2(-2,4),Vector2(-1,0)],
	"leaf": [Vector2(-5,3),Vector2(-3,1),Vector2(-3,-1),Vector2(-1,-3),Vector2(2,-4),Vector2(5,-4),Vector2(4,-1),Vector2(2,2),Vector2(-1,3),Vector2(-3,2)],
	"wrench": [Vector2(-5,1),Vector2(-2,-1),Vector2(1,-2),Vector2(1,-4),Vector2(3,-5),Vector2(2,-3),Vector2(3,-2),Vector2(5,-3),Vector2(5,-1),Vector2(3,0),Vector2(1,0),Vector2(-4,3)]
}


static func make(form: String, rng: RandomNumberGenerator) -> PackedVector2Array:
	var stretch := Vector2(rng.randf_range(0.84,1.18),rng.randf_range(0.86,1.16))
	var turn := rng.randf_range(-0.65,0.65)
	var bow := rng.randf_range(-0.035,0.035)
	var mirror := -1.0 if rng.randf() < 0.5 else 1.0
	var points := PackedVector2Array()
	for p: Vector2 in FORMS[form]:
		var variant := Vector2(mirror*(p.x+bow*p.y*p.y),p.y)*stretch
		points.append(variant.rotated(turn))
	for pass_index in 3:
		var rounded := PackedVector2Array()
		for i in points.size():
			var a := points[i]
			var b := points[(i+1)%points.size()]
			rounded.append(a.lerp(b,0.25))
			rounded.append(a.lerp(b,0.75))
		points = rounded
	return points
