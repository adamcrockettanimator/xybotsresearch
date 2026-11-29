extends SceneTree

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	set_meta("grudge_public_build", true)
	var game: Node = load("res://main.tscn").instantiate()
	root.add_child(game)
	game.set_process(false)
	game.clear_map_waiting_to_start = false
	game._set_map_display_mode("fullscreen", false)
	game._bind_player_context(0)
	game._layout_viewport()
	game._render_bound_player_context()
	var map: Node2D = game.match_minimap_overlay
	var clip := map.get_parent() as Control
	assert(clip != null and clip.clip_contents)
	var compass = clip.get_node("CombatCompass")
	assert(map.visible and not compass.visible)
	var blood_mask := game.combat_camera_blood_layers[0].material as ShaderMaterial
	assert(not blood_mask.get_shader_parameter("compass_visible"))
	assert(game.match_minimap_dynamic_layer.get_child_count() > 0)
	assert(game.match_minimap_static_layer.get_child_count() > 0)
	var point: Vector2 = game._match_minimap_point(game._player_state_world_position(game.player_states[0]))
	var map_anchor: Vector2 = map.transform * point
	var sprite_screen: Vector2 = game.player_sprite.get_global_transform_with_canvas().origin
	var expected: Vector2 = clip.get_global_transform_with_canvas().affine_inverse() * sprite_screen
	assert(map_anchor.distance_to(expected) < 0.01)
	game.continuous_camera_yaw = PI / 2.0
	game.player_states[0]["continuous_camera_yaw"] = PI / 2.0
	game._update_match_minimap_overlay()
	assert(is_equal_approx(map.rotation, -PI / 2.0))
	assert((map.transform * point).distance_to(expected) < 0.01)
	game._set_map_display_mode("minimap", false)
	game._bind_player_context(0)
	game._update_match_minimap_overlay()
	var camera: Node2D = game.player_views[0]["maze_viewport"]
	assert(compass.visible and not map.visible)
	assert(blood_mask.get_shader_parameter("compass_visible"))
	assert(blood_mask.get_shader_parameter("compass_origin") == compass.global_position)
	assert(compass.scale.is_equal_approx(camera.scale))
	assert(compass.position.is_equal_approx(Vector2(2, game.VIEWPORT_SIZE.y - 47) * camera.scale))
	assert(compass.MAP_RADIUS * 2.0 / compass.PIXELS_PER_CELL == 9.0)
	assert(is_equal_approx(compass.rotation_to_up, -PI / 2.0))
	var origin: Vector2 = compass.origin
	assert(compass.marker_pixel(origin) == Vector2(22, 22))
	assert(compass.marker_pixel(origin + Vector2(1, 0)) == Vector2(22, 18))
	assert(compass.marker_pixel(origin + Vector2(100, 0)) == Vector2(22, 5))
	assert(compass.north_pixel() == Vector2i(1, 22))
	var original_scale := camera.scale
	camera.scale *= 0.5
	game._layout_match_map(game.player_views[0], camera)
	assert(compass.scale.is_equal_approx(camera.scale))
	assert(blood_mask.get_shader_parameter("compass_scale") == compass.global_scale)
	camera.scale = original_scale
	game._layout_match_map(game.player_views[0], camera)
	var wallet: Array = game.combat_purchase_icons[0]
	for coins in [4, 5, 9, 10]:
		game.player_states[0]["coins"] = coins
		game._update_combat_hud()
		assert(wallet[0].affordable == (coins >= 5))
		assert(wallet[1].affordable == (coins >= 10))
		var hearts: Node2D = game.combat_health_bars[0]
		assert(hearts.position.x > clip.position.x + compass.position.x + compass.SIZE * compass.scale.x)
		assert(game.combat_coin_labels[0].get_theme_color("font_color") == Color.BLACK)
		var ammo: Control = game.combat_ammo_icons[0]
		var rounds := ammo.get_node("Rounds") as Label
		var coin: TextureRect = game.combat_coin_icons[0]
		assert(coin.texture == game.COIN_SPRITE_FRAMES.get_frame_texture(game.COIN_ANIMATION, 2))
		assert(coin.size == Vector2(8, 8))
		assert(is_equal_approx(game.combat_coin_labels[0].position.y, ammo.position.y + rounds.position.y * ammo.scale.y))
	assert(game.map_display_button.text.contains("MINI-MAP"))
	game._set_map_display_mode("fullscreen", false)
	assert(game.map_display_button.text.contains("FULLSCREEN"))
	print("Fullscreen map, player-oriented compass, edge markers, and purchase thresholds passed")
	game.queue_free()
	quit()

