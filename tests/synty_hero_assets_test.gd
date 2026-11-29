extends SceneTree


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var game: Node = load("res://main.tscn").instantiate()
	root.add_child(game)
	await process_frame
	game.set_process(false)
	var hero: AnimatedSprite2D = game.player_sprite
	var enemy: AnimatedSprite2D = game._create_character_sprite("EnemyAssetProbe", 1)
	assert(not hero.get_meta("uses_synty_cowboy", true))
	assert(enemy.get_meta("uses_synty_cowboy", false))
	_check_clips(hero.sprite_frames, enemy.sprite_frames, "/SyntyEnemy/")
	assert(is_equal_approx(game._standard_actor_body_height(), 64.0))
	assert(game.SYNTY_MUZZLE_ANCHORS != game.MUZZLE_ANCHORS)
	assert(game.STRONG_MUZZLE_ANCHORS != game.SYNTY_MUZZLE_ANCHORS)
	enemy.play(&"IdleDualN")
	enemy.set_frame_and_progress(4, 0.375)
	game.player_states[1]["enemy_type"] = "strong"
	game._apply_runtime_world_sprite_style(enemy, 1.0, 1, 0.0, true, true)
	assert(enemy.get_meta("synty_variant") == "strong")
	assert(enemy.frame == 4 and is_equal_approx(enemy.frame_progress, 0.375))
	assert(enemy.material.get_shader_parameter("costume_hue") == Color(0.82, 0.15, 0.12))
	assert(enemy.material.get_shader_parameter("costume_encoded_luma") == true)
	assert(game._muzzle_anchor_for_animation(enemy.animation, &"left", enemy) == game.STRONG_MUZZLE_ANCHORS.get_anchor(&"IdleDualN", &"left", enemy.frame))
	_check_clips(hero.sprite_frames, enemy.sprite_frames, "/SyntyEnemyStrong/")
	game.player_states[1]["enemy_type"] = "clever"
	game._apply_runtime_world_sprite_style(enemy, 1.0, 1, 0.0, true, true)
	assert(enemy.get_meta("synty_variant") == "regular")
	assert(enemy.frame == 4 and is_equal_approx(enemy.frame_progress, 0.375))
	assert(enemy.material.get_shader_parameter("costume_hue") == Color(1.0, 0.95, 0.03))
	assert("/SyntyEnemy/" in enemy.sprite_frames.get_frame_texture(enemy.animation, enemy.frame).resource_path)
	assert(game._muzzle_anchor_for_animation(enemy.animation, &"left", enemy) == game.SYNTY_MUZZLE_ANCHORS.get_anchor(&"IdleDualN", &"left", enemy.frame))
	game.player_states[1]["enemy_type"] = "weak"
	game._apply_runtime_world_sprite_style(enemy, 1.0, 1, 0.0, true, true)
	assert(enemy.material.get_shader_parameter("costume_hue") == Color(0.15, 0.80, 0.28))
	assert(enemy.get_meta("synty_variant") == "green")
	assert(enemy.material.get_shader_parameter("apply_green_costume_remap") == false)
	assert(enemy.material.get_shader_parameter("costume_encoded_luma") == false)
	_check_clips(hero.sprite_frames, enemy.sprite_frames, "/SyntyEnemyGreen/")
	assert(game._muzzle_anchor_for_animation(enemy.animation, &"left", enemy) == game.GREEN_MUZZLE_ANCHORS.get_anchor(&"IdleDualN", &"left", enemy.frame))
	assert(game._muzzle_anchor_for_animation(&"IdleN", &"right", hero) == game.MUZZLE_ANCHORS.get_anchor(&"IdleN", &"right", hero.frame))
	print("Character variants: original hero, authored retargeted green enemies, yellow and chubby red enemies; 184 clips each, correct muzzle libraries and preserved animation progress")
	enemy.free()
	game.queue_free()
	await process_frame
	quit()


func _check_clips(hero: SpriteFrames, enemy: SpriteFrames, expected_path: String) -> void:
	var checked := 0
	for animation in enemy.get_animation_names():
		assert(hero.has_animation(animation), "Missing hero clip: %s" % animation)
		assert(hero.get_frame_count(animation) == enemy.get_frame_count(animation))
		assert(is_equal_approx(hero.get_animation_speed(animation), enemy.get_animation_speed(animation)))
		assert(hero.get_animation_loop(animation) == enemy.get_animation_loop(animation))
		for index in enemy.get_frame_count(animation):
			assert(expected_path in enemy.get_frame_texture(animation, index).resource_path)
			assert(not "/Synty" in hero.get_frame_texture(animation, index).resource_path)
		checked += 1
	assert(checked == 184)
