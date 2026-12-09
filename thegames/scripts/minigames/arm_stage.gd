extends SubViewportContainer
## Плавающая кисть и четыре открытых лотка в ортографическом окне стенда.

var _view := SubViewport.new()
var _camera := Camera3D.new()
var _bench := Node3D.new()
var _preview := false
const SYMBOLS := ["□","○","△"]
const CYLINDER := 3
const CYLINDER_YELLOW := Color("#FFD63D")
var _hand := Node3D.new()
var _digits: Array[Node3D] = []
var _tips: Array[Node3D] = []
var _distal: Array[Node3D] = []
var _pieces: Array[Node3D] = []
var _wire: ArrayMesh
var _unit := BoxMesh.new()


func _ready() -> void:
	stretch = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_view.transparent_bg = true
	_view.own_world_3d = true
	_view.msaa_3d = Viewport.MSAA_2X
	add_child(_view)
	_view.add_child(_camera)
	_camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	_camera.position = Vector3(1.0, 5, 12)
	_camera.look_at(Vector3(0, 1.65, 0))
	resized.connect(_frame)
	_frame()
	_wire = _edges()
	_unit.size = Vector3.ONE


func _frame() -> void:
	if _preview:
		_camera.size = maxf(2.6, 3.2 * size.y / maxf(size.x, 1))
		return
	_camera.size = maxf(5.2, 9.5 * size.y / maxf(size.x, 1))


func _x(slot: int) -> float:
	return (slot - 1.5) * 2.0


func build(marks: Array[Array], required_tray: int) -> void:
	var ink := Style.INK
	var rim := Style.INK_2
	_view.add_child(_bench)
	for slot in 4:
		var tray := Node3D.new()
		_bench.add_child(tray)
		tray.position.x = _x(slot)
		_block(tray, Vector3.ZERO, Vector3(1.72,0.12,1.56), rim, 0.22)
		for side: int in [-1, 1]:
			_block(tray, Vector3(side*0.83,0.26,0), Vector3(0.06,0.50,1.56), rim, 0.13)
			_block(tray, Vector3(0,0.26,side*0.76), Vector3(1.62,0.50,0.05), rim, 0.13)
		# Табличка ниже кромки, чтобы её не перекрывали детали в лотке.
		var plaque := Node3D.new()
		tray.add_child(plaque)
		plaque.position = Vector3(0,-0.13,0.87)
		plaque.basis = _camera.basis
		_block(plaque, Vector3.ZERO, Vector3(1.55,0.55,0.04),Style.SURFACE_2,1)
		var excluded := slot != required_tray
		for i in marks[slot].size():
			var center := Vector3((i-(marks[slot].size()-1)*0.5)*0.65,0,0.035)
			if marks[slot][i] == CYLINDER:
				var icon := Node3D.new()
				plaque.add_child(icon)
				icon.position = center
				icon.scale = Vector3(0.47,0.47,0.05)
				var tilted := Node3D.new()
				icon.add_child(tilted)
				tilted.rotation.x = 0.40
				_cylinder(tilted)
			else:
				var mark := Label3D.new()
				mark.text = SYMBOLS[marks[slot][i]]
				mark.font_size = 82
				mark.pixel_size = 0.006
				mark.position = center
				mark.modulate = ink
				plaque.add_child(mark)
			if excluded:
				var strike := _mesh(plaque,_unit,Style.DANGER,1)
				strike.position = center + Vector3(0,0,0.045)
				strike.scale = Vector3(0.53,0.056,0.02)
				strike.rotation.z = PI/4
	_view.add_child(_hand)
	# Четыре пальца на передней стороне ладони, встречный большой палец сзади.
	_hand.rotation.y = -0.22
	_block(_hand, Vector3(0,0.85,-0.06), Vector3(0.53,0.45,0.45), rim, 0.22)
	_block(_hand, Vector3(0,0.53,0), Vector3(1.08,0.39,0.67), ink, 0.32)
	_pin(_hand, Vector3(0,0.78,-0.05), 0.18, 0.60, rim)
	for lane in 4:
		_block(_hand, Vector3((lane-1.5)*0.24,0.56,0.344), Vector3(0.13,0.24,0.035), rim,0.62)
	for i in 5:
		var thumb := i == 4
		var joint := Node3D.new()
		_hand.add_child(joint)
		joint.position = Vector3(-0.46,0.46,-0.18) if thumb else Vector3((i-1.5)*0.25,0.45,0.32)
		joint.rotation.z = -0.45 if thumb else (i-1.5)*0.06
		if thumb:
			joint.rotation.y = -1.12
		_digits.append(joint)
		_pin(joint, Vector3.ZERO,0.115,0.21,rim)
		var length := 0.35 if thumb else (0.43 if i in [0,3] else 0.50)
		_block(joint, Vector3(0,-length/2,0), Vector3(0.18,length,0.19), ink, 0.37)
		var tip := Node3D.new()
		joint.add_child(tip)
		tip.position.y = -length
		_tips.append(tip)
		_pin(tip, Vector3.ZERO,0.083,0.19,rim)
		if thumb:
			_block(tip, Vector3(0,-0.14,0), Vector3(0.17,0.28,0.16), ink, 0.5)
		else:
			_block(tip, Vector3(0,-0.10,0), Vector3(0.16,0.20,0.16), ink, 0.45)
			var distal := Node3D.new()
			tip.add_child(distal)
			distal.position.y = -0.22
			_distal.append(distal)
			_pin(distal, Vector3.ZERO,0.062,0.16,rim)
			_block(distal,Vector3(0,-0.085,0),Vector3(0.13,0.17,0.14),ink,0.56)
	for i in 4:
		var piece := Node3D.new()
		_bench.add_child(piece)
		_pieces.append(piece)
		var color := _piece_color(i)
		if i == 0:
			_block(piece, Vector3.ZERO, Vector3.ONE*0.68, color, 0.53)
		elif i == 1:
			var sphere := SphereMesh.new()
			sphere.radius = 0.37
			sphere.height = 0.74
			_mesh(piece, sphere, color, 0.52)
			for axis in 3:
				var ring := TorusMesh.new()
				ring.inner_radius = 0.36
				ring.outer_radius = 0.378
				var circle := _mesh(piece, ring, color, 1)
				if axis == 1:
					circle.rotation.x = PI/2
				elif axis == 2:
					circle.rotation.z = PI/2
		elif i == CYLINDER:
			_cylinder(piece)
		else:
			var solid := CylinderMesh.new()
			solid.radial_segments = 4
			solid.top_radius = 0
			solid.bottom_radius = 0.47
			solid.height = 0.68
			var body := _mesh(piece, solid, color, 0.70)
			body.rotation.y = PI/4
			var badge := Label3D.new()
			badge.text = SYMBOLS[i]
			badge.billboard = BaseMaterial3D.BILLBOARD_ENABLED
			badge.position.z = 0.4
			badge.pixel_size = 0.007
			piece.add_child(badge)


func preview(enabled: bool) -> void:
	_preview = enabled
	_bench.visible = not enabled
	var center := Vector3(0, 0.55, 0) if enabled else Vector3(0, 1.65, 0)
	_camera.position = center + Vector3(1,3.35,12)
	_camera.look_at(center)
	_frame()


func _cylinder(parent: Node3D) -> void:
	var body := CylinderMesh.new()
	body.radial_segments = 40
	body.top_radius = 0.39
	body.bottom_radius = body.top_radius
	body.height = 0.68
	_mesh(parent, body, CYLINDER_YELLOW, 0.55)
	var rim := TorusMesh.new()
	rim.inner_radius = 0.365
	rim.outer_radius = 0.40
	for side: int in [-1, 1]:
		var edge := _mesh(parent, rim, CYLINDER_YELLOW, 1)
		edge.position.y = side * body.height / 2


func _piece_color(i: int) -> Color:
	return [Style.accent(1),Style.accent(2),Style.SUCCESS,CYLINDER_YELLOW][i]


func _edges() -> ArrayMesh:
	var lines := SurfaceTool.new()
	lines.begin(Mesh.PRIMITIVE_LINES)
	for i in 8:
		var a := Vector3(i & 1, (i >> 1) & 1, (i >> 2) & 1) - Vector3.ONE*0.5
		for axis in 3:
			if a[axis] < 0:
				var b := a
				b[axis] += 1
				lines.add_vertex(a)
				lines.add_vertex(b)
	return lines.commit()


func _mesh(parent: Node3D, shape: Mesh, ink: Color, alpha: float) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(ink, alpha)
	if alpha < 1:
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	part.material_override = mat
	part.mesh = shape
	parent.add_child(part)
	return part


func _pin(parent: Node3D, pos: Vector3, radius: float, width: float, ink: Color) -> void:
	var axle := CylinderMesh.new()
	axle.radial_segments = 12
	axle.height = width
	axle.top_radius = radius
	axle.bottom_radius = radius
	var pin := _mesh(parent,axle,ink,0.85)
	pin.position = pos
	pin.rotation.z = PI/2


func _block(parent: Node3D, pos: Vector3, dims: Vector3, ink: Color, alpha: float) -> void:
	var fill := _mesh(parent, _unit, ink, alpha)
	fill.position = pos
	fill.scale = dims
	_mesh(fill, _wire, ink, 1)


func pose_hand(target: Vector3, closed: bool, w: float) -> void:
	_hand.position = _hand.position.lerp(target, w)
	for i in 4:
		_digits[i].rotation.x = lerpf(_digits[i].rotation.x, 0.05 if closed else -0.65, w)
		_tips[i].rotation.x = lerpf(_tips[i].rotation.x, 0.80 if closed else 0.12, w)
		_distal[i].rotation.x = lerpf(_distal[i].rotation.x, 0.58 if closed else 0.08,w)
	# Основание большого пальца приводит его к ладони, кончик сгибается навстречу указательному.
	_digits[4].rotation.z = lerpf(_digits[4].rotation.z, 0.27 if closed else -0.68, w)
	_tips[4].rotation.z = lerpf(_tips[4].rotation.z, 0.45 if closed else 0.12, w)


func pose(slot: int, low: bool, closed: bool, stacks: Array, held: int, w: float) -> void:
	var column: Array = stacks[slot]
	var level := column.size() if held >= 0 else maxi(0,column.size()-1)
	pose_hand(Vector3(_x(slot), 0.52 + level*0.70 if low else 2.45, 0), closed, w)
	for tray in stacks.size():
		var stack: Array = stacks[tray]
		for depth in stack.size():
			var part := _pieces[int(stack[depth])]
			part.position = part.position.lerp(Vector3(_x(tray),0.44+depth*0.70,0),w)
	if held >= 0:
		_pieces[held].position = _hand.position + Vector3.DOWN*0.08
