extends SubViewportContainer
## 3D-грани под экранной разметкой редактора. Лицевая плоскость совпадает с координатами UI.

const UNIT := 0.01
const RECESS := Vector2(0.58, 0.78)

var _surface := ImmediateMesh.new()
var _glass := ImmediateMesh.new()
var _solid_material := StandardMaterial3D.new()
var _glass_material := StandardMaterial3D.new()
var _solid_open := false
var _glass_open := false
var _camera: Camera3D
var _fitted := Vector2.ZERO


func _ready() -> void:
	stretch = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	for material in [_solid_material, _glass_material]:
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		material.vertex_color_use_as_albedo = true
		material.cull_mode = BaseMaterial3D.CULL_DISABLED
	_glass_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	var world := SubViewport.new()
	world.own_world_3d = true
	world.transparent_bg = true
	world.msaa_3d = Viewport.MSAA_2X
	add_child(world)
	for mesh in [_surface, _glass]:
		var instance := MeshInstance3D.new()
		instance.mesh = mesh
		world.add_child(instance)
	_camera = Camera3D.new()
	_camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	_camera.keep_aspect = Camera3D.KEEP_HEIGHT
	world.add_child(_camera)
	_camera.make_current()


func begin_frame() -> void:
	if _fitted != size:
		_fitted = size
		_camera.size = maxf(size.y * UNIT, 0.1)
		_camera.position = Vector3(size.x / 2.0, -size.y / 2.0, 2500.0) * UNIT
	_surface.clear_surfaces()
	_glass.clear_surfaces()
	_solid_open = false
	_glass_open = false


func end_frame() -> void:
	if _solid_open:
		_surface.surface_end()
	if _glass_open:
		_glass.surface_end()


func plate(rect: Rect2, face: Color, depth: float, z: float) -> void:
	var a := rect.position
	var b := Vector2(rect.end.x, a.y)
	var c := rect.end
	var d := Vector2(a.x, c.y)
	if depth > 0.0:
		var recess := RECESS * depth
		_quad(_point(b, z), _point(b + recess, z - depth), _point(c + recess, z - depth), _point(c, z),
				_shade(face, 0.46))
		_quad(_point(d, z), _point(c, z), _point(c + recess, z - depth), _point(d + recess, z - depth),
				_shade(face, 0.31))
	_quad(_point(a, z), _point(b, z), _point(c, z), _point(d, z), face)


func _shade(face: Color, amount: float) -> Color:
	return Color(face.lerp(Style.BG, amount), face.a)


func _point(pos: Vector2, z: float) -> Vector3:
	return Vector3(pos.x, -pos.y, z) * UNIT


func _quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, tint: Color) -> void:
	var mesh := _surface
	if tint.a < 0.999:
		mesh = _glass
		if not _glass_open:
			_glass.surface_begin(Mesh.PRIMITIVE_TRIANGLES, _glass_material)
			_glass_open = true
	elif not _solid_open:
		_surface.surface_begin(Mesh.PRIMITIVE_TRIANGLES, _solid_material)
		_solid_open = true
	for vertex: Vector3 in [a, b, c, a, c, d]:
		mesh.surface_set_color(tint)
		mesh.surface_add_vertex(vertex)
