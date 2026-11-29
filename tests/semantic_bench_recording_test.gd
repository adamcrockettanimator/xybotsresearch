extends SceneTree

const BENCH := preload("res://scripts/semantic_bench.gd")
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
	var town: GeneratedTown = game.generated_town
	assert(town.high_back_benches.size() == 1 and town.benches.size() == 1)
	assert(not game.show_town_ground_grid)
	var building := town.buildings[0]
	var placement := town.high_back_benches[0]
	var location: Vector2 = placement["position"]
	var half_extents := Vector2(BENCH.DEPTH, BENCH.WIDTH) * 0.5
	var lot := Rect2(building.footprint)
	var window := building.ground_windows()[0]
	assert(placement["outward"] == Vector2.LEFT)
	assert(lot.encloses(Rect2(location - half_extents, half_extents * 2.0)))
	assert(is_equal_approx(location.y, lot.get_center().y))
	assert(lot.end.x - location.x - half_extents.x < 0.02)
	var porch_bench := town.benches[0]
	assert(is_equal_approx(porch_bench.x, building.ground_windows()[0].get_center().x))
	assert(building.porch().encloses(Rect2(porch_bench - Vector2(0.165, 0.05), Vector2(0.33, 0.10))))

	var key: String = game.HIGH_BACK_BENCH_PREFIX + "0"
	var found := false
	var porch_prop: Dictionary
	for prop: Dictionary in game.world_barrels:
		if prop.get("footprint_key") == key:
			assert(prop["position"] == location)
			assert(Vector2(prop["half_extents"]).is_equal_approx(half_extents))
			assert(is_equal_approx(float(prop["vault_height"]), BENCH.HEIGHT))
			found = true
		elif prop.get("footprint_key") == "chair_semantic_bench_yard_0":
			porch_prop = prop
	assert(found and porch_prop.get("position") == porch_bench)

	var player_radius: float = game.PLAYER_CAPSULE_RADIUS
	var approach := location + Vector2.LEFT * (half_extents.x + player_radius + 0.10)
	var stopped: Vector2 = game._move_world_with_wall_slide(approach, location - approach, "east", "west", "south", "north")
	assert(is_equal_approx(stopped.distance_to(location), half_extents.x + player_radius))
	var front := Vector2(building.door_x(), building.frontage() + 0.21)
	var rear := Vector2(building.door_x(), building.rear_wall_y() - 0.21)
	for leg in range(8):
		var start := front.lerp(rear, float(leg) / 8.0)
		var finish := front.lerp(rear, float(leg + 1) / 8.0)
		var reached: Vector2 = game._move_world_with_wall_slide(start, finish - start, "east", "west", "south", "north")
		assert(reached.is_equal_approx(finish), "Seating blocks the route between the doors")

	var player_position := Vector2(building.door_x(), location.y - 0.48)
	game.player_states[0]["world_position"] = player_position
	game.player_states[0]["grid_position"] = Vector2i(player_position.floor())
	game.player_states[0]["continuous_camera_yaw"] = Vector2.UP.angle_to(location - player_position)
	game._render_all_player_views()
	var node: Node2D = game.semantic_lod_floor_outline_nodes.get("0:" + key)
	assert(is_instance_valid(node) and node.get_script() == BENCH and node.visible)
	assert(node.get_viewport() == scene.shared_target)
	assert(node.get_child_count() == 0)

	var pane := Vector2(window.get_center().x, building.frontage())
	var pane_id := building.window_id(0)
	for side: Vector2 in [Vector2.DOWN, Vector2.UP]:
		game.town_broken_windows.erase(pane_id)
		var landing := _dive_through_window(game, pane + side * 0.32, KEY_W if side == Vector2.DOWN else KEY_S)
		assert(game.town_broken_windows.has(pane_id), "Dive did not break the pane")
		assert((landing - pane).dot(side) < -0.25, "Dive did not clear the window and porch bench: %s" % landing)

	var outward := Vector2(0.0, building.direction())
	var guarded_side := 1.0 if building.faces_south else -1.0
	var firing_origin := porch_bench + outward * 0.58
	firing_origin.x = building.porch().get_center().x + guarded_side * 0.132
	game.aim_assist_enabled = false
	var deck_direction := Vector2(guarded_side, 0.0)
	var deck_origin := porch_bench - deck_direction * 0.32
	assert(is_equal_approx(game.town_walk_height(deck_origin), game.town_walk_height(porch_bench)))
	var deck_shot := _fire_porch_bench_shot(game, deck_origin, deck_direction,
		&"CrouchIdleE" if guarded_side > 0.0 else &"CrouchIdleW")
	assert(porch_prop["hits"] == 1, "Crouched pistol shot on the porch missed at height %.3f" % deck_shot["storefront_world_height"])
	for hit in range(1, game.BARREL_HIT_POINTS):
		var shot := _fire_porch_bench_shot(game, firing_origin, -outward,
			&"CrouchIdleN" if outward.y > 0.0 else &"CrouchIdleS")
		assert(porch_prop["hits"] == hit + 1,
			"Crouched pistol shot through the railing should hit the bench (shot height %.3f)" % shot["storefront_world_height"])
	assert(not game.world_barrels.any(func(prop: Dictionary) -> bool: return prop["id"] == porch_prop["id"]))
	game._render_all_player_views()
	var porch_node: Node2D = game.semantic_lod_floor_outline_nodes.get("0:" + porch_prop["footprint_key"])
	assert(is_instance_valid(porch_node) and not porch_node.visible, "Broken porch bench should disappear")
	print("Authored bench size and east wall placement, window vaults, porch bench and door route passed.")
	scene.queue_free()
	quit()


func _fire_porch_bench_shot(game: Node, muzzle_lane: Vector2, direction: Vector2, animation: StringName) -> Dictionary:
	var state: Dictionary = game.player_states[0]
	state["continuous_camera_yaw"] = Vector2.UP.angle_to(direction)
	state["character_is_crouching"] = true
	state["character_is_moving"] = false
	state["pistol_ammo"] = game.BASE_PISTOL_CAPACITY
	var sprite: AnimatedSprite2D = game.player_views[0]["player_sprite"]
	sprite.animation = animation
	sprite.frame = 0
	var muzzle: Dictionary = game._world_muzzle_anchor(0, muzzle_lane, direction, &"right")
	var origin := 2.0 * muzzle_lane - Vector2(muzzle["position"])
	state["world_position"] = origin
	state["grid_position"] = Vector2i(origin.floor())
	game.active_projectiles.clear()
	game._spawn_pistol_shot(0)
	var shot: Dictionary = game.active_projectiles[0]
	for step in 12:
		if not game._advance_projectile(shot, 1.0 / 60.0):
			break
	return shot


func _dive_through_window(game: Node, position: Vector2, movement_key: int) -> Vector2:
	game._bind_player_context(0)
	game.continuous_camera_yaw = 0.0
	game._set_player_world_position_for_current_view(position)
	game._save_player_context(0)
	game.held_keycodes[movement_key] = true
	game.held_keycodes[KEY_SPACE] = true
	const STEP := 1.0 / 60.0
	assert(game._advance_dive_roll(0, STEP, true))
	game._save_player_context(0)
	game.held_keycodes[KEY_SPACE] = false
	game.held_keycodes[movement_key] = false
	for frame in 66:
		if not game._advance_dive_roll(0, STEP, true):
			break
		game._save_player_context(0)
	return game.player_world_position
