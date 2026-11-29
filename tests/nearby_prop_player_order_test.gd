extends SceneTree


func _initialize() -> void:
	_run.call_deferred()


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
	for kind: String in ["barrel", "dining_furniture"]:
		for fraction: float in [0.1, 0.5, 0.9]:
			var center := Vector2(40.0 + fraction, 40.0 + fraction)
			var footprint := {"kind": kind, "position": center, "shape": game.OcclusionFootprintShape.CIRCLE, "radius": 0.104}
			var extents := Vector2(0.0775, 0.25)
			if kind == "dining_furniture":
				footprint.merge({"shape": game.OcclusionFootprintShape.RECTANGLE, "half_width": extents.x, "half_depth": extents.y}, true)
			for angle in range(0, 360, 15):
				var yaw := deg_to_rad(float(angle))
				var forward := Vector2.UP.rotated(yaw)
				var right := Vector2(-forward.y, forward.x)
				for placement: Vector2 in [Vector2(0.0, -0.42), Vector2(0.0, 0.42), Vector2(0.4, -0.08), Vector2(-0.4, -0.08)]:
					var player := center + right * placement.x + forward * placement.y
					state["world_position"] = player
					state["grid_position"] = Vector2i(player.floor())
					state["continuous_camera_yaw"] = yaw
					game._bind_player_context(0)
					var origin: Vector2 = game._runtime_camera_origin_for_visibility()
					var ray := player - origin
					var hit: float = game._ray_circle_hit_distance(origin, ray.normalized(), center, 0.104) if kind == "barrel" else game._ray_box_distance(origin, ray.normalized(), center, extents)
					var near_depth: float = (center - origin).dot(forward) if hit < 0.0 else hit * ray.normalized().dot(forward)
					var in_front: bool = near_depth < ray.dot(forward)
					var prop_layer: int = game._world_footprint_draw_layer(footprint)
					var player_layer: int = game._world_actor_draw_layer(player)
					checked += 1
					if (prop_layer > player_layer) != in_front or prop_layer == player_layer:
						failures.append("%s yaw=%d center=%s player=%s front=%s z=%d/%d" % [kind, angle, center, player, in_front, prop_layer, player_layer])
	for failure in failures.slice(0, 8):
		print("PROP ORDER: ", failure)
	print("Nearby barrel/bench: %d poses, %d failures" % [checked, failures.size()])
	assert(failures.is_empty(), "Nearby props must sort against the player using their surface on the player's camera ray")
	# Actual interior barrel: the rear wall between the camera and barrel is
	# fully cut away at this pose and must not push the barrel below the body.
	var barrel: Dictionary = game.semantic_lod_floor_footprints.filter(func(p): return str(p.id) == "barrel_gpu_lattice_instanced_generated_cover_17")[0]
	var barrel_center: Vector2 = barrel.position
	var player := barrel_center + Vector2.UP * 0.215
	state.world_position = player
	state.grid_position = Vector2i(player.floor())
	state.continuous_camera_yaw = 0.0
	game._bind_player_context(0)
	renderer._rebuild()
	game._render_all_player_views()
	var barrel_node: Node2D = game.semantic_lod_floor_outline_nodes.get("0:" + str(barrel.id))
	assert(barrel_node.z_index > game.player_views[0].player_sprite.z_index, "Foreground barrel must remain above the player through the rear-wall cutaway")
	var bench: Dictionary = game.semantic_lod_floor_footprints.filter(func(p): return str(p.id) == game.HIGH_BACK_BENCH_PREFIX + "0")[0]
	player = Vector2(bench.position) + Vector2.LEFT * 0.23
	state.world_position = player
	state.grid_position = Vector2i(player.floor())
	game._bind_player_context(0)
	renderer._rebuild()
	game._render_all_player_views()
	var bench_node: Node2D = game.semantic_lod_floor_outline_nodes.get("0:" + str(bench.id))
	assert(bench_node.z_index < game.player_views[0].player_sprite.z_index, "Bench beside the player must not lift its entire armrest over the body")
	var cutaway := {"camera_cutaway_fade": true, "camera_cutaway_contact_a": Vector2.ZERO, "camera_cutaway_contact_b": Vector2.RIGHT, "camera_cutaway_inner_radius": 0.1}
	assert(game._wall_contact_span_is_cut_away(cutaway, [Vector2(0.2, 0.05), Vector2(0.8, 0.05)]))
	assert(not game._wall_contact_span_is_cut_away(cutaway, [Vector2(0.2, 0.05), Vector2(0.8, 0.15)]), "Partially visible spans must retain their wall constraint")
	cutaway.camera_cutaway_fade = false
	assert(not game._wall_contact_span_is_cut_away(cutaway, [Vector2(0.2, 0.05), Vector2(0.8, 0.05)]))
	print("Interior barrel/player ordering and opaque/partial wall constraints passed")
	scene.queue_free()
	quit()
