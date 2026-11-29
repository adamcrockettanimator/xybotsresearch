extends SceneTree
func _initialize():
	call_deferred("run_test")
func run_test():
	set_meta("grudge_public_build", true)
	var game = load("res://main.tscn").instantiate()
	root.add_child(game)
	game.set_process(false)
	game._build_empty_grid_audit_wall_edges()
	game.world_barrels.clear()
	game._bind_player_context(0)
	game.clear_map_waiting_to_start = false
	game.wanted_tally_overlay.visible = false
	var mobile = load("res://scripts/mobile_controls.gd").new()
	mobile.game = game
	mobile.layout_path = "user://mobile_roll_gesture_test.cfg"
	root.add_child(mobile)
	mobile.set_anchors_preset(Control.PRESET_TOP_LEFT)
	mobile.size = Vector2(960,720)
	game.mobile_controls = mobile
	var point := Vector2(660, 350)
	var fire := InputEventScreenTouch.new()
	fire.index = 4
	fire.position = point
	fire.pressed = true
	var ammo := int(game.player_states[0]["pistol_ammo"])
	mobile._input(fire)
	game._process_combat(0.01)
	assert(int(game.player_states[0]["pistol_ammo"]) == ammo)
	fire.pressed = false
	mobile._input(fire)
	game._process_combat(0.01)
	assert(int(game.player_states[0]["pistol_ammo"]) == ammo - 1)
	mobile.bindings["Tap"] = ""
	mobile.bindings["Hold"] = "fire"
	fire.pressed = true
	mobile._input(fire)
	mobile.gesture_touches[fire.index].started -= mobile.HOLD_MS
	mobile._process(0.0)
	game._process_combat(game.PISTOL_FIRE_INTERVAL)
	game._process_combat(game.PISTOL_FIRE_INTERVAL)
	assert(int(game.player_states[0]["pistol_ammo"]) == ammo - 3)
	fire.pressed = false
	mobile._input(fire)
	game._process_combat(game.PISTOL_FIRE_INTERVAL)
	assert(int(game.player_states[0]["pistol_ammo"]) == ammo - 3)
	var move = InputEventScreenTouch.new()
	move.index = 1
	move.position = Vector2(130,500)
	move.pressed = true
	mobile._input(move)
	var drag = InputEventScreenDrag.new()
	drag.index = 1
	drag.position = Vector2(30,500)
	mobile._input(drag)
	assert(mobile.stick.x < -0.9 and not mobile.roll_pending, "Starting movement with a large drag does not roll")
	var right_touch := InputEventScreenTouch.new()
	right_touch.index = 2
	right_touch.position = point
	right_touch.pressed = true
	mobile._input(right_touch)
	var swipe := InputEventScreenDrag.new()
	swipe.index = right_touch.index
	swipe.position = point + Vector2(24, 0)
	mobile._input(swipe)
	for y in [10, 20, 30, 40, 30, 20, 10, 0]:
		swipe.position = point + Vector2(24, y)
		mobile._input(swipe)
		if y == 40:
			assert(mobile.pressed("crouch"))
	assert(not mobile.pressed("crouch") and mobile.stick.x < -0.9)
	right_touch.position = swipe.position
	right_touch.pressed = false
	mobile._input(right_touch)
	assert(not mobile.take_fire())
	assert(not mobile.take_roll())
	var origin: Vector2 = move.position
	mobile.stick_started_at -= mobile.LEFT_SWIPE_MS + 1
	move.position = drag.position
	move.pressed = false
	mobile._input(move)
	assert(not mobile.take_roll() and mobile.stick == Vector2.ZERO, "Releasing a held movement thumb does not roll")
	move.position = origin
	move.pressed = true
	mobile._input(move)
	drag.position = origin + Vector2(90, -90)
	mobile._input(drag)
	assert(not game._advance_dive_roll(0, 0.05, true), "The swipe must finish before rolling")
	move.position = drag.position
	move.pressed = false
	mobile._input(move)
	var expected_direction: Vector2 = (game._view_right_vector() + game._view_forward_vector()).normalized()
	assert(game._advance_dive_roll(0, 0.05, true))
	assert(not mobile.fingers.has(move.index) and mobile.stick == Vector2.ZERO)
	assert(game.player_states[0]["dive_direction"].dot(expected_direction) > 0.99)
	assert(not mobile.take_roll(), "A swipe triggers one roll")
	move.position = origin
	move.pressed = true
	mobile._input(move)
	mobile._input(drag)
	move.position = drag.position
	move.pressed = false
	move.canceled = true
	mobile._input(move)
	assert(not mobile.take_roll(), "A canceled touch cannot trigger a roll")
	mobile.bindings["Tap"] = "heart"
	game.player_states[0]["health"] = 2
	game.player_states[0]["coins"] = 5
	fire.pressed = true
	mobile._input(fire)
	fire.pressed = false
	mobile._input(fire)
	game._update_scoreboard_shop_input()
	assert(game.player_states[0]["health"] == 3 and game.player_states[0]["coins"] == 0)
	print("Movement without a roll, deliberate swipe, continuous crouch and stand, tap fire, hold fire and remapped purchase passed")
	game.mobile_controls = null
	mobile.queue_free()
	game.queue_free()
	quit()
