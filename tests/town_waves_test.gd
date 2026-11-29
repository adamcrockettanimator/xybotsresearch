extends SceneTree
func _initialize() -> void:
	call_deferred("run")
func run() -> void:
	var scene := (load("res://outdoor_town.tscn") as PackedScene).instantiate()
	root.add_child(scene)
	await process_frame
	await process_frame
	var game: Node = scene.get_node("CoordinateFrameGame")
	game.set_process(false)
	assert(not game.town_waves_enabled)
	assert(game.player_joined[0] and not game.player_joined[1])
	assert(game.options_overlay.get_node("PauseBroadside/TownWavesCheck") is CheckBox)
	game._set_town_waves_enabled(true)
	game._advance_town_waves(5.1)
	assert(game.town_wave_active and game.town_wave_number == 1)
	_expect_roster(game, ["weak"])
	for frame in range(3):
		game._process(0.016)
	game._update_combat_hud()
	assert(game.combat_round_timer_labels[0].visible and "WAVE 1" in game.combat_round_timer_labels[0].text)
	var origin: Vector2 = game._player_state_world_position(game.player_states[0])
	assert(game._player_state_world_position(game.player_states[1]).distance_to(origin) >= 2.9)
	game._update_bot_input(1, 0.016)
	assert(game.bot_brains.has(1))
	_defeat_remaining_enemies(game)
	game._process(game.DEATH_FALL_SECONDS * 0.5)
	assert(game.town_wave_active and game.wave_choices.is_empty() and not game.wave_upgrade_picker.visible)
	game._process(game.DEATH_FALL_SECONDS * 0.51)
	var opponent: AnimatedSprite2D = game.player_views[0]["opponent_sprites"][1]
	assert(String(opponent.animation).begins_with("Death"))
	assert(opponent.frame == opponent.sprite_frames.get_frame_count(opponent.animation) - 1)
	assert(game.town_wave_active and game.wave_choices.is_empty())
	game.bot_bark_player.stop()
	game.active_projectiles.clear()
	game._advance_town_waves(game.TOWN_WAVE_CLEAR_SECONDS)
	assert(not game.town_wave_active and game.town_wave_countdown == 0.0,
		"Picker still waiting (clear %.2f, death %.2f, enemies %d)" %
		[game.wave_clear_elapsed, game.player_states[1]["death_timer"], game._living_enemy_count()])
	assert(game.wave_choices.size() == 2 and game.wave_choices[0] != game.wave_choices[1])
	assert(game.wave_upgrade_picker.visible)
	game._advance_town_waves(100.0)
	assert(game.town_wave_countdown == 0.0 and game.town_wave_number == 1)
	game.wave_choices.assign(["health", "ammo"])
	game.wave_upgrade_picker.present(game.wave_choices, 1)
	var picker: Control = game.wave_upgrade_picker
	for card: Button in picker.cards:
		assert(card.get_theme_stylebox("normal").shadow_size > 0 and card.offset_top == 0.0)
	var event := InputEventJoypadButton.new()
	event.button_index = JOY_BUTTON_LEFT_SHOULDER
	event.pressed = true
	root.push_input(event)
	assert(picker.visible and picker.prompts[0].text == "CHOSEN")
	assert(picker.cards[0].disabled and picker.cards[1].disabled)
	var chosen_style: StyleBoxFlat = picker.cards[0].get_theme_stylebox("disabled")
	var other_style: StyleBoxFlat = picker.cards[1].get_theme_stylebox("disabled")
	assert(chosen_style.shadow_size == 0 and other_style.shadow_size > 0)
	assert(picker.cards[0].offset_top == 2.0 and picker.cards[0].offset_bottom == 2.0)
	assert(picker.cards[1].offset_top == 0.0 and picker.cards[1].offset_bottom == 0.0)
	assert(chosen_style.bg_color.v > other_style.bg_color.v and is_zero_approx(other_style.bg_color.s))
	var other_ink: Color = picker.titles[1].get_theme_color("font_color")
	assert(is_zero_approx(other_ink.s) and other_ink.v < other_style.bg_color.v)
	assert(picker.confirmation_sound.playing)
	event.button_index = JOY_BUTTON_RIGHT_SHOULDER
	root.push_input(event)
	assert(game.wave_upgrades.rank("ammo") == 0 and game.wave_upgrades.rank("health") == 1)
	game._advance_town_waves(game.TOWN_WAVE_CONFIRM_SECONDS * 0.5)
	assert(picker.visible and game.town_wave_countdown == 0.0)
	game._advance_town_waves(game.TOWN_WAVE_CONFIRM_SECONDS * 0.5)
	assert(game.wave_choices.is_empty() and not game.wave_upgrade_picker.visible)
	assert(game.town_wave_countdown == game.TOWN_WAVE_NEXT_SECONDS)
	assert(game.player_states[0].max_health == 4 and game.player_states[0].health == 4)
	assert("Bigger Heart" in game.pause_upgrade_list.get_parsed_text().replace("\u00a0", " "))
	assert("[img" not in game.pause_upgrade_list.text)
	game._advance_town_waves(game.TOWN_WAVE_NEXT_SECONDS)
	assert(game.town_wave_active and game.town_wave_number == 2)
	_expect_roster(game, ["weak", "weak"])
	var player: Dictionary = game.player_states[0]
	var enemy: Dictionary = game.player_states[1]
	var origin_cell: Vector2i = player.grid_position
	var original_enemy_position: Vector2 = enemy.world_position
	var original_enemy_cell: Vector2i = enemy.grid_position
	enemy["world_position"] = player.world_position
	enemy["grid_position"] = origin_cell
	enemy["health"] = 3
	game.wave_upgrades.ranks.merge({"spread": 2, "fire": 1, "kill_heal": 1, "kill_reload": 1})
	game._spawn_pistol_shot(0)
	assert(game.active_projectiles.size() == 3 and player.pistol_ammo == 5)
	assert(game.wave_run_counts[&"shots"] == 3)
	game._start_pistol_reload(player)
	game._start_pistol_reload(player)
	assert(game.wave_run_counts[&"reloads"] == 1)
	var shot: Dictionary = game.active_projectiles[1]
	assert(shot.incendiary and game.active_projectiles[0].direction != shot.direction)
	player["health"] = 2
	assert(game._apply_projectile_hit(1, shot.direction, 0, {"incendiary": true}))
	enemy["world_position"] = original_enemy_position
	enemy["grid_position"] = original_enemy_cell
	game._advance_upgrade_effects(1, enemy, 1.01)
	assert(enemy.health == 1 and not game.active_blood_splatters.is_empty())
	game._advance_upgrade_effects(1, enemy, 1.01)
	assert(enemy.is_dying and player.health == 3 and player.pistol_ammo == 6)
	assert(game.wave_run_counts[&"green"] == 1)
	for shot_in_flight: Dictionary in game.active_projectiles:
		shot_in_flight["lifetime"] = 0.0
	game._process_combat(0.01)
	assert(game.wave_run_counts[&"misses"] == 3)
	game.wave_upgrades.ranks["regen"] = 1
	game._advance_upgrade_effects(0, player, 10.0)
	assert(player.health == 4)
	game.active_projectiles.clear()
	for roster in [
		["weak", "weak", "weak"],
		["weak", "weak", "weak", "clever"],
		["weak", "weak", "weak", "clever", "clever"],
		["weak", "weak", "weak", "clever", "clever", "strong"],
	]:
		_defeat_remaining_enemies(game)
		game._process_combat(game.DEATH_FALL_SECONDS + 0.01)
		game._advance_town_waves(0.016)
		game.bot_bark_player.stop()
		game.active_projectiles.clear()
		game._advance_town_waves(game.TOWN_WAVE_CLEAR_SECONDS)
		assert(game.wave_choices.size() == 2 and not picker.cards[0].disabled and not picker.cards[1].disabled)
		game.wave_choices.assign(["speed", "ammo"])
		game._select_wave_upgrade(0)
		game._advance_town_waves(game.TOWN_WAVE_CONFIRM_SECONDS)
		game._advance_town_waves(game.TOWN_WAVE_NEXT_SECONDS)
		_expect_roster(game, roster)

	# Destroy a real cover prop and restore its collision and visible footprint.
	var prop: Dictionary
	for candidate: Dictionary in game.world_barrels:
		if candidate.has("footprint_key") and game._nearest_joined_player_distance(candidate.position, true) > 1.0:
			prop = candidate
			break
	assert(not prop.is_empty())
	for hit in range(game.BARREL_HIT_POINTS):
		game._damage_barrel(prop.id, Vector2.RIGHT, prop.position, 0.2, 0)
	assert(not game.world_barrels.has(prop) and game.broken_town_props.has(prop))
	var props_broken := 0
	for key: StringName in [&"barrels", &"crates", &"cacti", &"furniture"]:
		props_broken += int(game.wave_run_counts.get(key, 0))
	assert(props_broken == 1)
	game.wave_choices.assign(["prop_respawn", "ammo"])
	game._select_wave_upgrade(0)
	game._advance_town_waves(game.TOWN_WAVE_CONFIRM_SECONDS)
	assert(game.world_barrels.has(prop) and prop.hits == 0)
	assert(not game.broken_town_props.has(prop))
	var respawn: Dictionary = game._combat_respawn_destination(0)
	assert(not respawn.is_empty() and game._respawn_cell_is_safe(0, respawn.cell))

	# Collect one of each item at the player's position.
	var pickups_before: Dictionary = game.wave_run_counts.duplicate()
	game.world_coins.clear()
	game.world_hearts.clear()
	game.world_barrel_guns.clear()
	player["health"] = 1
	game.world_coins.append({"position": player.world_position, "value": 3})
	game.world_hearts.append({"position": player.world_position})
	game.world_hearts.append({"position": player.world_position, "full_health": true})
	game.world_barrel_guns.append({"position": player.world_position})
	game._collect_combat_pickups(0.0)
	assert(game.wave_run_counts[&"coins"] == int(pickups_before.get(&"coins", 0)) + 3)
	for pickup: StringName in [&"hearts", &"full_health", &"dual_pistols"]:
		assert(game.wave_run_counts[pickup] == int(pickups_before.get(pickup, 0)) + 1)

	# Count each kill against both its type and the voice assigned to its bark bank.
	var counted_voices := {}
	for index in range(1, 7):
		var target: Dictionary = game.player_states[index]
		var voice: String = target["voice_actor"]
		var key := StringName("voice_" + voice)
		var before := int(game.wave_run_counts.get(key, 0))
		target["health"] = 1
		assert(game._apply_player_damage(index, Vector2.RIGHT, 0))
		assert(game.wave_run_counts[key] == before + 1)
		counted_voices[voice] = true
	assert(counted_voices.size() == 4)

	# An enemy's last shot can still kill Bart after its death fall has finished.
	_defeat_remaining_enemies(game)
	game._process_combat(game.DEATH_FALL_SECONDS + 0.01)
	game.world_hearts.clear()
	player["health"] = 1
	var killer_slot := 4
	assert(game.player_states[killer_slot]["enemy_type"] == "clever")
	game.player_states[killer_slot]["voice_actor"] = "rowan"
	game.player_states[killer_slot]["world_position"] = player.world_position
	game.player_states[killer_slot]["grid_position"] = player.grid_position
	game.active_projectiles.append({
		"owner": killer_slot, "position": player.world_position - Vector2(0.26, 0.0),
		"direction": Vector2.RIGHT, "crouched": true, "lifetime": 0.2,
	})
	game._advance_town_waves(0.016)
	assert(game.wave_choices.is_empty() and not game.wave_upgrade_picker.visible)
	game._process_combat(0.05)
	assert(player.is_dying and game.wave_choices.is_empty())
	var summary: Control = game.wave_run_summary
	var elapsed: float = game.wave_run_elapsed
	assert(game.wave_run_finished and not summary.visible and player.death_phase == "fall")
	var sprite: AnimatedSprite2D = game.player_views[0]["player_sprite"]
	var last_frame := sprite.sprite_frames.get_frame_count(&"DeathN") - 1
	game._process(game.DEATH_FALL_SECONDS * 0.5)
	assert(sprite.animation == &"DeathN" and sprite.frame > 0 and sprite.frame < last_frame)
	game._process(game.DEATH_FALL_SECONDS * 0.5)
	assert(sprite.frame == last_frame and not summary.visible)
	game._process(game.TOWN_WAVE_DEATH_HOLD_SECONDS * 0.99)
	assert(sprite.frame == last_frame and not summary.visible)
	game._process(game.TOWN_WAVE_DEATH_HOLD_SECONDS * 0.02)
	assert(summary.visible and summary.waves_played == 6)
	assert(summary.modulate.a == 0.0 and not summary.accepts_input())
	assert(summary.killer_line.text == "Killed by Yellow Rowan")
	assert(summary.values[&"dual_pistols"].get_parent().get_child_count() == 2)
	assert(summary.values[&"full_health"].get_parent().get_child_count() == 2)
	assert("5 cleared" in summary.run_line.text)
	var upgrade_text: String = summary.upgrade_list.get_parsed_text().replace("\u00a0", " ")
	assert("Bigger Heart" in upgrade_text and "Quick Feet ×4" in upgrade_text)
	assert("[img" not in summary.upgrade_list.text)
	assert(summary.values[&"enemy_hits"].text == "1")
	assert(summary.values[&"full_health"].text == str(game.wave_run_counts[&"full_health"]))
	assert(summary.values[&"dual_pistols"].text == str(game.wave_run_counts[&"dual_pistols"]))
	assert(summary.values[&"green"].text == "4" and summary.values[&"misses"].text == "3")
	assert(summary.values[&"yellow"].text == "2" and summary.values[&"red"].text == "1")
	for voice: String in counted_voices:
		assert(int(summary.values[StringName("voice_" + voice)].text) >= 1)
	await summary.fade.finished
	assert(summary.accepts_input() and is_equal_approx(summary.modulate.a, 1.0))
	game._process(10.0)
	assert(summary.visible and player.is_dying and game.wave_run_elapsed == elapsed)
	var space := InputEventKey.new()
	space.keycode = KEY_SPACE
	space.pressed = true
	root.push_input(space)
	assert(not summary.visible and not game.wave_run_finished and game.town_wave_number == 0)
	assert(game.wave_run_counts.is_empty() and game.wave_run_elapsed == 0.0 and game.wave_upgrades.ranks.is_empty())
	assert(game._living_enemy_count() == 0 and game.town_wave_countdown == game.TOWN_WAVE_START_SECONDS)
	assert(not game.player_states[0].is_dying and game.player_states[0].health == 3)
	assert(game.player_states[0].max_health == 3 and game.player_states[0].pistol_capacity == 6)
	game._advance_town_waves(5.1)
	assert(game.town_wave_number == 1)
	_expect_roster(game, ["weak"])
	# Keep a survivor back until the summary opens, then watch it approach
	# while the fall, the final stats, and the dead player stay settled.
	var survivor: Dictionary = game.player_states[1]
	var body: Vector2 = game.player_states[0]["world_position"]
	var forward: Vector2 = game._view_forward_vector_for_state(game.player_states[0])
	var survivor_origin := body + forward * 2.3
	survivor["world_position"] = survivor_origin
	survivor["grid_position"] = Vector2i(survivor_origin.floor())
	survivor["pistol_ammo"] = 5
	game._start_pistol_reload(survivor)
	game._spawn_muzzle_smoke_particles(survivor_origin, -forward, 1, 0.0, &"right", 0.72)
	game.player_states[0]["health"] = 1
	assert(game._apply_player_damage(0, Vector2.RIGHT, -1, false, "a cactus"))
	game._advance_town_waves(0.0)
	game.player_states[0]["death_timer"] = game.DEATH_FALL_SECONDS + game.TOWN_WAVE_DEATH_HOLD_SECONDS
	game._process(0.016)
	assert(summary.killer_line.text == "Killed by a cactus")
	assert(is_equal_approx(summary.panel.get_theme_stylebox("panel").bg_color.a, 0.5))
	var final_counts: Dictionary = game.wave_run_counts.duplicate()
	assert(not survivor["reload_phase"].is_empty())
	var reload_elapsed: float = survivor["reload_elapsed"]
	var smoke: Dictionary = game.active_muzzle_smoke_particles[0]
	var smoke_frame: int = smoke["visual_frame"]
	for step in range(12):
		game._process(1.0 / 60.0)
	assert(survivor["reload_elapsed"] > reload_elapsed)
	assert(smoke["visual_frame"] > smoke_frame)
	for step in range(90):
		game._process(1.0 / 60.0)
	assert(survivor["reload_phase"].is_empty() and survivor["pistol_ammo"] == 6)
	assert(game.active_muzzle_smoke_particles.is_empty())
	assert(game.bot_brains[1]["state"] == "GATHER_AT_BODY" and not game.bot_inputs[1]["fire"])
	assert(Vector2(survivor["world_position"]).distance_to(body) < survivor_origin.distance_to(body))
	assert(game.player_states[0]["world_position"] == body and game.wave_run_counts == final_counts)
	await summary.fade.finished
	event.button_index = JOY_BUTTON_START
	root.push_input(event)
	assert(not summary.visible and not game.wave_run_finished)
	game._set_town_waves_enabled(false)
	assert(not game.town_waves_enabled and game._living_enemy_count() == 0)
	for index in range(1, game.player_joined.size()):
		assert(not game.player_joined[index])
	print("Town wave lifecycle passed")
	scene.queue_free()
	quit()


func _expect_roster(game: Node, expected: Array) -> void:
	var types: Array[String] = []
	for index in range(1, game.player_joined.size()):
		if game.player_joined[index]:
			assert(game.player_bots[index])
			types.append(game.player_states[index].enemy_type)
	assert(game._living_enemy_count() == expected.size() and types == expected)


func _defeat_remaining_enemies(game: Node) -> void:
	for index in range(1, game.player_joined.size()):
		if game.player_joined[index] and not game.player_states[index].is_dying:
			game.player_states[index]["health"] = 0
			game._begin_combat_death(index)
