extends SceneTree


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var scene := (load("res://generated_coffee_town.tscn") as PackedScene).instantiate()
	root.add_child(scene)
	await process_frame
	var game: Node = scene.get_node("CoordinateFrameGame")
	game.set_process(false)
	game._set_town_waves_enabled(true)
	var player: Dictionary = game.player_states[0]
	game.wave_upgrades.ranks["spread"] = 2
	_pick(game, "permanent_dual")
	assert(game.wave_upgrades.rank("permanent_dual") == 1 and player.machine_gun_ammo == 12)

	for round_index in range(12):
		game.active_projectiles.clear()
		game._spawn_pistol_shot(0)
		assert(player.machine_gun_ammo == 11 - round_index and game.active_projectiles.size() == 3)
		var first: Dictionary = game.active_projectiles[0]
		var middle: Dictionary = game.active_projectiles[1]
		assert(first.direction != middle.direction)
		var expected_side := -1.0 if round_index % 2 == 0 else 1.0
		for projectile: Dictionary in game.active_projectiles:
			assert(projectile.dual_wield_barrel_sign == expected_side)
			assert(projectile.muzzle_hand == (&"left" if expected_side < 0.0 else &"right"))
	game.active_projectiles.clear()
	assert(game._uses_dual_pistols(player) and player.reload_phase == "open")
	game._update_combat_hud()
	assert(game.combat_ammo_icons[0].get_node("Rounds").text == "0")
	assert(game.combat_ammo_second_icons[0].visible)
	game._spawn_pistol_shot(0)
	assert(game.active_projectiles.is_empty())

	for round_number in range(1, 13):
		while player.machine_gun_ammo < round_number:
			assert(not String(player.reload_phase).is_empty())
			game._advance_pistol_reload(player, float(player.reload_timer) + 0.001)
		assert(player.machine_gun_ammo == round_number)
		assert(player.reload_frame >= 1 and player.reload_frame <= 19)
	game._advance_pistol_reload(player, 1.0)
	assert(player.reload_phase == "" and player.machine_gun_ammo == 12)

	player["machine_gun_ammo"] = 0
	game.wave_upgrades.ranks["speedload"] = 1
	game._start_pistol_reload(player)
	game._advance_pistol_reload(player, 0.21)
	assert(player.machine_gun_ammo == 12 and player.reload_phase == "bullet")
	game._advance_pistol_reload(player, 1.0)
	assert(player.reload_phase == "")

	player["machine_gun_ammo"] = 9
	_pick(game, "ammo")
	assert(player.machine_gun_ammo == 11 and game._dual_pistol_capacity(player) == 14)
	game.wave_upgrades.ranks.erase("speedload")
	game._start_pistol_reload(player)
	game._advance_pistol_reload(player, 2.0)
	assert(player.machine_gun_ammo == 14 and player.reload_phase == "")
	_pick(game, "infinite")
	_assert_infinite_dual_fire(game, player)

	game._set_town_waves_enabled(false)
	game._set_town_waves_enabled(true)
	_pick(game, "ammo")
	_pick(game, "permanent_dual")
	assert(game._dual_pistol_capacity(player) == 14 and player.machine_gun_ammo == 14)

	game._set_town_waves_enabled(false)
	game._set_town_waves_enabled(true)
	_pick(game, "infinite")
	_pick(game, "permanent_dual")
	_assert_infinite_dual_fire(game, player)

	game._set_town_waves_enabled(false)
	assert(not game._uses_dual_pistols(player) and game.wave_upgrades.rank("permanent_dual") == 0)
	print("Permanent dual-pistol reloads and both upgrade orders passed")
	scene.queue_free()
	quit()


func _pick(game: Node, id: String) -> void:
	game.wave_choices.assign([id, "health"])
	game._select_wave_upgrade(0)
	game._advance_town_waves(game.TOWN_WAVE_CONFIRM_SECONDS)


func _assert_infinite_dual_fire(game: Node, player: Dictionary) -> void:
	var loaded := int(player.machine_gun_ammo)
	var projectiles_per_shot: int = 1 + game.wave_upgrades.rank("spread")
	for shot_index in range(25):
		game.active_projectiles.clear()
		game._spawn_pistol_shot(0)
		assert(game.active_projectiles.size() == projectiles_per_shot)
		assert(player.machine_gun_ammo == loaded and player.reload_phase == "")
		var expected_hand := &"left" if shot_index % 2 == 0 else &"right"
		for projectile: Dictionary in game.active_projectiles:
			assert(projectile.muzzle_hand == expected_hand)
	game.active_projectiles.clear()
	player["machine_gun_ammo"] = 0
	game._start_pistol_reload(player)
	assert(player.reload_phase == "")
	game._update_combat_hud()
	assert(game.combat_ammo_icons[0].get_node("Rounds").text == "INF")
	assert(not game.combat_ammo_second_icons[0].visible)
