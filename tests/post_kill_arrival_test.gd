extends SceneTree


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	set_meta("grudge_public_build", true)
	var scene: Node = load("res://gable_coffee_recording.tscn").instantiate()
	root.add_child(scene)
	for frame in 8:
		await process_frame
	var game: Node = scene.game
	game.set_process(false)
	game.set_physics_process(false)
	var body := Vector2(3.5, 3.5)
	game.player_states[0]["world_position"] = body
	var state: Dictionary = game.player_states[1]
	state["is_dying"] = false
	game._begin_post_kill_scene()
	state["world_position"] = body + Vector2(0.8, 0.0)
	game._update_post_kill_bot_input(1, state, 1.0 / 60.0)
	assert(game.bot_brains[1]["gather_arrived"])
	assert(game.bot_brains[1]["move_direction"] == Vector2.ZERO)
	# A crowded spot beyond the arrival ring also settles without recovery loops.
	game._begin_post_kill_scene()
	state["world_position"] = body + Vector2(1.3, 0.0)
	for step in 150:
		game._update_post_kill_bot_input(1, state, 1.0 / 60.0)
	assert(game.bot_brains[1]["gather_arrived"])
	assert(game.bot_brains[1]["move_direction"] == Vector2.ZERO)
	state["world_position"] += Vector2(0.1, 0.1)
	game._update_post_kill_bot_input(1, state, 1.0 / 60.0)
	assert(game.bot_brains[1]["move_direction"] == Vector2.ZERO, "Arrival must remain settled")
	# Moving around without getting any nearer must time out too.
	game._begin_post_kill_scene()
	for step in 420:
		state["world_position"] = body + Vector2.from_angle(step * 0.02) * 2.4
		game._update_post_kill_bot_input(1, state, 1.0 / 60.0)
	assert(game.bot_brains[1]["gather_arrived"])
	assert(game.bot_brains[1]["move_direction"] == Vector2.ZERO)
	assert(not game.bot_inputs[1]["fire"])
	# Completed animations are shared; sprite playback remains independent.
	var first: AnimatedSprite2D = game._create_character_sprite("First", 0)
	var second: AnimatedSprite2D = game._create_character_sprite("Second", 0)
	assert(first.sprite_frames == second.sprite_frames)
	first.frame = 1
	assert(second.frame == 0)
	first.free()
	second.free()
	print("Post-kill arrival: nearby, crowded, circling, and settled states passed; animation sharing passed.")
	scene.queue_free()
	quit()
