extends SceneTree

func _initialize() -> void:
	set_meta("grudge_public_build", true)
	var game = load("res://main.tscn").instantiate()
	root.add_child.call_deferred(game)
	await process_frame
	game.set_process(false)
	game._update_combat_hud()
	assert(game.combat_health_bars[0].maximum_health == 3)
	var mobile = preload("res://scripts/mobile_controls.gd").new()
	mobile.game = game
	mobile.layout_path = "user://mobile_hud_layout_test.cfg"
	game.mobile_controls = mobile
	game.add_child(mobile)
	game.player_states[0]["health"] = 10
	game.player_states[0]["max_health"] = 10
	game.player_states[0]["coins"] = 999
	game.player_states[0]["machine_gun_ammo"] = 12
	game._update_combat_hud()
	for screen_size in [Vector2(1280, 720), Vector2(1555, 720), Vector2(960, 720)]:
		game._layout_mobile_combat_hud(screen_size)
		var health: Node2D = game.combat_health_bars[0]
		var coin: Control = game.combat_coin_icons[0]
		var number: Control = game.combat_coin_labels[0]
		var first: Control = game.combat_ammo_icons[0]
		var second: Control = game.combat_ammo_second_icons[0]
		assert(health.columns == 5 and health.current_health == 10)
		var rounds := first.get_node("Rounds") as Label
		assert(number.text == "999" and rounds.text == "12" and not second.visible)
		assert(is_equal_approx(number.position.y, first.position.y + rounds.position.y * first.scale.y))
		assert(coin.scale.x > 1 and number.scale.x > 1 and first.scale.x > 1)
		assert(health.position.y >= 0 and coin.position.y >= 0 and number.position.y >= 0)
		var health_rect := Rect2(health.position, Vector2(46, 20) * health.scale)
		var coin_rect := Rect2(coin.position, coin.size * coin.scale).merge(Rect2(number.position, number.get_combined_minimum_size() * number.scale))
		var ammo_rect := Rect2(first.position, first.size * first.scale).merge(Rect2(first.position + rounds.position * first.scale, rounds.get_combined_minimum_size() * first.scale))
		var purchases: Array = game.combat_purchase_icons[0]
		var heart_offer := Rect2(purchases[0].position, purchases[0].SIZE * purchases[0].scale)
		var gun_offer := Rect2(purchases[1].position, purchases[1].SIZE * purchases[1].scale)
		for r in [health_rect, coin_rect, heart_offer, gun_offer, ammo_rect]:
			assert(r.position.x >= 0 and r.position.y >= 0 and r.end.x <= screen_size.x and r.end.y <= screen_size.y)
		assert(not health_rect.intersects(coin_rect))
		assert(not coin_rect.intersects(ammo_rect))
		assert(ammo_rect.end.x < coin_rect.position.x and coin_rect.end.x < heart_offer.position.x)
		assert(gun_offer.end.x > screen_size.x * 0.95)
		assert(not coin_rect.intersects(heart_offer))
		assert(not heart_offer.intersects(gun_offer))
		assert(not gun_offer.intersects(ammo_rect))
		var touch_points: Dictionary = mobile._layout()
		assert(touch_points.heart.distance_to(heart_offer.get_center()) < 1.0)
		assert(touch_points.gun.distance_to(gun_offer.get_center()) < 1.0)
		assert(mobile._game_button_hit("gun", touch_points.gun, touch_points.gun))
		assert(not mobile._game_button_hit("heart", touch_points.gun, touch_points.heart))
	game.player_states[0]["health"] = 3
	game.player_states[0]["machine_gun_ammo"] = 0
	game._update_combat_hud()
	assert(game.combat_health_bars[0].current_health == 3)
	assert(not game.combat_ammo_second_icons[0].visible)
	game.clear_map_waiting_to_start = false
	game.wanted_tally_overlay.hide()
	game.player_states[0]["coins"] = 7
	game._update_combat_hud()
	var touch := InputEventScreenTouch.new()
	touch.position = mobile.hud_targets.health.get_center()
	touch.pressed = true
	mobile._input(touch)
	touch.pressed = false
	mobile._input(touch)
	game._update_scoreboard_shop_input()
	assert(game.player_states[0]["coins"] == 2)
	assert(game.player_states[0]["health"] == 4)
	game.player_states[0]["coins"] = 12
	touch.position = mobile._layout().gun
	touch.pressed = true
	mobile._input(touch)
	touch.pressed = false
	mobile._input(touch)
	game._update_scoreboard_shop_input()
	assert(game.player_states[0]["coins"] == 2 and game.player_states[0]["machine_gun_ammo"] > 0)
	touch.position = mobile.hud_targets.reload.get_center()
	touch.pressed = true
	mobile._input(touch)
	touch.pressed = false
	mobile._input(touch)
	assert(mobile.take_reload() and not mobile.take_reload() and not mobile.take_fire())
	var view: Dictionary = game.player_views[0]
	game._layout_match_map(view, view["maze_viewport"])
	touch.position = mobile.hud_targets.pause.get_center()
	touch.pressed = true
	mobile._input(touch)
	touch.pressed = false
	mobile._input(touch)
	assert(mobile.take_pause() and not mobile.take_pause())
	print("Mobile HUD keeps health, coins, purchase touch targets and ammo apart")
	game.queue_free()
	quit()
