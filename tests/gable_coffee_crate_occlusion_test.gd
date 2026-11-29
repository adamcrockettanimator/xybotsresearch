extends SceneTree

const RECORDING := preload("res://gable_coffee_recording.tscn")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var scene := RECORDING.instantiate()
	root.add_child(scene)
	for frame in 5:
		await process_frame
	var game: Node = scene.game
	game.set_process(false)
	var building: TownBuildingStyle = game.generated_town.buildings[0]
	var rear := building.rear_wall_y()
	for door in building.exterior_door_cells():
		if is_equal_approx(building.door_edge(door)[0].y, rear):
			game.storefront_open_doors["exterior_%s" % door] = 1.0
	game.physical_wall_edges_cache_dirty = true
	var inside := Vector2(building.door_x(), rear - 0.28)
	var outside: Vector2 = game._move_world_with_wall_slide(inside, Vector2.DOWN * 0.56, "east", "west", "south", "north")
	assert(outside.y >= rear + 0.27, "The larger crate must leave the rear doorway passable")
	var renderer: Node = game.coordinate_renderers[0]
	var crate_key := "0:crate_gpu_fragment_raster_generated_cover_5"
	var footprint: Dictionary = game.semantic_lod_floor_footprints.filter(func(p): return p["id"] == "crate_gpu_fragment_raster_generated_cover_5")[0]
	var center: Vector2 = footprint["position"]
	var aim := center + Vector2.UP * 0.45
	# View the relocated, larger crate from outside the rear cover pocket.
	# The open door and the rear wall remain present in each camera pose.
	for x_offset: float in [0.10, 0.20, 0.30, 0.40, 0.50]:
		var player := Vector2(building.door_x() + x_offset, maxf(rear + 0.8, center.y + 0.6))
		game.player_states[0]["world_position"] = player
		game.player_states[0]["grid_position"] = Vector2i(player.floor())
		game.player_states[0]["continuous_camera_yaw"] = Vector2.UP.angle_to(aim - player)
		game._bind_player_context(0)
		renderer._rebuild()
		game._render_bound_player_context()
		var crate: Node2D = game.semantic_lod_floor_outline_nodes.get(crate_key)
		assert(is_instance_valid(crate) and crate.visible)
		var wall_layer := -4096
		var door_layer := -4096
		for entry: Dictionary in renderer.last_wall_entries:
			if entry["gable_door_building"] == building and entry["storefront_open_leaf"] and is_equal_approx(entry["world_a"].y, rear):
				door_layer = entry["wall_draw_layer"]
			elif entry["variant"].get("style") == building and entry["variant"].get("role") == 2:
				wall_layer = maxi(wall_layer, entry["wall_draw_layer"])
		assert(wall_layer > -4096 and door_layer > -4096)
		assert(wall_layer < crate.z_index,
			"Rear wall (%d) must stay behind resized exterior cover (%d)" % [wall_layer, crate.z_index])
	print("Rear doorway remains passable and resized exterior cover stays above the rear wall across five camera poses.")
	scene.queue_free()
	quit()
