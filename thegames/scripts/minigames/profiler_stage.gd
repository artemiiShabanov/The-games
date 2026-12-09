extends SubViewportContainer
## Одна 3D-сцена для ленты и лабиринта. Координаты интерфейса задают положения коробок на ленте.

const BELT_YAW := 10.0
const BELT_PITCH := 35.0
const MAZE_YAW := -9.0
const MAZE_PITCH := 61.0
const BELT_VIEW := 8.7
const MAZE_VIEW := 7.8
const CAMERA_DISTANCE := 16.0
const BOX_EDGE := 0.92
const BOX_CENTER_Y := BOX_EDGE / 2.0
const BOX_SIZE := Vector3.ONE * BOX_EDGE
const CELL_SIZE := 0.88
const WALL_HEIGHT := 0.37
const WALL_THICKNESS := 0.065
const PARTICLE_LIFE := 0.34
const SWITCH_INK := Color("#b998ff")

class Burst:
	var node: Node3D
	var velocities: Array[Vector3] = []
	var age := 0.0

var _viewport: SubViewport
var _camera: Camera3D
var _belt: Node3D
var _board: Node3D
var _transfer_box: Node3D
var _conveyor: Node3D
var _box_mesh: BoxMesh
var _edge_mesh: ArrayMesh
var _core_mesh: BoxMesh
var _pixel_mesh: BoxMesh
var _wall_style: StandardMaterial3D
var _floor_style: StandardMaterial3D
var _switch_tiles: Dictionary[Vector2i, MeshInstance3D] = {}
var _switch_markers: Dictionary[Vector2i, Node3D] = {}
var _exit_marker: Node3D
var _bursts: Array[Burst] = []
var _marker_clock := 0.0
var _belt_pose := Transform3D.IDENTITY
var _boxes: Array[Node3D] = []
var _belt_fade := 1.0


func _ready() -> void:
	stretch = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_viewport = SubViewport.new()
	_viewport.own_world_3d = true
	_viewport.transparent_bg = true
	_viewport.msaa_3d = Viewport.MSAA_2X
	add_child(_viewport)

	var environment := WorldEnvironment.new()
	environment.environment = Environment.new()
	environment.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.environment.ambient_light_color = Color(0.94, 0.96, 1.0)
	environment.environment.ambient_light_energy = 0.67
	_viewport.add_child(environment)
	var key := DirectionalLight3D.new()
	key.rotation_degrees = Vector3(-53, -36, 0)
	key.light_energy = 1.05
	_viewport.add_child(key)

	_camera = Camera3D.new()
	_camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	_camera.keep_aspect = Camera3D.KEEP_HEIGHT
	_viewport.add_child(_camera)
	_camera.make_current()
	_belt_pose = _camera_pose(BELT_YAW, BELT_PITCH)

	_box_mesh = _make_box_mesh(BOX_SIZE)
	_edge_mesh = _make_cube_edges(BOX_EDGE * 1.004)
	_core_mesh = _make_box_mesh(Vector3.ONE * 0.24)
	_pixel_mesh = _make_box_mesh(Vector3.ONE * 0.063)
	_belt = Node3D.new()
	_viewport.add_child(_belt)
	_conveyor = Node3D.new()
	_belt.add_child(_conveyor)
	_place_mesh(_conveyor, _make_box_mesh(Vector3(1, 0.1, 1.25)), Vector3(0, -0.07, 0), _material(Style.SURFACE))
	var rail := _make_box_mesh(Vector3(1, 0.1, 0.09))
	var rail_ink := _material(Style.INK_3.lerp(Style.SURFACE_2, 0.45))
	_place_mesh(_conveyor, rail, Vector3(0, 0.008, -0.65), rail_ink)
	_place_mesh(_conveyor, rail, Vector3(0, 0.008, 0.65), rail_ink)
	_board = Node3D.new()
	_viewport.add_child(_board)
	_board.hide()
	_transfer_box = _new_cargo(_viewport)
	_transfer_box.hide()
	view(0.0)


func prepare_belt(count: int) -> void:
	for _i in count:
		_boxes.append(_new_cargo(_belt))


func fit_conveyor(track: Rect2) -> void:
	_conveyor.position = _belt_point(track.get_center())
	_conveyor.position.y = -0.02
	_conveyor.scale.x = track.size.x * BELT_VIEW / (maxf(size.y, 1.0) * _belt_pose.basis.x.x)


func incline(point: Vector2) -> Vector2:
	var center_x := position.x + size.x / 2.0
	var slope := -_belt_pose.basis.y.x / _belt_pose.basis.x.x
	return point + Vector2(0, (point.x - center_x) * slope)


func view(reveal: float) -> void:
	_belt_fade = 1.0 - smoothstep(0.18, 0.82, reveal)
	var tilt := reveal if Options.motion else float(reveal >= 0.5)
	_camera.transform = _camera_pose(lerpf(BELT_YAW, MAZE_YAW, tilt), lerpf(BELT_PITCH, MAZE_PITCH, tilt))
	_camera.size = lerpf(BELT_VIEW, MAZE_VIEW, tilt)
	_board.visible = reveal > 0.0
	# Стены вырастают из плана, пока камера доворачивается к лабиринту.
	_board.scale.y = maxf(smoothstep(0.05, 0.9, reveal), 0.01)
	_belt.visible = _belt_fade > 0.0
	for rail in _conveyor.get_children():
		(rail as GeometryInstance3D).transparency = 1.0 - _belt_fade


func reset_belt_boxes() -> void:
	for box in _boxes:
		box.hide()


func show_box(index: int, center: Vector2, color: Color, special: bool, filled: bool, flash: float) -> void:
	var box := _boxes[index]
	box.position = _belt_point(center)
	_color_cargo(box, color, special, _belt_fade, filled, flash)
	box.show()


func build_maze(width: int, walls: Array[int], exit_cell: Vector2i, switches: Array[Vector2i]) -> void:
	for child in _board.get_children():
		_board.remove_child(child)
		child.queue_free()
	_switch_tiles.clear()
	_switch_markers.clear()
	_marker_clock = 0.0
	_wall_style = _material(Style.INK_2.lerp(Style.SURFACE_2, 0.55))
	_floor_style = _material(Style.BG.lerp(Style.INK_3, 0.20))
	var exit_style := _material(Style.SUCCESS.lerp(Style.SURFACE, 0.66), 0.19)
	var switch_style := _material(SWITCH_INK.lerp(Style.SURFACE, 0.72), 0.18)
	var tile := _make_box_mesh(Vector3(CELL_SIZE - 0.018, 0.085, CELL_SIZE - 0.018))
	var horizontal := _make_box_mesh(Vector3(CELL_SIZE + WALL_THICKNESS, WALL_HEIGHT, WALL_THICKNESS))
	var vertical := _make_box_mesh(Vector3(WALL_THICKNESS, WALL_HEIGHT, CELL_SIZE + WALL_THICKNESS))
	for y in width:
		for x in width:
			var corner := _point(Vector2(x, y), 0.0)
			var c := Vector2i(x, y)
			var center := corner + Vector3(CELL_SIZE / 2.0, -0.048, CELL_SIZE / 2.0)
			var tile_style := _floor_style
			if c == exit_cell:
				tile_style = exit_style
			elif switches.has(c):
				tile_style = switch_style
			var cell_mesh := _place_mesh(_board, tile, center, tile_style)
			if switches.has(c):
				_switch_tiles[c] = cell_mesh
				_switch_markers[c] = _marker(c, SWITCH_INK, 0.39, "↔")
			var bits := walls[y * width + x]
			if bits & 1:
				_place_mesh(_board, horizontal, corner + Vector3(CELL_SIZE / 2.0, WALL_HEIGHT / 2.0, 0.0), _wall_style)
			if bits & 8:
				_place_mesh(_board, vertical, corner + Vector3(0.0, WALL_HEIGHT / 2.0, CELL_SIZE / 2.0), _wall_style)
			if x == width - 1 and bits & 2:
				_place_mesh(_board, vertical, corner + Vector3(CELL_SIZE, WALL_HEIGHT / 2.0, CELL_SIZE / 2.0), _wall_style)
			if y == width - 1 and bits & 4:
				_place_mesh(_board, horizontal, corner + Vector3(CELL_SIZE / 2.0, WALL_HEIGHT / 2.0, CELL_SIZE), _wall_style)
	_exit_marker = _marker(exit_cell, Style.SUCCESS, 0.46, "OUT")


func _marker(cell: Vector2i, color: Color, width: float, glyph: String) -> Node3D:
	var target := Node3D.new()
	_board.add_child(target)
	target.position = _point(Vector2(cell) + Vector2(0.5, 0.5), 0.34)
	var cube := _new_cargo(target)
	cube.scale = Vector3.ONE * width / BOX_EDGE
	_color_cargo(cube, color, false, 1.0, false, 0.32)
	cube.show()
	var tag := Label3D.new()
	tag.text = glyph
	tag.font = Style.mono_font()
	tag.font_size = 28
	tag.pixel_size = 0.0085
	tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	tag.no_depth_test = true
	tag.modulate = color.lerp(Style.INK, 0.47)
	tag.outline_modulate = Style.BG
	tag.outline_size = 8
	target.add_child(tag)
	tag.position.y = 0.28
	return target


func move_maze(origin: Vector2, token: Vector2, belt_center: Vector2, reveal: float, color: Color) -> void:
	_board.position = _point(origin, 0.0)
	var goal := _point(token, BOX_CENTER_Y * 0.58)
	_transfer_box.position = _belt_point(belt_center).lerp(goal, reveal)
	if Options.motion:
		_transfer_box.position.y += sin(PI * reveal) * 1.04
	else:
		_transfer_box.position = _belt_point(belt_center) if reveal < 0.5 else goal
	_transfer_box.scale = Vector3.ONE * lerpf(1.0, 0.58, reveal)
	_transfer_box.rotation.y = sin(PI * reveal) * 0.62 if Options.motion else 0.0
	_color_cargo(_transfer_box, color, true, 1.0, false, 0.50 * (1.0 - reveal))
	_transfer_box.show()


func set_maze_mode(moves_board: bool, switches: Array[Vector2i]) -> void:
	var ink := Style.accent(0) if moves_board else Style.INK_2
	_wall_style.albedo_color = ink.lerp(Style.SURFACE_2, 0.55)
	for cell in _switch_tiles.keys():
		if not switches.has(cell):
			_switch_tiles[cell].material_override = _floor_style
			_switch_tiles.erase(cell)
			_switch_markers[cell].queue_free()
			_switch_markers.erase(cell)


func clear_transfer() -> void:
	_transfer_box.hide()


func token_screen(cell_position: Vector2) -> Vector2:
	return position + _camera.unproject_position(_point(cell_position, BOX_CENTER_Y * 0.58))


func _belt_point(center: Vector2, height := BOX_CENTER_Y) -> Vector3:
	var d := (incline(center) - position - size / 2.0) * (BELT_VIEW / maxf(size.y, 1.0))
	var ray := _belt_pose.origin + _belt_pose.basis.x * d.x - _belt_pose.basis.y * d.y
	var forward := -_belt_pose.basis.z
	return ray + forward * ((height - ray.y) / forward.y)


func _camera_pose(yaw: float, pitch: float) -> Transform3D:
	var azimuth := deg_to_rad(yaw)
	var lift := deg_to_rad(pitch)
	var at := Vector3(sin(azimuth) * cos(lift), sin(lift), cos(azimuth) * cos(lift)) * CAMERA_DISTANCE
	return Transform3D(Basis.looking_at(-at, Vector3.UP), at)


func _point(cell_position: Vector2, height: float) -> Vector3:
	return Vector3(cell_position.x * CELL_SIZE, height, cell_position.y * CELL_SIZE)


func _new_cargo(parent: Node) -> Node3D:
	var box := Node3D.new()
	parent.add_child(box)
	_place_mesh(box, _box_mesh, Vector3.ZERO, _material(Color.WHITE, 0.01))
	var edge := _material(Color.WHITE)
	edge.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_place_mesh(box, _edge_mesh, Vector3.ZERO, edge)
	_place_mesh(box, _core_mesh, Vector3.ZERO, _material(Color.WHITE, 0.45))
	box.hide()
	return box


func _color_cargo(box: Node3D, color: Color, special: bool, fade: float, filled: bool, flash: float) -> void:
	var paint := Style.SURFACE.lerp(color, 0.71 if special or filled else 0.58)
	paint = paint.lerp(color.lerp(Color.WHITE, 0.23), flash)
	var body := box.get_child(0) as MeshInstance3D
	var edge := box.get_child(1) as MeshInstance3D
	var marker := box.get_child(2) as MeshInstance3D
	var fill := 0.83 if filled else (0.57 if special else 0.40)
	_set_paint(body, paint, lerpf(fill, 0.98, flash) * fade)
	var surface := body.material_override as StandardMaterial3D
	surface.emission_energy_multiplier = flash * 0.85
	_set_paint(edge, color.lerp(Style.INK, 0.20), lerpf(0.68, 0.95, flash) * fade)
	_set_paint(marker, color, 0.85 * fade)
	marker.visible = special


func burst_at_belt(center: Vector2, color: Color) -> void:
	if not Options.motion:
		return
	var burst := Burst.new()
	burst.node = Node3D.new()
	_viewport.add_child(burst.node)
	burst.node.position = _belt_point(center)
	var paint := _material(color.lerp(Color.WHITE, 0.27), 0.35)
	paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	for i in 14:
		var ray := Vector3(cos(i * 2.4), 0.35 + (i % 5) * 0.18, sin(i * 2.4))
		_place_mesh(burst.node, _pixel_mesh, ray * BOX_EDGE * 0.38, paint)
		burst.velocities.append(ray * (2.5 + (i % 4) * 0.47))
	_bursts.append(burst)


func step_effects(delta: float) -> void:
	_marker_clock += delta
	if Options.motion and is_instance_valid(_exit_marker):
		var exit_cube := _exit_marker.get_child(0) as Node3D
		exit_cube.rotation = Vector3(0.20, _marker_clock * 2.2, 0.14)
		_exit_marker.position.y = 0.34 + sin(_marker_clock * 4.0) * 0.042
		for marker in _switch_markers.values():
			var switch_cube := marker.get_child(0) as Node3D
			switch_cube.rotation = Vector3(sin(_marker_clock * 6.0) * 0.46,
					PI / 4.0 + sin(_marker_clock * 3.0) * 0.48, 0.16)
	for i in range(_bursts.size() - 1, -1, -1):
		var burst := _bursts[i]
		burst.age += delta
		if burst.age >= PARTICLE_LIFE:
			burst.node.queue_free()
			_bursts.remove_at(i)
			continue
		for j in burst.velocities.size():
			var pixel := burst.node.get_child(j) as Node3D
			burst.velocities[j].y -= 6.0 * delta
			pixel.position += burst.velocities[j] * delta
			pixel.rotation.y += delta * 5.0
			pixel.scale = Vector3.ONE * (1.0 - 0.74 * burst.age / PARTICLE_LIFE)


func _set_paint(instance: MeshInstance3D, color: Color, fade: float) -> void:
	var material := instance.material_override as StandardMaterial3D
	material.albedo_color = Color(color, fade)
	material.emission = color
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA if fade < 0.999 else BaseMaterial3D.TRANSPARENCY_DISABLED


func _make_box_mesh(dimensions: Vector3) -> BoxMesh:
	var mesh := BoxMesh.new()
	mesh.size = dimensions
	return mesh


func _make_cube_edges(length: float) -> ArrayMesh:
	var wire := SurfaceTool.new()
	wire.begin(Mesh.PRIMITIVE_LINES)
	var half := length / 2.0
	for i in 8:
		var corner := Vector3(half if i & 1 else -half,
				half if i & 2 else -half, half if i & 4 else -half)
		for axis in 3:
			if i & (1 << axis):
				continue
			var other := corner
			other[axis] += length
			wire.add_vertex(corner)
			wire.add_vertex(other)
	return wire.commit()


func _material(color: Color, emission := 0.0) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 0.84
	if emission > 0.0:
		material.emission_enabled = true
		material.emission = color
		material.emission_energy_multiplier = emission
	return material


func _place_mesh(parent: Node3D, mesh: Mesh, point: Vector3, paint: Material) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.material_override = paint
	parent.add_child(instance)
	instance.position = point
	return instance
