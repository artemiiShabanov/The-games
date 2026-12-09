extends SubViewportContainer
## Куб со счётом и пиксельные частицы в отдельном 3D-слое карточного редактора.

const EDGE := 1.55
const PIXEL_LIFE := 0.48
const SPIN_TIME := 0.32

class Pixel:
	var mesh: MeshInstance3D
	var velocity: Vector3
	var age := 0.0
	var inward := false

var _world: SubViewport
var _cube: Node3D
var _shell := StandardMaterial3D.new()
var _positive := StandardMaterial3D.new()
var _negative := StandardMaterial3D.new()
var _pixel_mesh := BoxMesh.new()
var _label: Label3D
var _pixels: Array[Pixel] = []
var _spin_left := 0.0
var _yaw_from := -0.5
var _yaw_to := -0.5
var _flash_ink := Color.WHITE


func _ready() -> void:
	stretch = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_world = SubViewport.new()
	_world.own_world_3d = true
	_world.transparent_bg = true
	_world.msaa_3d = Viewport.MSAA_2X
	add_child(_world)
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 3.25
	_world.add_child(camera)
	camera.position = Vector3(0, 1.15, 5)
	camera.look_at(Vector3.ZERO)
	camera.make_current()

	_cube = Node3D.new()
	_world.add_child(_cube)
	_cube.rotation.y = _yaw_to
	var glass := BoxMesh.new()
	glass.size = Vector3.ONE * EDGE
	_shell.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_shell.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_shell.albedo_color = Color(Style.accent(1), 0.17)
	_add_mesh(_cube, glass, _shell)
	var border := StandardMaterial3D.new()
	border.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	border.albedo_color = Style.accent(1).lerp(Style.INK, 0.4)
	_add_mesh(_cube, _wire_cube(), border)

	_label = Label3D.new()
	_label.font = Style.mono_font()
	_label.font_size = 88
	_label.pixel_size = 0.008
	_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_label.no_depth_test = true
	_label.outline_modulate = Style.BG
	_label.outline_size = 15
	_label.modulate = Style.INK
	_label.text = "0"
	_world.add_child(_label)
	_pixel_mesh.size = Vector3.ONE * 0.05
	_positive.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_positive.albedo_color = Style.SUCCESS
	_negative.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_negative.albedo_color = Style.DANGER


func update_total(label: String, delta: float, crossed: bool, bonus := false) -> void:
	_label.text = label
	_label.pixel_size = minf(0.008, 0.027 / maxf(label.length(), 1))
	_flash_ink = Style.DANGER if delta < 0.0 else (Style.SUCCESS if crossed else Style.accent(1))
	_spin_left = SPIN_TIME
	_yaw_from = wrapf(_cube.rotation.y, -PI, PI)
	_yaw_to = _yaw_from + (signf(delta) if delta != 0.0 else 1.0) * (PI if crossed or bonus else PI / 2.0)
	if Options.motion:
		_spawn_pixels(delta, crossed, bonus)


func step(delta: float) -> void:
	_spin_left = maxf(_spin_left - delta, 0.0)
	var beat := _spin_left / SPIN_TIME
	if Options.motion:
		_cube.rotation.y = lerpf(_yaw_from, _yaw_to, ease(1.0 - beat, 0.33))
	else:
		_cube.rotation.y = -0.5
	_shell.albedo_color = Color(Style.accent(1).lerp(_flash_ink, beat), 0.17 + beat * 0.32)
	_label.modulate = Style.INK.lerp(_flash_ink, beat * 0.68)
	for i in range(_pixels.size() - 1, -1, -1):
		var pixel := _pixels[i]
		pixel.age += delta
		if pixel.age >= PIXEL_LIFE:
			pixel.mesh.queue_free()
			_pixels.remove_at(i)
			continue
		pixel.mesh.position += pixel.velocity * delta
		if not pixel.inward:
			pixel.velocity.y -= delta * 2.2
		pixel.mesh.rotation += Vector3(4, 6, 2) * delta
		pixel.mesh.scale = Vector3.ONE * (1.0 - 0.8 * pixel.age / PIXEL_LIFE)


func _spawn_pixels(delta: float, crossed: bool, bonus: bool) -> void:
	var count := clampi(4 + roundi(absf(delta) * 0.65) + int(crossed) * 9 + int(bonus) * 15, 4, 52)
	for i in count:
		var ray := Vector3(cos(i * 2.4), sin(i * 2.4), sin(i * 1.3) * 0.4)
		var pixel := Pixel.new()
		pixel.inward = delta < 0.0
		pixel.mesh = _add_mesh(_world, _pixel_mesh, _negative if pixel.inward else _positive)
		var reach := 1.36 if pixel.inward else 0.66
		pixel.mesh.position = ray * reach
		pixel.velocity = ray * (-2.85 if pixel.inward else 1.3 + (i % 5) * 0.24 + float(bonus) * 0.48)
		_pixels.append(pixel)


func _add_mesh(parent: Node, mesh: Mesh, paint: Material) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.material_override = paint
	parent.add_child(instance)
	return instance


func _wire_cube() -> ArrayMesh:
	var wire := SurfaceTool.new()
	wire.begin(Mesh.PRIMITIVE_LINES)
	var half := EDGE / 2.0 + 0.005
	for i in 8:
		var corner := Vector3(half if i & 1 else -half,
				half if i & 2 else -half, half if i & 4 else -half)
		for axis in 3:
			if i & (1 << axis):
				continue
			var other := corner
			other[axis] += half * 2.0
			wire.add_vertex(corner)
			wire.add_vertex(other)
	return wire.commit()
