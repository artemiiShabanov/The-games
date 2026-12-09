extends SubViewportContainer
## Карты рендерятся в ортографическом 3D-слое. Положение привязано к полю ввода.

const UNIT := 0.01
const RATIO := 5.0 / 7.0
const THICKNESS := 0.057

class Model:
	var root: Node3D
	var face: MeshInstance3D
	var back: MeshInstance3D
	var rank: Label3D
	var value: Label3D
	var detail: Label3D
	var effect: Label3D

var _world: SubViewport
var _camera: Camera3D
var _models: Array[Model] = []
var _faces: Array[StandardMaterial3D] = []
var _back: StandardMaterial3D
var _used := 0
var _pixels: Array[MeshInstance3D] = []
var _pixels_used := 0
var _fitted := Vector2.ZERO


func _ready() -> void:
	stretch = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_world = SubViewport.new()
	_world.own_world_3d = true
	_world.transparent_bg = true
	_world.msaa_3d = Viewport.MSAA_2X
	add_child(_world)
	_camera = Camera3D.new()
	_camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	_camera.keep_aspect = Camera3D.KEEP_HEIGHT
	_world.add_child(_camera)
	_camera.make_current()


func prepare(count: int, suits: Array[Color]) -> void:
	for i in suits.size():
		var ink := suits[i]
		_faces.append(_paint(Color.WHITE, _texture(i, ink)))
	_back = _paint(Color.WHITE, _texture(3, Style.INK_3))
	var slab := BoxMesh.new()
	slab.size = Vector3(RATIO, 1, THICKNESS)
	var edge := _paint(Style.INK.lerp(Style.INK_2, 0.45))
	var skin := QuadMesh.new()
	skin.size = Vector2(RATIO, 1)
	for _i in count:
		var model := Model.new()
		model.root = Node3D.new()
		_world.add_child(model.root)
		_mesh(model.root, slab, edge)
		model.face = _mesh(model.root, skin, _faces[0])
		model.face.position.z = THICKNESS / 2.0 + 0.001
		model.back = _mesh(model.root, skin, _back)
		model.back.position.z = -THICKNESS / 2.0 - 0.001
		model.back.rotation.y = PI
		model.rank = _label(model.root, Vector2(0, 0.35), 0.0030)
		model.value = _label(model.root, Vector2(0, 0.045), 0.0058)
		model.detail = _label(model.root, Vector2(0, -0.17), 0.0026)
		model.effect = _label(model.root, Vector2(0, -0.33), 0.0030)
		model.root.hide()
		_models.append(model)
	var bits := BoxMesh.new()
	bits.size = Vector3.ONE * 0.055
	for _i in 32:
		var pixel := _mesh(_world, bits, _paint(Color.WHITE))
		pixel.hide()
		_pixels.append(pixel)


func begin_frame() -> void:
	if _fitted != size:
		_fitted = size
		_camera.size = maxf(size.y * UNIT, 0.1)
		_camera.position = Vector3(size.x / 2.0, -size.y / 2.0, 1000.0) * UNIT
	_used = 0
	_pixels_used = 0


func end_frame() -> void:
	for i in range(_used, _models.size()):
		_models[i].root.hide()
	for i in range(_pixels_used, _pixels.size()):
		_pixels[i].hide()


func card(rect: Rect2, suit: int, rank: String, value: String, detail: String, effect: String,
		lift: float, pin: float, axis: Vector3, turn: float, selected: bool, value_ink: Color) -> void:
	var model := _models[_used]
	_used += 1
	var center := rect.get_center()
	var at := Vector3(center.x, -center.y, 22.0 + lift * 30.0 + pin * 28.0) * UNIT
	var angle := Vector3(-0.17, 0.40, 0.15) * pin
	var basis := Basis.from_euler(angle) * Basis(axis.normalized(), turn)
	model.root.transform = Transform3D(basis.scaled(Vector3.ONE * rect.size.y * UNIT), at)
	model.face.material_override = _faces[suit]
	model.rank.text = rank
	model.rank.pixel_size = minf(0.0030, 0.017 / maxf(rank.length(), 1))
	model.rank.modulate = Style.INK if selected else Style.INK_2
	model.value.text = value
	model.value.modulate = value_ink
	model.detail.text = detail
	model.detail.modulate = Style.SUCCESS
	model.effect.text = effect
	model.effect.modulate = Style.INK
	model.root.show()


func deal_pixels(center: Vector2, color: Color, progress: float, seat: int) -> void:
	if progress <= 0.0 or progress >= 1.0:
		return
	for i in 8:
		var pixel := _pixels[_pixels_used]
		_pixels_used += 1
		var ray := Vector2.from_angle(i * TAU / 8.0 + seat * 0.32)
		var point := center + ray * (18.0 + 52.0 * progress)
		pixel.position = Vector3(point.x * UNIT, -point.y * UNIT, 0.56)
		pixel.rotation = Vector3(progress * 3.0, i * 0.7, progress * 5.0)
		pixel.scale = Vector3.ONE * (1.0 - progress * 0.83)
		(pixel.material_override as StandardMaterial3D).albedo_color = color.lerp(Style.INK, 0.35)
		pixel.show()


func _paint(color: Color, texture: Texture2D = null) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = color
	material.albedo_texture = texture
	return material


func _mesh(parent: Node, model: Mesh, material: Material) -> MeshInstance3D:
	var mesh := MeshInstance3D.new()
	mesh.mesh = model
	mesh.material_override = material
	parent.add_child(mesh)
	return mesh


func _label(parent: Node3D, at: Vector2, pixel: float) -> Label3D:
	var label := Label3D.new()
	label.font = Style.mono_font()
	label.font_size = 60
	label.pixel_size = pixel
	label.outline_size = 10
	label.outline_modulate = Style.BG
	label.double_sided = false
	label.position = Vector3(at.x, at.y, THICKNESS / 2.0 + 0.006)
	parent.add_child(label)
	return label


func _texture(suit: int, ink: Color) -> ImageTexture:
	var image := Image.create_empty(160, 224, false, Image.FORMAT_RGBA8)
	var base := Style.SURFACE_2.lerp(ink, 0.16)
	var pattern := Style.SURFACE_2.lerp(ink, 0.45)
	for y in image.get_height():
		for x in image.get_width():
			var edge := mini(mini(x, image.get_width() - 1 - x), mini(y, image.get_height() - 1 - y))
			var px := fposmod(x + (y / 24) % 2 * 12, 24.0) - 12.0
			var py := fposmod(y, 24.0) - 12.0
			var line := 0.0
			match suit:
				0:
					line = absf(Vector2(px, py).length() - 7.5)
				1:
					line = absf(absf(px) * 0.9 - py - 4.0)
				2:
					line = absf(absf(px) + absf(py) - 9.0)
				_:
					line = minf(absf(px - py), absf(px + py))
			var tint := base.darkened(0.13 * float(y) / image.get_height())
			if line < 0.85 and edge > 8:
				tint = tint.lerp(pattern, 0.66 if x < 36 or x > 124 or y < 53 or y > 172 else 0.32)
			if edge < 3 or edge == 7:
				tint = ink.lerp(Style.BG, 0.25)
			image.set_pixel(x, y, tint)
	return ImageTexture.create_from_image(image)
