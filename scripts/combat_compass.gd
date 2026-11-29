extends Node2D

const MARGIN := 2
const PIXELS_PER_CELL := 4.0
const MAP_RADIUS := 18.0
const MARKER_RADIUS := MAP_RADIUS - 1.0
const NORTH_DISTANCE := MAP_RADIUS + 3.0
const SIZE := int(NORTH_DISTANCE * 2.0) + 3
const CENTER := Vector2.ONE * SIZE * 0.5
const BUILDING_COLOR := Color("#a28a66")
const WALL_COLOR := Color("#dccaa5")
const PLAYER_COLOR := Color("#ffffff")
const ENEMY_COLOR := Color("#ff6555")
const ALLY_COLOR := Color("#83d7fc")
const MASK := preload("res://scripts/combat_compass.gdshader")

var buildings: Array[Rect2i] = []
var walls := PackedVector2Array()
var origin := Vector2.ZERO
var rotation_to_up := 0.0
var enemies := PackedVector2Array()
var allies := PackedVector2Array()
var _art := Node2D.new()
var _viewport := SubViewport.new()
var _mask := ShaderMaterial.new()


func _ready() -> void:
	_viewport.size = Vector2i(SIZE, SIZE)
	_viewport.disable_3d = true
	_viewport.gui_disable_input = true
	_viewport.transparent_bg = true
	_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(_viewport)
	_viewport.add_child(_art)
	_art.draw.connect(_draw_map)
	var display := Sprite2D.new()
	display.centered = false
	display.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	display.texture = _viewport.get_texture()
	_mask.shader = MASK
	_mask.set_shader_parameter("map_radius", MAP_RADIUS)
	_mask.set_shader_parameter("north_pixel", north_pixel())
	display.material = _mask
	add_child(display)


func refresh(world_position: Vector2, forward: Vector2, foes: PackedVector2Array, teammates: PackedVector2Array) -> void:
	origin = world_position
	rotation_to_up = -Vector2.UP.angle_to(forward)
	_mask.set_shader_parameter("north_pixel", north_pixel())
	_mask.set_shader_parameter("north_direction", Vector2.UP.rotated(rotation_to_up))
	enemies = foes
	allies = teammates
	_art.queue_redraw()
	_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE


func _map_point(world: Vector2) -> Vector2:
	return CENTER + (world - origin).rotated(rotation_to_up) * PIXELS_PER_CELL


func marker_pixel(world: Vector2) -> Vector2:
	var offset := (_map_point(world) - CENTER).limit_length(MARKER_RADIUS)
	var pixel := offset.round()
	if pixel.length_squared() > MARKER_RADIUS * MARKER_RADIUS:
		pixel = (offset.normalized() * (MARKER_RADIUS - 0.75)).round()
	return CENTER.floor() + pixel


func north_pixel() -> Vector2i:
	var direction := Vector2.UP.rotated(rotation_to_up)
	return Vector2i(CENTER.floor() + (direction * NORTH_DISTANCE).round())


func update_blood_mask(blood_mask: ShaderMaterial) -> void:
	blood_mask.set_shader_parameter("compass_visible", visible)
	if visible:
		blood_mask.set_shader_parameter("compass_origin", global_position)
		blood_mask.set_shader_parameter("compass_scale", global_scale)
		blood_mask.set_shader_parameter("north_pixel", Vector2(north_pixel()))


func _draw_map() -> void:
	var reach := MAP_RADIUS / PIXELS_PER_CELL
	var nearby := Rect2(origin - Vector2.ONE * reach, Vector2.ONE * reach * 2.0)
	for footprint in buildings:
		var rect := Rect2(footprint)
		if rect.intersects(nearby):
			_art.draw_colored_polygon(PackedVector2Array([
				_map_point(rect.position), _map_point(Vector2(rect.end.x, rect.position.y)),
				_map_point(rect.end), _map_point(Vector2(rect.position.x, rect.end.y)),
			]), BUILDING_COLOR)
	for pixel in _wall_pixels(reach):
		_art.draw_rect(Rect2(Vector2(pixel), Vector2.ONE), WALL_COLOR)
	for ally in allies:
		_art.draw_rect(Rect2(marker_pixel(ally), Vector2.ONE), ALLY_COLOR)
	for enemy in enemies:
		_art.draw_rect(Rect2(marker_pixel(enemy), Vector2.ONE), ENEMY_COLOR)
	_art.draw_rect(Rect2(CENTER.floor(), Vector2.ONE), PLAYER_COLOR)


func _wall_pixels(reach: float) -> Dictionary[Vector2i, bool]:
	var pixels: Dictionary[Vector2i, bool] = {}
	for index in range(0, walls.size(), 2):
		var a := walls[index]
		var b := walls[index + 1]
		if Geometry2D.get_closest_point_to_segment(origin, a, b).distance_squared_to(origin) > reach * reach:
			continue
		var start := Vector2i(_map_point(a).floor())
		var end := Vector2i(_map_point(b).floor())
		for pixel in Geometry2D.bresenham_line(start, end):
			pixels[pixel] = true

	# Drop a redundant corner pixel when its only two neighbors already
	# touch. Keep branch points and crossings connected.
	for pixel in pixels.keys():
		var neighbor_count := 0
		var first_neighbor := Vector2i.ZERO
		var last_neighbor := Vector2i.ZERO
		for y in range(-1, 2):
			for x in range(-1, 2):
				var offset := Vector2i(x, y)
				if offset != Vector2i.ZERO and pixels.has(pixel + offset):
					if neighbor_count == 0:
						first_neighbor = offset
					last_neighbor = offset
					neighbor_count += 1
		var separation := (last_neighbor - first_neighbor).abs()
		if neighbor_count == 2 and maxi(separation.x, separation.y) == 1:
			pixels.erase(pixel)
	return pixels
