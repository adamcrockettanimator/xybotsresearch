extends SceneTree


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var recording: Node = load("res://gable_coffee_recording.tscn").instantiate()
	root.add_child(recording)
	for frame in 5:
		await process_frame
	var game: Node = recording.game
	game.set_process(false)
	assert(game.DEFAULT_NEAREST_ACTOR_LOD_HEIGHT == 64.0)
	assert(game.TOWN_PROJECTILE_HEIGHT_SCALE == 0.48)
	var renderer_script = load("res://scripts/coordinate_frame_runtime_renderer.gd")
	assert(renderer_script.WORLD_ACTOR_HEIGHT == 0.48)
	assert(renderer_script.WORLD_ACTOR_LOD_MAX_HEIGHT == 64.0)
	assert(renderer_script.TOWN_FENCE_HEIGHTS.is_equal_approx(Vector4(0.12, 0.308, 0.0, 0.55) * 0.36), "Character calibration must preserve environmental fence geometry")
	assert(recording.shared_enabled)
	assert(not recording.separate_cowboy and not recording.split_sprites)
	assert(recording.shared_target.size == Vector2i(160, 120))
	assert(recording.sprite_target.render_target_update_mode == SubViewport.UPDATE_DISABLED)
	assert(game.maze_content.get_viewport() == recording.shared_target)
	var view: Dictionary = game.player_views[0]
	assert(view.player_sprite.get_viewport() == recording.shared_target, "Hero must rasterize into the shared logical grid")
	assert(view.player_sprite.scale.is_equal_approx(Vector2.ONE), "Rerendered hero uses its native reference scale")
	for sprite in view.opponent_sprites.values():
		assert(sprite.get_viewport() == recording.shared_target, "Enemies must share the world's viewport")
		game._apply_runtime_world_sprite_style(sprite, 0.63, 1, 4.2, true, true)
		assert(is_equal_approx(sprite.material.get_shader_parameter("texel_stride"), 1.0), "Characters must not be resampled through fractional source-texel blocks")
	for stretch: Vector2 in [Vector2.ONE, Vector2(1.25, 1.25), Vector2(1.5, 1.5), Vector2(1.25, 1.5)]:
		var scale: Vector2 = game._shared_world_display_scale(Vector2(957, 713), stretch)
		var pixel_size := scale * stretch
		assert(is_equal_approx(pixel_size.x, pixel_size.y), "Logical pixels must remain square after window stretch")
		assert(is_equal_approx(pixel_size.x, roundf(pixel_size.x)), "Output pixel magnification must be an integer")
		assert((game.VIEWPORT_SIZE * pixel_size).x <= 957.0 * stretch.x)
		assert((game.VIEWPORT_SIZE * pixel_size).y <= 713.0 * stretch.y)
	print("Shared character grid: native hero, all enemies in 160x120 world target, no fractional texel LOD, square integer output pixels")
	recording.queue_free()
	await process_frame
	quit()
