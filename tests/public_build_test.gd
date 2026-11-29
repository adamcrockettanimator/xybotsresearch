extends SceneTree

func _initialize() -> void:
	call_deferred("run_test")

func run_test() -> void:
	var scene = load("res://public_title.tscn").instantiate()
	root.add_child(scene)
	await process_frame
	assert(bool(get_meta("grudge_public_build", false)))
	assert(scene.get_node_or_null("/root/GrudgeMusic") != null)
	# A headless loop can consume its entire frame guard before disk loading
	# finishes. Join the background request before checking scene integration.
	if scene.arena_load_requested:
		scene.public_arena_resource = ResourceLoader.load_threaded_get(scene.PUBLIC_ARENA)
	scene._begin_public_match(-1)
	for frame in 600:
		if current_scene != null and current_scene.name == "GableCoffeeRecording":
			break
		await process_frame
	await process_frame
	await process_frame
	assert(current_scene != null)
	assert(current_scene.name == "GableCoffeeRecording")
	await process_frame
	await process_frame
	var game = current_scene.game
	game.set_process(false)
	assert(game._public_build())
	assert(current_scene.shared_enabled and not current_scene.split_sprites and current_scene.mode_label == null)
	assert(game.player_views[0].player_sprite.get_viewport() == current_scene.shared_target)
	assert(game.player_views[0].player_sprite.scale.is_equal_approx(Vector2.ONE))
	assert(not game.show_top_down_source_overlay)
	assert(not game.bot_decision_trace_enabled)
	assert(game._is_human_controlled_slot(0))
	assert(game.outdoor_town and game.town_waves_enabled and not game.clear_the_map_mode)
	assert(game.generated_town.cactus_positions.size() == 13, "The recording yard has all 13 authored cacti")
	assert(game.generated_town.cover.size() == 18, "The recording yard has all 18 cover placements")
	assert(not game.generated_town.grass_clumps.is_empty(), "The recording yard has its authored grass")
	assert(game.world_barrels.filter(func(prop: Dictionary) -> bool: return prop.get("cactus_hazard", false)).size() == 13)
	assert(game.world_barrels.filter(func(prop: Dictionary) -> bool: return String(prop.get("footprint_key", "")).contains("_generated_cover_")).size() == 18)
	assert(game.options_overlay.get_node_or_null("PauseBroadside/TownWavesCheck") == null)
	var start := InputEventJoypadButton.new()
	start.button_index = JOY_BUTTON_START
	start.pressed = true
	root.push_input(start)
	game._process(0.016)
	assert(game.match_paused and game.options_overlay.visible)
	assert(not game.scoreboard_labels[0].visible)
	game.held_keycodes[KEY_ESCAPE] = true
	game._process(0.016)
	game.held_keycodes[KEY_ESCAPE] = false
	assert(not game.match_paused)
	game.player_states[0]["coins"] = 20
	game.player_states[0]["health"] = 2
	game.held_keycodes[KEY_Q] = true
	game._update_scoreboard_shop_input()
	assert(game.player_states[0]["health"] == 3)
	assert(game.player_states[0]["coins"] == 15)
	game.held_keycodes[KEY_Q] = false
	game.held_keycodes[KEY_E] = true
	game._update_scoreboard_shop_input()
	assert(game.player_states[0]["coins"] == 5)
	assert(game.player_states[0]["machine_gun_ammo"] > 0)
	game.held_keycodes[KEY_E] = false
	game._advance_town_waves(5.1)
	assert(game.town_wave_number == 1 and game._living_enemy_count() > 0)
	_check_fence_ingress(game)
	game.active_projectiles.clear()
	var player_position: Vector2 = game.player_states[0]["world_position"]
	game.world_coins.append({"id": 100001, "position": player_position, "value": 2})
	game.world_coins.append({"id": 100002, "position": player_position + Vector2(2, 0), "value": 1})
	game.world_hearts.append({"id": 100003, "position": player_position + Vector2(2, 0)})
	game.world_hearts.append({"id": 100004, "position": player_position + Vector2(2, 0), "full_health": true})
	game.world_barrel_guns.append({"id": 100005, "position": Vector2(-0.10, 1.5), "ammo": 5})
	for index in range(1, game.player_joined.size()):
		game.player_joined[index] = false
	game.bot_bark_player.stop()
	game._advance_town_waves(2.99)
	assert(game.wave_choices.is_empty() and not game.wave_upgrade_picker.visible)
	game.player_states[0]["coins"] = 5
	game._collect_combat_pickups(0.016)
	assert(game.world_coins.size() == 1 and game.player_states[0]["coins"] == 7)
	game.bot_bark_player.stream = game.wave_upgrade_picker.confirmation_sound.stream
	game.bot_bark_player.play()
	game._advance_town_waves(0.02)
	assert(game.wave_choices.is_empty(), "Finish the active voice line before showing upgrades")
	game.bot_bark_player.stop()
	game._advance_town_waves(0.0)
	assert(game.wave_choices.size() == 2 and game.wave_upgrade_picker.visible)
	assert(game.wave_upgrade_picker.find_children("*", "TextureRect").is_empty())
	assert(game.world_coins.size() == 1 and game.world_hearts.size() == 2 and game.world_barrel_guns.size() == 1)
	game._select_wave_upgrade(0)
	game._advance_town_waves(game.TOWN_WAVE_CONFIRM_SECONDS)
	assert(game.town_wave_countdown == 3.0)
	game._advance_town_waves(2.99)
	assert(game.town_wave_number == 1)
	game._advance_town_waves(0.02)
	assert(game.town_wave_number == 2 and game.town_wave_active)
	assert(game.world_coins.size() == 1 and game.world_hearts.size() == 2 and game.world_barrel_guns.size() == 1)
	game._age_town_drops(19.99)
	assert(game._town_drop_visible(game.world_coins[0]))
	assert(_blink_changes(game, 28.0) > _blink_changes(game, 20.0))
	game._age_town_drops(10.0)
	assert(game.world_coins.size() == 1 and game.world_barrel_guns.size() == 1)
	var debris_before: int = game.active_wall_debris.size()
	game._age_town_drops(0.02)
	assert(game.world_coins.is_empty() and game.world_hearts.is_empty() and game.world_barrel_guns.is_empty())
	assert(game.active_wall_debris.size() == debris_before + 20)
	assert(current_scene.find_child("WaveUpgradeHUD", true, false) == null)
	_check_staggered_fence_ingress(game)
	print("Public Gable Coffee build passed, including fence ingress, text-only upgrades and expiring loot")
	quit()


func _blink_changes(game: Node, start: float) -> int:
	var changes := 0
	var visible: bool = game._town_drop_visible({"drop_age": start})
	for step in range(1, 200):
		var next: bool = game._town_drop_visible({"drop_age": start + step * 0.01})
		changes += int(next != visible)
		visible = next
	return changes


func _check_fence_ingress(game: Node) -> void:
	var enemy: Dictionary = game.player_states[1]
	var entry: Dictionary = enemy["wave_entry"]
	var crossing: Vector2 = entry["crossing"]
	var inward: Vector2 = entry["inward"]
	var player: Dictionary = game.player_states[0]
	var old_position: Vector2 = player["world_position"]
	var old_yaw: float = player["continuous_camera_yaw"]
	assert(not game._is_open_cell(enemy["grid_position"]))
	player["world_position"] = crossing + inward * 0.39
	player["grid_position"] = Vector2i(Vector2(player["world_position"]).floor())
	player["continuous_camera_yaw"] = Vector2.UP.angle_to(-inward)
	player["health"] = 3
	enemy["health"] = 3
	game._render_all_player_views()
	assert(game.player_views[0]["opponent_sprites"][1].visible, "An exterior enemy is visible through the fence")
	game._update_bot_input(1, 1.0 / 60.0)
	assert(game.bot_inputs[1]["fire"], "An approaching enemy can fire through the fence")
	assert(not game._player_can_collect_pickup({"world_position": crossing + inward * 0.04}, crossing - inward * 0.02))
	_check_fence_shot(game, 0, 1, -inward)
	_check_fence_shot(game, 1, 0, inward)
	player["dive_active"] = true
	player["dive_elapsed"] = 0.0
	player["dive_direction"] = -inward
	for frame in 70:
		game._advance_dive_roll(0, 1.0 / 60.0, false)
	assert(game._is_open_cell(player["grid_position"]), "Human rolls stay inside")
	player["world_position"] = crossing + inward * 0.39
	player["grid_position"] = Vector2i(Vector2(player["world_position"]).floor())
	player["health"] = 10
	var fired_outside := false
	var vaulted := false
	var initial_ammo: int = enemy["pistol_ammo"]
	for frame in 180:
		game._process(1.0 / 60.0)
		vaulted = vaulted or not enemy.get("dive_vault", {}).is_empty()
		if not game._is_open_cell(enemy["grid_position"]) and int(enemy["pistol_ammo"]) < initial_ammo:
			fired_outside = true
		if not enemy.has("wave_entry"):
			break
	assert(fired_outside, "The approaching enemy can fire from outside")
	assert(vaulted and game._is_open_cell(enemy["grid_position"]) and not enemy.has("wave_entry"),
		"The first enemy crosses the fence within three seconds even with a clear shot at the player")
	player["world_position"] = old_position
	player["grid_position"] = Vector2i(old_position.floor())
	player["continuous_camera_yaw"] = old_yaw
	player["character_is_crouching"] = false


func _check_staggered_fence_ingress(game: Node) -> void:
	game.town_wave_number = game.TOWN_WAVE_ROSTERS.size() - 1
	assert(game._spawn_town_wave())
	var count: int = game._living_enemy_count()
	assert(count == 8, "The full roster fits the exterior approaches")
	game.player_states[0]["health"] = 100
	var launch_frames := PackedInt32Array()
	launch_frames.resize(count)
	launch_frames.fill(-1)
	const STEP := 1.0 / 60.0
	for frame in 330:
		game._process(STEP)
		var remaining := 0
		for index in range(1, count + 1):
			var enemy: Dictionary = game.player_states[index]
			if game.wave_run_finished:
				assert(not game.bot_inputs.get(index, {}).get("fire", false), "Survivors stop shooting after the player falls")
			if not enemy.has("wave_entry"):
				continue
			remaining += 1
			if launch_frames[index - 1] < 0 and not enemy.get("dive_vault", {}).is_empty():
				launch_frames[index - 1] = frame
		if not game.wave_run_finished and launch_frames[3] >= 0:
			game._begin_combat_death(0, 1)
		if remaining == 0:
			break
	assert(game.wave_run_finished)
	launch_frames.sort()
	assert(launch_frames[0] >= 0, "Every enemy launched a fence dive")
	print("Fence dive start frames at 60 Hz: ", launch_frames)
	for index in range(1, count):
		assert((launch_frames[index] - launch_frames[index - 1]) * STEP >= 0.20,
			"Enemy fence dives start at least 0.20 seconds apart: %s" % [launch_frames])
	for index in range(1, count + 1):
		var enemy: Dictionary = game.player_states[index]
		assert(not enemy.has("wave_entry") and game._is_open_cell(enemy["grid_position"]),
			"Every enemy lands inside, including after the player falls")


func _check_fence_shot(game: Node, owner: int, target: int, direction: Vector2) -> void:
	var origin: Vector2 = game.player_states[owner]["world_position"]
	var shot := {"owner": owner, "position": origin, "spawn_position": origin,
		"direction": direction, "height": 0.72, "storefront_world_height": 0.26, "lifetime": 1.0}
	for step in 30:
		if not game._advance_projectile(shot, 1.0 / 60.0):
			break
	assert(game.player_states[target]["health"] == 2, "Gunfire crosses the fence from either side")
