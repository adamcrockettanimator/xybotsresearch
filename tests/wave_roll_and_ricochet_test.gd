extends SceneTree


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var game: Node = load("res://main.tscn").instantiate()
	root.add_child(game)
	game.set_process(false)
	game.clear_the_map_mode = false
	game._build_empty_grid_audit_wall_edges()
	game.world_barrels.clear()
	for index in range(game.player_joined.size()):
		game.player_joined[index] = index == 0
	var player: Dictionary = game.player_states[0]
	player["grid_position"] = Vector2i(2, 2)
	player["world_position"] = Vector2(2.5, 2.5)
	game._bind_player_context(0)

	game.wave_upgrades.ranks.merge({"roll_reload": 1, "roll_fire": 1, "roll_speed": 1, "ricochet": 2})
	player["pistol_ammo"] = 1
	game.held_keycodes[KEY_A] = true
	game.held_keycodes[KEY_SPACE] = true
	assert(game._advance_dive_roll(0, 0.1, true))
	assert(player.pistol_ammo == 6 and is_equal_approx(player.dive_elapsed, 0.125))
	assert(not game._dive_roll_invulnerable(player))
	game.held_keycodes[KEY_F] = true
	game._process_combat(0.001)
	assert(player.pistol_ammo == 5 and not game.active_projectiles.is_empty())
	assert(game.active_projectiles[0].ricochets_left == 2)
	game.held_keycodes.clear()
	game.active_projectiles.clear()
	for frame in range(13):
		player["dive_elapsed"] = (float(frame) + 0.5) / 12.0
		assert(game._dive_roll_invulnerable(player) == (frame >= 3 and frame <= 9))
	game.wave_upgrades.ranks["roll_invincible"] = 1
	assert(game._dive_roll_invulnerable(player))
	player["dive_active"] = false
	assert(not game._dive_roll_invulnerable(player))

	game.wave_upgrades.ranks.clear()
	var start := Vector2(1.5, 1.5)
	_start_test_roll(player, start)
	assert(game._advance_dive_roll(0, 0.4, false))
	var base_distance := start.distance_to(Vector2(player.world_position))
	_start_test_roll(player, start)
	game.wave_upgrades.ranks["roll_distance"] = 1
	assert(game._advance_dive_roll(0, 0.4, false))
	assert(is_equal_approx(start.distance_to(Vector2(player.world_position)), base_distance * 1.25))

	game.wave_upgrades.ranks["roll_recovery"] = 1
	player["dive_elapsed"] = 10.0 / 12.0
	assert(game._advance_dive_roll(0, 0.084, false))
	assert(is_equal_approx(player.dive_elapsed, 13.0 / 12.0))
	assert(not game._advance_dive_roll(0, 0.001, false))

	_start_test_roll(player, start)
	game.world_barrels.append(_prop(100, start + Vector2(0.5, 0.0)))
	game.wave_upgrades.ranks["roll_break"] = 1
	assert(game._advance_dive_roll(0, 0.4, false))
	assert(game.world_barrels.is_empty() and Vector2(player.world_position).x > 2.0)
	player["dive_active"] = false

	# A rectangular prop reflects a hit back into the horizontal plane even as it breaks.
	game.world_barrels.append(_prop(101, Vector2(2.1, 2.5)))
	game.wave_upgrades.ranks["prop_one_shot"] = 1
	var shot := _shot(Vector2(2.7, 2.5), Vector2.LEFT, 1)
	assert(game._advance_projectile(shot, 0.1))
	assert(game.world_barrels.is_empty())
	assert(shot.direction.is_equal_approx(Vector2.RIGHT) and shot.ricochets_left == 0)

	# A flaming hit ignites the prop without an immediate break, then burns it down.
	game.wave_upgrades.ranks.erase("prop_one_shot")
	var burning := _prop(102, Vector2(2.1, 2.5))
	game.world_barrels.append(burning)
	shot = _shot(Vector2(2.7, 2.5), Vector2.LEFT, 0)
	shot["incendiary"] = true
	assert(not game._advance_projectile(shot, 0.1))
	assert(burning.hits == 1 and burning.has("burn"))
	assert(game.active_blood_splatters.back().ember)
	game._advance_prop_fires(0.5)
	assert(burning.hits == 1)
	game._advance_prop_fires(0.5)
	assert(burning.hits == 2 and game.world_barrels.has(burning))
	game._advance_prop_fires(1.0)
	assert(not game.world_barrels.has(burning) and not burning.has("burn"))

	# Enemy, wall, then the same enemy again, with exactly two deflections.
	game.player_joined[1] = true
	var enemy: Dictionary = game.player_states[1]
	enemy["world_position"] = Vector2(2.0, 2.5)
	enemy["grid_position"] = Vector2i(2, 2)
	enemy["health"] = 3
	game.wall_edges[Vector2i(2, 2)][game.WALL_EDGE_E] = true
	game.wall_edges[Vector2i(3, 2)][game.WALL_EDGE_W] = true
	game.physical_wall_edges_cache_dirty = true
	shot = _shot(Vector2(2.7, 2.5), Vector2.LEFT, 2)
	assert(not game._advance_projectile(shot, 3.0 / game.PROJECTILE_SPEED))
	assert(enemy.health == 1 and shot.ricochets_left == 0)
	assert(shot.direction.is_equal_approx(Vector2.LEFT))

	print("Roll upgrades, one-shot prop damage and stacked horizontal ricochets passed")
	game.queue_free()
	quit()


func _start_test_roll(player: Dictionary, origin: Vector2) -> void:
	player["world_position"] = origin
	player["grid_position"] = Vector2i(origin.floor())
	player["dive_active"] = true
	player["dive_elapsed"] = 0.0
	player["dive_direction"] = Vector2.RIGHT
	player.erase("dive_vault")


func _prop(id: int, center: Vector2) -> Dictionary:
	return {"id": id, "position": center, "half_extents": Vector2(0.1, 0.1), "projectile_height": 0.8}


func _shot(origin: Vector2, direction: Vector2, bounces: int) -> Dictionary:
	return {"owner": 0, "position": origin, "direction": direction, "height": 0.4,
		"crouched": true, "lifetime": 1.0, "ricochets_left": bounces}
