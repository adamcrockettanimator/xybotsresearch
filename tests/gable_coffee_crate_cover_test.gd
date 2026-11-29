extends SceneTree

const RECORDING := preload("res://gable_coffee_recording.tscn")


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var scene := RECORDING.instantiate()
	root.add_child(scene)
	for frame in 8:
		await process_frame
	var game: Node = scene.game
	game.set_process(false)
	game.set_physics_process(false)
	game.player_joined = [true, false, false, false]
	game.aim_assist_enabled = false
	var walls: Array = game._all_physical_wall_edges()
	for index in game.generated_town.cover.size():
		if game.generated_town.cover[index]["barrel"]:
			continue
		var key := "crate_gpu_fragment_raster_generated_cover_%d" % index
		var props: Array = game.world_barrels.filter(func(prop): return prop.get("footprint_key", "") == key)
		var footprints: Array = game.semantic_lod_floor_footprints.filter(func(prop): return prop["id"] == key)
		assert(props.size() == 1 and footprints.size() == 1, "%s must still spawn" % key)
		var prop: Dictionary = props[0]
		var footprint: Dictionary = footprints[0]
		var height: float = game.gpu_lattice_barrel_height
		var extent: Vector2 = Vector2.ONE * height * 0.5
		assert(is_equal_approx(footprint["height"], height) and is_equal_approx(footprint["side_length"], height)
			and is_equal_approx(footprint["depth"], height), "%s must render at the shared cover height and authored width" % key)
		assert(Vector2(prop["half_extents"]).is_equal_approx(extent), "%s collision must match the rendered crate" % key)
		assert(game._prop_wall_position_clear(prop["position"], extent, walls), "%s must fit its placement" % key)
	_check_cover_gaps(game)
	# This crate has a clear lane from the south at both firing distances.
	var crate: Dictionary = game.world_barrels.filter(func(prop):
		var key := String(prop.get("footprint_key", ""))
		return key.begins_with("crate_gpu_fragment_raster_generated_cover_") and Vector2(prop["position"]).distance_to(Vector2(5.44, 0.91)) < 0.20
	)[0]
	var barrel: Dictionary = game.world_barrels.filter(func(prop):
		return String(prop.get("footprint_key", "")).begins_with("barrel_gpu_lattice_instanced_generated_cover_")
	)[0]
	var center: Vector2 = crate["position"]
	var state: Dictionary = game.player_states[0]
	state["continuous_camera_yaw"] = 0.0
	state["character_is_crouching"] = true
	var sprite: AnimatedSprite2D = game.player_views[0]["player_sprite"]
	for animation: StringName in [&"CrouchWalkN", &"CrouchWalkLeftN", &"CrouchWalkRightN", &"CrouchIdleN"]:
		state["character_is_moving"] = animation != &"CrouchIdleN"
		assert(sprite.sprite_frames.has_animation(animation), "Missing crouch animation %s" % animation)
		sprite.animation = animation
		for frame in sprite.sprite_frames.get_frame_count(animation):
			sprite.frame = frame
			for distance: float in [0.26, 0.65]:
				var origin := center + Vector2.DOWN * distance
				state["world_position"] = origin
				state["grid_position"] = Vector2i(origin.floor())
				state["pistol_ammo"] = game.BASE_PISTOL_CAPACITY
				crate["hits"] = 0
				game.active_projectiles.clear()
				game._spawn_pistol_shot(0)
				var shot: Dictionary = game.active_projectiles[0]
				for step in 12:
					if not game._advance_projectile(shot, 1.0 / 60.0):
						break
				assert(crate["hits"] == 1,
					"%s frame %d at %.2f tiles missed crate (shot height %.3f, crate top %.3f)"
					% [animation, frame, distance, shot["height"], crate["projectile_height"]])
	assert(is_equal_approx(crate["vault_height"], barrel["vault_height"]), "Crate and barrel provide the same cover height")
	print("Crate matches barrel cover and takes hits from every tested crouch frame at both distances.")
	scene.queue_free()
	quit()


func _check_cover_gaps(game: Node) -> void:
	var props: Array = game.world_barrels.filter(func(prop):
		return "_generated_cover_" in String(prop.get("footprint_key", ""))
	)
	assert(props.size() == game.generated_town.cover.size(), "All recording-scene cover must spawn")
	for index in props.size():
		var prop: Dictionary = props[index]
		for other_index in range(index + 1, props.size()):
			var other: Dictionary = props[other_index]
			var offset := (Vector2(prop["position"]) - Vector2(other["position"])).abs()
			var box_extents: Vector2 = prop.get("half_extents", Vector2.ZERO) + other.get("half_extents", Vector2.ZERO)
			var circle_radii: float = prop.get("collision_radius", 0.0) + other.get("collision_radius", 0.0)
			var gap := (offset - box_extents).max(Vector2.ZERO).length() - circle_radii
			assert(gap > 0.0 and (gap <= game.PROP_CLOSED_WALL_GAP or gap >= game.PROP_MIN_PASSAGE_WIDTH),
				"Cover %d and %d must read as closed or leave a walkable gap (actual %.3f)" % [index, other_index, gap])
	# Approach the three widened gaps from the yard, stopping just short of the shop walls.
	var approaches := [
		[Vector2(2.55, 3.84), Vector2(2.89, 3.84)],
		[Vector2(4.80, 4.38), Vector2(4.12, 4.38)],
		[Vector2(3.0, 5.70), Vector2(3.0, 5.11)],
	]
	for approach in approaches:
		var start: Vector2 = approach[0]
		var finish: Vector2 = approach[1]
		var reached: Vector2 = game._move_world_with_wall_slide(start, finish - start, "east", "west", "south", "north")
		assert(reached.is_equal_approx(finish), "Player must fit between cover on the way to %s" % finish)
