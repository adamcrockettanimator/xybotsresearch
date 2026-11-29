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
	var town: GeneratedTown = game.generated_town
	var building := town.buildings[0]
	var outside := Vector2(0.0, building.direction())
	var wall_x := building.door_x() - building.door_half_width() - 0.03 if building.faces_south else building.door_x() + building.door_half_width() + 0.03
	var front := Vector2(wall_x, building.frontage())
	var rear := Vector2(wall_x, building.rear_wall_y())
	_expect_impact(game, front, -outside, 0.30, 0.32, "front siding")
	_expect_impact(game, rear, outside, 0.30, 0.32, "rear siding")
	_expect_impact(game, Vector2(building.door_x(), building.frontage()), -outside, 0.30, 0.32, "front door")
	var window_x := building.ground_windows()[0].get_center().x
	# Clear the bench seat and hit the strip of siding below the window.
	_expect_impact(game, Vector2(window_x, building.frontage()), -outside, 0.30, 0.20, "siding below window")
	var rail_side_x := float(building.footprint.end.x) - 0.08 if building.faces_south else float(building.footprint.position.x) + 0.08
	_expect_impact(game, Vector2(rail_side_x, building.frontage()), -outside, 0.80, 0.32, "siding above handrail")
	var west := Vector2(building.footprint.position.x, Rect2(building.footprint).get_center().y)
	_expect_impact(game, west, Vector2.RIGHT, 0.30, 0.32, "side siding")

	var post_count := 0
	for member in building.porch_members():
		if not member.get("porch_post", false):
			continue
		post_count += 1
		var corners := TownBuildingStyle.porch_timber_corners(member)
		var center := (corners[0] + corners[2]) * 0.5
		var face := center + outside * building.porch_post_width() * 0.5
		_expect_impact(game, face, -outside, 0.30, 0.34, "porch post")
		var side := Vector2.LEFT if center.x < building.porch().get_center().x else Vector2.RIGHT
		_expect_impact(game, center + side * building.porch_post_width() * 0.5, -side, 0.30, 0.34, "side of porch post")
		var start := face + outside * 0.20
		var stopped: Vector2 = game._move_world_with_wall_slide(start, -outside * 0.30, "east", "west", "south", "north")
		assert(stopped.is_equal_approx(face + outside * float(game.PLAYER_CAPSULE_RADIUS)), "Post capsule clearance")
		assert(game._nearest_projectile_wall_distance(start, -outside, 0.30, float(member["variant"]["top"]) + 0.01) > 0.30, "Shot above post")
	assert(post_count == 2, "Both deck supports were exercised")

	var rail_y: float = building.porch_rail_spans()[0]["a"].y
	var guarded_side := 1.0 if building.faces_south else -1.0
	var rail_center := Vector2(building.porch().get_center().x, rail_y)
	var gap := rail_center + Vector2(guarded_side * 0.132, 0.0)
	_expect_hit_through_rail(game, gap + outside * 0.42, gap - outside * 0.18, 0.24)
	_expect_hit_through_rail(game, gap - outside * 0.18, gap + outside * 0.42, 0.24)
	var baluster := rail_center + Vector2(guarded_side * 0.25, 0.0)
	_expect_impact(game, baluster + outside * 0.0125, -outside, 0.25, 0.24, "porch baluster")
	_expect_impact(game, gap + outside * building.porch_post_width() * 0.5, -outside, 0.25, 0.2875, "porch handrail")
	var rail_approach := gap + outside * 0.20
	var rail_stop: Vector2 = game._move_world_with_wall_slide(rail_approach, -outside * 0.30, "east", "west", "south", "north")
	assert((rail_stop - gap).dot(outside) >= float(game.PLAYER_CAPSULE_RADIUS) - 0.001, "The full rail still blocks ordinary walking")

	var entrance := Vector2(building.door_x(), building.frontage()) + outside * building.porch_depth
	var approach := entrance + outside * 0.15
	var reached: Vector2 = game._move_world_with_wall_slide(approach, -outside * 0.30, "east", "west", "south", "north")
	assert(reached.is_equal_approx(approach - outside * 0.30), "Clear porch entrance beside the freestanding post")
	print("Gable Coffee wall and timber impacts, shots through rail gaps, and porch movement passed.")
	scene.queue_free()
	quit()


func _expect_hit_through_rail(game: Node, origin: Vector2, target: Vector2, height: float) -> void:
	var direction := origin.direction_to(target)
	var target_cell := Vector2i(target.floor())
	game.player_states[0]["world_position"] = origin
	game.player_states[0]["grid_position"] = Vector2i(origin.floor())
	game.player_states[1] = game._make_player_state(1, target_cell, 0)
	game.player_states[1]["world_position"] = target
	game.player_states[1]["health"] = 3
	game.player_joined[1] = true
	game.active_projectiles.append({
		"id": -1, "owner": 0, "position": origin, "spawn_position": origin, "direction": direction,
		"height": (height - game.town_walk_height(origin)) / game.TOWN_PROJECTILE_HEIGHT_SCALE,
		"storefront_world_height": height, "lifetime": 1.0, "crouched": true,
	})
	for frame in 12:
		game._process_combat(1.0 / 60.0)
		if game.active_projectiles.is_empty():
			break
	assert(game.player_states[1]["health"] == 2, "A low shot through the visible gap reaches the other actor")
	game.player_joined[1] = false


func _expect_impact(game: Node, point: Vector2, direction: Vector2, distance: float, height: float, label: String) -> void:
	var origin := point - direction * distance
	game.player_states[0]["world_position"] = origin
	game.player_states[0]["grid_position"] = Vector2i(origin.floor())
	game.player_states[0]["continuous_camera_yaw"] = Vector2.UP.angle_to(direction)
	assert(is_equal_approx(game._nearest_projectile_wall_distance(origin, direction, distance + 0.01, height), distance), label + " blocks the projectile at its surface")
	game.active_wall_bullet_holes.clear()
	game.active_wall_impact_smokes.clear()
	game.active_wall_debris.clear()
	game.active_projectiles.append({
		"id": -1, "owner": 0, "position": origin, "direction": direction,
		"height": (height - game.town_walk_height(origin)) / game.TOWN_PROJECTILE_HEIGHT_SCALE,
		"storefront_world_height": height, "lifetime": 1.0,
	})
	for frame in 12:
		game._process_combat(1.0 / 60.0)
		if game.active_projectiles.is_empty():
			break
	assert(game.active_projectiles.is_empty(), label + " consumes the projectile")
	assert(game.active_wall_bullet_holes.size() == 1, label + " leaves a bullet hole")
	var hole: Dictionary = game.active_wall_bullet_holes[0]
	assert(Vector2(hole["position"]).is_equal_approx(point), label + " records the contact point")
	game._render_all_player_views()
	var renderer: Node = game.coordinate_renderers[0]
	assert(renderer.runtime_wall_impact_layer(hole["wall_edge_key"], direction) >= 0, label + " resolves to a visible surface")
	assert(renderer.runtime_wall_impact_layer(hole["wall_edge_key"], -direction) < 0, label + " hides an opposite-side impact")
	var sprite: Sprite2D = game.player_views[0]["combat_nodes"].get("wall_hole_%d" % hole["id"])
	assert(is_instance_valid(sprite) and sprite.visible, label + " displays its impact decal")
	var dust_visible := false
	for smoke: Dictionary in game.active_wall_impact_smokes:
		var dust: Sprite2D = game.player_views[0]["combat_nodes"].get("wall_smoke_%d" % smoke["id"])
		dust_visible = dust_visible or (is_instance_valid(dust) and dust.visible)
	assert(dust_visible, label + " displays impact dust")
