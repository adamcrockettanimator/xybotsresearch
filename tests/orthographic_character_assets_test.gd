extends SceneTree


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var game: Node = load("res://main.tscn").instantiate()
	root.add_child(game)
	await process_frame
	game.set_process(false)
	assert(is_equal_approx(game._standard_actor_body_height(), 64.0), "The native standing reference must draw at 1:1 for a 64-pixel actor")
	var frames: SpriteFrames = game.player_sprite.sprite_frames
	var checked := 0
	for animation in frames.get_animation_names():
		var name := String(animation)
		if name == "default" or name.begins_with("IdleRun"):
			continue
		var expected := 0
		if name.begins_with("Dive"):
			expected = 13
		elif name.begins_with("Death") or name.begins_with("Idle") or name.begins_with("CrouchIdle"):
			expected = 12
		elif name.begins_with("Run") or name.begins_with("DualRun") or name.begins_with("CrouchWalk"):
			expected = 6
		if expected == 0:
			continue
		assert(frames.get_frame_count(animation) == expected, "%s has the wrong frame count" % name)
		for index in expected:
			var texture := frames.get_frame_texture(animation, index)
			assert(texture != null and texture.get_width() >= 64, "%s must use the new uncropped plate" % name)
		checked += 1
	assert(checked >= 184, "Missing runtime character animation families")
	assert(game.MUZZLE_ANCHORS.get_anchor(&"IdleN", &"right") is Vector2i)
	assert(game.MUZZLE_ANCHORS.get_anchor(&"IdleDualN", &"left") is Vector2i)
	assert(game.MUZZLE_ANCHORS.get_anchor(&"CrouchWalkDualN", &"left") is Vector2i)
	var enemy: AnimatedSprite2D = game._create_character_sprite("CostumeRemapProbe", 1)
	game.player_states[1]["enemy_type"] = "clever"
	game._apply_runtime_world_sprite_style(enemy, 1.0, 1, 0.0, true, true)
	assert(enemy.material.get_shader_parameter("apply_green_costume_remap") == true)
	enemy.free()
	print("Orthographic character assets: %d clips, 64 native body pixels, both muzzle anchors and torso remap verified" % checked)
	game.queue_free()
	await process_frame
	quit()
