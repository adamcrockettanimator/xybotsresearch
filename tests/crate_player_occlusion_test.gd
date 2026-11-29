extends SceneTree


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	set_meta("grudge_public_build", true)
	var scene: Node = load("res://gable_coffee_recording.tscn").instantiate()
	root.add_child(scene)
	for frame in 8:
		await process_frame
	var game: Node = scene.game
	game.set_process(false)
	game.set_physics_process(false)
	var state: Dictionary = game.player_states[0]
	var renderer: Node = game.coordinate_renderers[0]
	renderer.last_wall_entries.clear()
	var failures: Array[String] = []
	var checked := 0
	var half_size: float = game.gpu_lattice_barrel_height * 0.5
	for fraction: float in [0.1, 0.5, 0.9]:
		var center := Vector2(40.0 + fraction, 40.0 + fraction)
		var footprint := {"shape": game.OcclusionFootprintShape.RECTANGLE, "kind": "crate", "position": center, "half_width": half_size, "half_depth": half_size}
		for angle in range(0, 360, 15):
			var yaw := deg_to_rad(float(angle))
			var forward := Vector2.UP.rotated(yaw)
			var right := Vector2(-forward.y, forward.x)
			for side: float in [-1.0, 1.0]:
				for lateral: float in [-0.12, 0.0, 0.12]:
					var player := center + forward * 0.30 * side + right * lateral
					state["world_position"] = player
					state["grid_position"] = Vector2i(player.floor())
					state["continuous_camera_yaw"] = yaw
					game._bind_player_context(0)
					var origin: Vector2 = game._runtime_camera_origin_for_visibility()
					var ray := player - origin
					var hit: float = game._ray_box_distance(origin, ray.normalized(), center, Vector2.ONE * half_size)
					if hit < 0.0:
						continue
					var prop_layer: int = game._world_footprint_draw_layer(footprint)
					var player_layer: int = game._world_actor_draw_layer(player)
					var in_front := hit < ray.length()
					checked += 1
					if (prop_layer > player_layer) != in_front or prop_layer == player_layer:
						failures.append("center=%s player=%s yaw=%d front=%s layers=%d/%d" % [center, player, angle, in_front, prop_layer, player_layer])
	for failure in failures.slice(0, 8):
		print("CRATE ORDER: ", failure)
	print("Crate/player depth: %d comparisons, %d failures" % [checked, failures.size()])
	assert(failures.is_empty(), "Nearby crate must sort by its physical surface against the player")
	var side_checked := 0
	for index: int in [0, 2, 5]:
		var key := "crate_gpu_fragment_raster_generated_cover_%d" % index
		var found: Array = game.semantic_lod_floor_footprints.filter(func(p): return p["id"] == key)
		if found.is_empty():
			continue
		var center: Vector2 = found[0]["position"]
		var footprint := {"shape": game.OcclusionFootprintShape.RECTANGLE, "kind": "crate", "position": center, "half_width": half_size, "half_depth": half_size}
		for angle in range(0, 360, 15):
			var yaw := deg_to_rad(float(angle))
			var forward := Vector2.UP.rotated(yaw)
			var right := Vector2(-forward.y, forward.x)
			for lateral: float in [-0.30, -0.24, 0.24, 0.30]:
				var player := center - forward * 0.08 + right * lateral
				var nearest := player.clamp(center - Vector2.ONE * half_size, center + Vector2.ONE * half_size)
				if player.distance_to(nearest) < game.PLAYER_CAPSULE_RADIUS:
					continue
				var clear := true
				for edge: Dictionary in game._all_physical_wall_edges():
					if game._prop_wall_gap(player, Vector2.ZERO, edge) < game.PLAYER_CAPSULE_RADIUS:
						clear = false
					if Geometry2D.segment_intersects_segment(player, center, edge["a"], edge["b"]) != null:
						clear = false
				if not clear:
					continue
				state["world_position"] = player
				state["grid_position"] = Vector2i(player.floor())
				state["continuous_camera_yaw"] = yaw
				game._bind_player_context(0)
				renderer._rebuild()
				var origin: Vector2 = game._runtime_camera_origin_for_visibility()
				var ray := player - origin
				var hit: float = game._ray_box_distance(origin, ray.normalized(), center, Vector2.ONE * half_size)
				# A body beside the crate must not be hidden by its unrelated
				# camera-near corner. Test side overlap as well as center rays.
				if hit >= 0.0 and hit < ray.length():
					continue
				var prop_layer: int = game._world_footprint_draw_layer(footprint)
				var player_layer: int = game._world_actor_draw_layer(player)
				side_checked += 1
				if prop_layer >= player_layer:
					if failures.size() < 8:
						print("WALL CRATE ORDER: ", key, " center=", center, " player=", player, " yaw=", angle, " layers=", prop_layer, "/", player_layer)
					failures.append(key)
	assert(failures.is_empty(), "A background crate beside the shop must not paint above the player")
	assert(side_checked > 100, "Exercise reachable side overlap across all three shop crates")
	print("Crate/player side overlap: %d reachable poses, no failures" % side_checked)
	scene.queue_free()
	quit()

