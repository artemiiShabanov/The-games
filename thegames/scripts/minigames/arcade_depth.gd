extends "res://scripts/minigames/workbench_depth.gd"
## Общая ортографическая сцена аркад. Экранные координаты передних граней совпадают с вводом.

func setup(game: Minigame) -> void:
	var board := ColorRect.new()
	board.color = Style.BG
	board.mouse_filter = Control.MOUSE_FILTER_IGNORE
	board.show_behind_parent = true
	game.add_child(board)
	board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	board.draw.connect(func() -> void:
		for x in range(0,int(board.size.x),48):
			board.draw_line(Vector2(x,0),Vector2(x,board.size.y),Color(Style.INK,0.07))
		for y in range(0,int(board.size.y),48):
			board.draw_line(Vector2(0,y),Vector2(board.size.x,y),Color(Style.INK,0.07))
		if game.def.id != &"runner":
			board.draw_string(Style.mono_font(),Vector2(24,38),game.tr(game.def.verb).to_upper(),HORIZONTAL_ALIGNMENT_LEFT,-1,24,Style.INK))
	show_behind_parent = true
	game.add_child(self)
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func prism(points: PackedVector2Array, tint: Color, depth: float, z := 0.0) -> void:
	var triangles := Geometry2D.triangulate_polygon(points)
	for i in range(0,triangles.size(),3):
		var a := _point(points[triangles[i]],z)
		var b := _point(points[triangles[i+1]],z)
		var c := _point(points[triangles[i+2]],z)
		_quad(a,b,c,c,tint)
	for i in points.size():
		var a := points[i]
		var b := points[(i+1)%points.size()]
		_quad(_point(a,z),_point(b,z),_point(b+RECESS*depth,z-depth),_point(a+RECESS*depth,z-depth),
				_shade(tint,0.25+0.38*absf((b-a).normalized().x)))


func arc_band(center: Vector2, radius: float, width: float, start: float, span: float, ink: Color, depth: float) -> void:
	var count := maxi(2,ceili(absf(span)*12))
	var outer := radius+width/2
	var inner := radius-width/2
	var recess := RECESS*depth
	for i in count:
		var u := Vector2.from_angle(start+span*i/count)
		var v := Vector2.from_angle(start+span*(i+1)/count)
		var a := center+u*outer
		var b := center+v*outer
		var c := center+v*inner
		var d := center+u*inner
		_quad(_point(a,0),_point(b,0),_point(c,0),_point(d,0),ink)
		_quad(_point(a,0),_point(b,0),_point(b+recess,-depth),_point(a+recess,-depth),_shade(ink,0.48))
		_quad(_point(c,0),_point(d,0),_point(d+recess,-depth),_point(c+recess,-depth),_shade(ink,0.60))
		if i == 0:
			_quad(_point(d,0),_point(a,0),_point(a+recess,-depth),_point(d+recess,-depth),_shade(ink,0.32))
		if i == count-1:
			_quad(_point(b,0),_point(c,0),_point(c+recess,-depth),_point(b+recess,-depth),_shade(ink,0.32))


func orb(center: Vector2, radius: float, ink: Color, spin: float) -> void:
	var base := _point(center,0)
	var light := Vector3(-0.45,0.65,0.8).normalized()
	for row in 9:
		var lo := -PI/2+PI*row/9
		var hi := lo+PI/9
		for col in 18:
			var a := TAU*col/18+spin
			var b := a+TAU/18
			var u := Vector3(cos(lo)*cos(a),sin(lo),cos(lo)*sin(a))
			var v := Vector3(cos(lo)*cos(b),sin(lo),cos(lo)*sin(b))
			var w := Vector3(cos(hi)*cos(b),sin(hi),cos(hi)*sin(b))
			var x := Vector3(cos(hi)*cos(a),sin(hi),cos(hi)*sin(a))
			var normal := (u+v+w+x).normalized()
			if normal.dot(_camera.basis.z) < -0.24:
				continue
			var tint := Style.BG.lerp(ink,0.28+0.72*maxf(0,normal.dot(light)))
			var r := radius*UNIT
			_quad(base+u*r,base+v*r,base+w*r,base+x*r,tint)


func aim_at_lane(anchor: Vector2) -> void:
	var axes := Basis(Vector3.UP, deg_to_rad(20)) * Basis(Vector3.RIGHT, deg_to_rad(-20))
	_camera.basis = axes
	var offset := anchor - size / 2
	_camera.position = _point(anchor, 0) + axes.z * 25 - axes.x * offset.x * UNIT + axes.y * offset.y * UNIT


func projected(pos: Vector2) -> Vector2:
	return _camera.unproject_position(_point(pos, 0)) * size / Vector2(_camera.get_viewport().size)


func block(rect: Rect2, face: Color, depth: float, z: float, back_offset := Vector2.ZERO) -> void:
	var corners := [rect.position, Vector2(rect.end.x,rect.position.y), rect.end, Vector2(rect.position.x,rect.end.y)]
	for i in 4:
		var a: Vector2 = corners[i]
		var b: Vector2 = corners[(i+1)%4]
		var side := face.lightened(0.23) if i == 0 else _shade(face,0.36)
		_quad(_point(a,z),_point(b,z),_point(b+back_offset,z-depth),_point(a+back_offset,z-depth),side)
	_quad(_point(corners[0],z),_point(corners[1],z),_point(corners[2],z),_point(corners[3],z),face)


## Tile the face between successive vertex heights. Even/odd crossings leave the
## aperture empty for concave profiles as well as convex ones.
func aperture(hole: PackedVector2Array, bounds: Rect2, face: Color, rim: Color, z: float, depth: float) -> void:
	var heights: Array[float] = [bounds.position.y,bounds.end.y]
	for p in hole:
		heights.append(p.y)
	heights.sort()
	for row in range(1, heights.size()):
		var top := heights[row-1]
		var bottom := heights[row]
		if bottom-top < 0.0001:
			continue
		var mid := (top+bottom)/2
		var crossings: Array[Vector2] = [Vector2.ONE*bounds.position.x,Vector2.ONE*bounds.end.x]
		for i in hole.size():
			var a := hole[i]
			var b := hole[(i+1)%hole.size()]
			if mid <= minf(a.y,b.y) or mid >= maxf(a.y,b.y):
				continue
			var slope := (b.x-a.x)/(b.y-a.y)
			crossings.append(Vector2(a.x+(top-a.y)*slope,a.x+(bottom-a.y)*slope))
		crossings.sort_custom(func(a: Vector2,b: Vector2) -> bool: return a.x+a.y < b.x+b.y)
		for j in range(0,crossings.size()-1,2):
			var left := crossings[j]
			var right := crossings[j+1]
			_quad(_point(Vector2(left.x,top),z),_point(Vector2(right.x,top),z),
					_point(Vector2(right.y,bottom),z),_point(Vector2(left.y,bottom),z),face)
	var outside := PackedVector2Array([bounds.position,Vector2(bounds.end.x,bounds.position.y),bounds.end,Vector2(bounds.position.x,bounds.end.y)])
	for contour: PackedVector2Array in [hole,outside]:
		for i in contour.size():
			var a := contour[i]
			var b := contour[(i+1)%contour.size()]
			var side := _shade(rim,0.15+0.40*absf((b-a).normalized().x))
			_quad(_point(a,z),_point(b,z),_point(b+RECESS*depth,z-depth),_point(a+RECESS*depth,z-depth),side)
