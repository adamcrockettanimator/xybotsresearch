extends "res://tests/calibration/town_shared_viewport_experiment.gd"

const SIDING_GRAPH := preload("res://tests/calibration/coffee_shop_wall_siding_visual_shader.tres")
const ORIGINAL_WALL := preload("res://scripts/coordinate_frame_gpu_wall_homography.gdshader")
const PAINT_PATH := "res://scripts/town_building_paint.gdshaderinc"
const CLADDING_SIGNATURE := "vec3 town_gable_cladding(vec3 wood, float height, float pixel_height, float detail) {"

var graph_wall: Shader
var siding_toggle: Button


func _ready() -> void:
	await super._ready()
	graph_wall = _build_graph_wall()
	var tools := CanvasLayer.new()
	tools.layer = 101
	add_child(tools)
	siding_toggle = Button.new()
	siding_toggle.position = Vector2(16, 52)
	siding_toggle.focus_mode = Control.FOCUS_NONE
	siding_toggle.toggle_mode = true
	siding_toggle.disabled = graph_wall == null
	siding_toggle.toggled.connect(_set_graph_enabled)
	tools.add_child(siding_toggle)
	_set_graph_enabled(graph_wall != null)


func _set_graph_enabled(enabled: bool) -> void:
	for renderer: Node in game.coordinate_renderers:
		if renderer == null:
			continue
		renderer.gpu_wall_shader = graph_wall if enabled else ORIGINAL_WALL
		renderer.last_signature = ""
	siding_toggle.set_pressed_no_signal(enabled)
	siding_toggle.text = "Siding: VisualShader" if enabled else "Siding: Original"
	siding_toggle.tooltip_text = "Click to compare the wall's siding with the other shader."


func _build_graph_wall() -> Shader:
	# Reuse the renderer's projection and all surrounding paint layers. Only
	# the siding function comes from the graph's generated fragment stage.
	var graph_code: String = SIDING_GRAPH.get("code")
	var fragment_header := "void fragment() {"
	var fragment_start := graph_code.find(fragment_header)
	var body_end := graph_code.rfind("}")
	if fragment_start < 0 or body_end < fragment_start:
		push_error("The siding graph has no generated fragment stage.")
		return null
	var body_start := fragment_start + fragment_header.length()
	var body := graph_code.substr(body_start, body_end - body_start)
	if body.count("COLOR.rgb = ") != 1 or not body.contains(" = UV;"):
		push_error("The siding graph must use UV for height and write one RGB output.")
		return null
	body = body.replace(" = UV;", " = vec2(0.0, 1.0 - height);")
	body = body.replace("COLOR.rgb = ", "return ")
	var cladding := CLADDING_SIGNATURE + """
	vec4 siding_wood = vec4(wood, 1.0);
	vec3 siding_profile = town_gable_siding_profile;
	vec2 distant_board_variation = storefront_siding_distant_variation;
	float logical_pixel_height = pixel_height;
	float siding_detail = storefront_siding_detail;
	float material_detail = detail;
""" + body + "}"
	var paint := FileAccess.get_file_as_string(PAINT_PATH)
	var start := paint.find(CLADDING_SIGNATURE)
	var end := paint.find("\n}", start) if start >= 0 else -1
	if end < 0:
		push_error("The original Coffee Shop siding function could not be found.")
		return null
	var include_line := '#include "%s"' % PAINT_PATH
	if not ORIGINAL_WALL.code.contains(include_line):
		push_error("The projected wall shader no longer includes Coffee Shop paint.")
		return null
	var shader := Shader.new()
	shader.code = ORIGINAL_WALL.code.replace(include_line, paint.substr(0, start) + cladding + paint.substr(end + 2))
	return shader
