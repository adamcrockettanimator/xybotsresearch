extends Node2D
## One bounded canvas item in the town view. The CPU projects a coarse
## footprint and tall back envelope, while the shader resolves the timber.

const PROJECTION := preload("res://scripts/coordinate_frame_runtime_renderer.gd")
const BENCH_SHADER := preload("res://scripts/semantic_bench.gdshader")
const BenchStyle := preload("res://scripts/semantic_bench_style.gd")
const DEFAULT_STYLE := preload("res://resources/semantic_bench_style.tres")

const WIDTH := 0.50
const DEPTH := 0.155
const HEIGHT := 0.30
const NEAR := 0.005
const CARRIER_HALF_SIZE := Vector2(0.278, 0.11)

@export var style: BenchStyle = DEFAULT_STYLE:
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


func _ready() -> void:
	_paint = ShaderMaterial.new()
	_paint.shader = BENCH_SHADER
	material = _paint
	style.changed.connect(_on_style_changed)
	_apply_style()


func _draw() -> void:
	if _carrier.has_area():
		draw_rect(_carrier, Color.WHITE)


func set_bench(center: Vector2, outward: Vector2, camera_origin: Vector2, camera_forward: Vector2, camera_right: Vector2, offset: Vector2, floor_height: float, haze: float, cage_scale := Vector3.ONE) -> void:
	# The source seat faces -Y. Project the camera into that local basis.
	var local_x := Vector2(-outward.y, outward.x)
	var local_y := -outward
	var relative_origin := camera_origin - center
	var local_origin := Vector2(relative_origin.dot(local_x), relative_origin.dot(local_y))
	var local_forward := Vector2(camera_forward.dot(local_x), camera_forward.dot(local_y))
	var local_right := Vector2(camera_right.dot(local_x), camera_right.dot(local_y))
	# Keep paint in cage coordinates and measure projections in units of the
	# vertical scale, including the logical-pixel widths of the timber faces.
	var eye := Vector3(local_origin.x, local_origin.y, PROJECTION.VIRTUAL_CAMERA_HEIGHT - floor_height) / cage_scale
	var axis_scale := cage_scale / cage_scale.z
	var view_size := Vector2(get_meta("logical_view_size", Vector2i(160, 120)))
	var projection_center := Vector2(80.0, PROJECTION.HORIZON_Y) + offset
	_paint.set_shader_parameter("eye", eye)
	_paint.set_shader_parameter("axis_scale", axis_scale)
	_paint.set_shader_parameter("forward", local_forward)
	_paint.set_shader_parameter("right", local_right)
	_paint.set_shader_parameter("projection_center", projection_center)
	_paint.set_shader_parameter("focal_length", PROJECTION.FOCAL_LENGTH)
	_paint.set_shader_parameter("haze_depth", haze)
	var bounds := _project_carrier(eye, Vector2(axis_scale.x, axis_scale.y), local_forward, local_right, projection_center, Rect2(Vector2.ZERO, view_size))
	if bounds != _carrier:
		_carrier = bounds
		queue_redraw()


func _project_carrier(eye: Vector3, axis_scale: Vector2, forward: Vector2, right: Vector2, center: Vector2, view: Rect2) -> Rect2:
	var low := Vector2(INF, INF)
	var high := Vector2(-INF, -INF)
	var near_corner := false
	for side_x in [-1.0, 1.0]:
		for side_y in [-1.0, 1.0]:
			var relative := (CARRIER_HALF_SIZE * Vector2(side_x, side_y) - Vector2(eye.x, eye.y)) * axis_scale
			var depth := relative.dot(forward)
			if depth < NEAR:
				near_corner = true
				continue
			var scale := PROJECTION.FOCAL_LENGTH / depth
			var x := center.x + relative.dot(right) * scale
			low = low.min(Vector2(x, center.y + (eye.z - HEIGHT) * scale))
			high = high.max(Vector2(x, center.y + eye.z * scale))
	if low.x == INF:
		return Rect2()
	if near_corner:
		return view
	return Rect2(low.floor(), high.ceil() - low.floor()).intersection(view)


func _apply_style() -> void:
	_paint.set_shader_parameter("wood", style.wood)
	_paint.set_shader_parameter("floor_shadow", style.floor_shadow)
	_paint.set_shader_parameter("drop_shadow_strength", style.drop_shadow_strength)
	_paint.set_shader_parameter("ao_strength", style.ao_strength)
	_paint.set_shader_parameter("ridge_strength", style.ridge_strength)
	_paint.set_shader_parameter("valley_strength", style.valley_strength)
	_paint.set_shader_parameter("cavity_width", style.cavity_width)
	_paint.set_shader_parameter("cavity_fade", Vector2(style.cavity_fade.x, maxf(style.cavity_fade.y, style.cavity_fade.x + 0.01)))


func _on_style_changed() -> void:
	_apply_style()
	if OS.has_feature("editor") and style == DEFAULT_STYLE:
		var error := ResourceSaver.save(style)
		if error != OK:
			push_warning("Could not save the semantic bench style (%d)." % error)
