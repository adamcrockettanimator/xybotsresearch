extends Node2D
## Bounded canvas carrier for the cactus's GPU-painted stem cage.

const PROJECTION := preload("res://scripts/coordinate_frame_runtime_renderer.gd")
const CACTUS_SHADER := preload("res://scripts/semantic_cactus.gdshader")
const CactusStyle := preload("res://scripts/semantic_cactus_style.gd")
const DEFAULT_STYLE := preload("res://resources/semantic_cactus_style.tres")

# Blender units become town cells.
const CELL_SCALE := 0.23
const HEIGHT := 2.60 * CELL_SCALE
const TRUNK_COLLISION_RADIUS := 0.17 * CELL_SCALE
const HALF_BOUNDS := Vector2(0.73, 0.30) * CELL_SCALE
const SHADOW_HALF_BOUNDS := Vector2(0.66, 0.196) * CELL_SCALE
const WORLD_SUN := Vector3(-0.66, -0.33, 0.68)
const NEAR := 0.005
## LOD 2 is the player's depth. Subsequent stages are centered one cell apart.
const CLOSE_DEPTH := -0.30
# Coarse capsules follow the trunk and the two bent arms in cage units.
const PROJECTILE_STEMS := [
	[Vector3(0.0, 0.0, 0.0), Vector3(0.054, 0.092, 2.43), 0.17],
	[Vector3(-0.05, 0.002, 1.29), Vector3(-0.45, 0.004, 1.55), 0.105],
	[Vector3(-0.45, 0.004, 1.55), Vector3(-0.466, 0.058, 2.02), 0.12],
	[Vector3(0.081, -0.012, 1.02), Vector3(0.53, 0.025, 1.34), 0.11],
	[Vector3(0.53, 0.025, 1.34), Vector3(0.451, 0.054, 1.85), 0.13],
]

const PAINT_FIELDS := [&"skin", &"lit_skin", &"shade_skin", &"rib_shadow", &"rib_highlight",
	&"floor_shadow", &"rib_width", &"thorn"]

@export var style: CactusStyle = DEFAULT_STYLE:
	set(value):
		if value == null or value == style:
			return
		if is_node_ready():
			style.changed.disconnect(_on_style_changed)
		style = value
		if is_node_ready():
			style.changed.connect(_on_style_changed)
			_apply_style()

var _paint: ShaderMaterial
var _carrier := Rect2()
static var _thorn_carrier: ArrayMesh


func _ready() -> void:
	_paint = ShaderMaterial.new()
	_paint.shader = CACTUS_SHADER
	_paint.set_shader_parameter("focal_length", PROJECTION.FOCAL_LENGTH)
	_paint.set_shader_parameter("cell_scale", CELL_SCALE)
	material = _paint
	if _thorn_carrier == null:
		_thorn_carrier = _build_thorn_carrier()
	style.changed.connect(_on_style_changed)
	_apply_style()


func _draw() -> void:
	if _carrier.has_area():
		draw_rect(_carrier, Color.WHITE)
		draw_mesh(_thorn_carrier, null)


static func _build_thorn_carrier() -> ArrayMesh:
	# Each quad encodes one base or tip cell. The shader lays out the rows
	# on the cage, projects the seeds, and clips them against the stem.
	var vertices := PackedVector2Array()
	var seeds := PackedVector2Array()
	var indices := PackedInt32Array()
	var corners := PackedVector2Array([Vector2.ZERO, Vector2.RIGHT, Vector2.ONE, Vector2.DOWN])
	for branch in 3:
		var rows := 11 if branch == 0 else 5
		var sectors := 12 if branch == 0 else 8
		for row in rows:
			for sector in sectors:
				for part in 2:
					var start := vertices.size()
					vertices.append_array(corners)
					var seed := Vector2(-1 - branch * 2 - part, row * 12 + sector)
					for corner in 4:
						seeds.append(seed)
					indices.append_array(PackedInt32Array([start, start + 1, start + 2, start, start + 2, start + 3]))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_TEX_UV] = seeds
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


static func projectile_hit_distance(origin: Vector2, direction: Vector2, height: float) -> float:
	if height < 0.0 or height > HEIGHT:
		return -1.0
	var start := Vector3(origin.x, origin.y, height) / CELL_SCALE
	var ray := Vector3(direction.x, direction.y, 0.0)
	var nearest := INF
	for stem in PROJECTILE_STEMS:
		var a: Vector3 = stem[0]
		var b: Vector3 = stem[1]
		var radius_squared := float(stem[2]) * float(stem[2])
		var segment := b - a
		var length := segment.length()
		var axis := segment / length
		var offset := start - a
		var axis_start := offset.dot(axis)
		var axis_speed := ray.dot(axis)
		var closest := a + axis * clampf(axis_start, 0.0, length)
		if start.distance_squared_to(closest) <= radius_squared:
			return 0.0
		# Solve the cylinder in its perpendicular plane, then test the two caps.
		var side := offset - axis * axis_start
		var side_ray := ray - axis * axis_speed
		var speed_sq := side_ray.length_squared()
		var approach := side.dot(side_ray)
		var discriminant := approach * approach - speed_sq * (side.length_squared() - radius_squared)
		if speed_sq > 0.000001 and discriminant >= 0.0:
			var hit := (-approach - sqrt(discriminant)) / speed_sq
			var along := axis_start + axis_speed * hit
			if hit >= 0.0 and along >= 0.0 and along <= length:
				nearest = minf(nearest, hit)
		for endpoint: Vector3 in [a, b]:
			var to_endpoint := endpoint - start
			var projection := to_endpoint.dot(ray)
			var cap := radius_squared - (to_endpoint.length_squared() - projection * projection)
			if cap >= 0.0:
				var hit := projection - sqrt(cap)
				if hit >= 0.0:
					nearest = minf(nearest, hit)
	return nearest * CELL_SCALE if nearest < INF else -1.0

static func world_half_bounds(yaw: float) -> Vector2:
	var x_axis := Vector2.from_angle(yaw).abs()
	return x_axis * HALF_BOUNDS.x + Vector2(x_axis.y, x_axis.x) * HALF_BOUNDS.y


func set_cactus(center: Vector2, camera_origin: Vector2, forward: Vector2, right: Vector2,
		offset: Vector2, floor_height: float, haze: float, depth_from_player: float, yaw: float = 0.0, camera_cutaway := Vector4.ZERO) -> void:
	var eye_offset := camera_origin - center
	var eye := Vector3(eye_offset.x, eye_offset.y, PROJECTION.VIRTUAL_CAMERA_HEIGHT - floor_height)
	var local_eye := eye_offset.rotated(-yaw)
	var local_sun := Vector2(WORLD_SUN.x, WORLD_SUN.y).rotated(-yaw)
	var view_size := Vector2(get_meta("logical_view_size", Vector2i(160, 120)))
	var projection_center := Vector2(80.0, PROJECTION.HORIZON_Y) + offset
	_paint.set_shader_parameter("eye", Vector3(local_eye.x, local_eye.y, eye.z) / CELL_SCALE)
	_paint.set_shader_parameter("forward", forward.rotated(-yaw))
	_paint.set_shader_parameter("right", right.rotated(-yaw))
	_paint.set_shader_parameter("sun_direction", Vector3(local_sun.x, local_sun.y, WORLD_SUN.z).normalized())
	_paint.set_shader_parameter("ground_world_x", Vector2.from_angle(-yaw))
	_paint.set_shader_parameter("projection_center", projection_center)
	_paint.set_shader_parameter("haze_depth", haze)
	_paint.set_shader_parameter("camera_cutaway", camera_cutaway)
	var lod := 1 if depth_from_player < CLOSE_DEPTH else 2 + clampi(roundi(depth_from_player), 0, 5)
	_paint.set_shader_parameter("lod", lod)
	_paint.set_shader_parameter("relief", smoothstep(-CLOSE_DEPTH, 0.55, -depth_from_player))
	var half_bounds := world_half_bounds(yaw).max(SHADOW_HALF_BOUNDS)
	var bounds := _project_carrier(eye, forward, right, projection_center, Rect2(Vector2.ZERO, view_size), half_bounds)
	if bounds != _carrier:
		_carrier = bounds
		queue_redraw()


func _project_carrier(eye: Vector3, forward: Vector2, right: Vector2, center: Vector2,
		view: Rect2, half_bounds: Vector2) -> Rect2:
	var low := Vector2(INF, INF)
	var high := Vector2(-INF, -INF)
	var clipped := false
	for side_x in [-1.0, 1.0]:
		for side_y in [-1.0, 1.0]:
			var relative := half_bounds * Vector2(side_x, side_y) - Vector2(eye.x, eye.y)
			var depth := relative.dot(forward)
			if depth < NEAR:
				clipped = true
				continue
			var scale := PROJECTION.FOCAL_LENGTH / depth
			for height in [0.0, HEIGHT]:
				var point := center + Vector2(relative.dot(right), eye.z - float(height)) * scale
				low = low.min(point)
				high = high.max(point)
	if low.x == INF:
		return Rect2()
	if clipped:
		return view
	return Rect2(low.floor(), high.ceil() - low.floor()).grow(2.0).intersection(view)


func _apply_style() -> void:
	for field in PAINT_FIELDS:
		_paint.set_shader_parameter(field, style.get(field))


func _on_style_changed() -> void:
	_apply_style()
	if OS.has_feature("editor") and style == DEFAULT_STYLE:
		var error := ResourceSaver.save(style)
		if error != OK:
			push_warning("Could not save the semantic cactus style (%d)." % error)
