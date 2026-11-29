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
	game.aim_assist_enabled = false
	game.player_joined = [true, false, false, false]
	var state: Dictionary = game.player_states[0]
	# An empty, level firing lane removes walls and other props from the height
	# measurement. Animation, muzzle selection, and projectile code remain live.
	state["world_position"] = Vector2(40.5, 40.5)
	state["grid_position"] = Vector2i(40, 40)
	state["continuous_camera_yaw"] = 0.0
	state["character_is_crouching"] = true
	state["character_is_moving"] = true
	var sprite: AnimatedSprite2D = game.player_views[0]["player_sprite"]
	var samples := 0
	var collisions := 0
	var clip_count := 0
	var maximum := 0.0
	var highest := ""
	var failures: Array[String] = []
	var rows: Array[Dictionary] = []
	for animation: StringName in sprite.sprite_frames.get_animation_names():
		if not String(animation).begins_with("CrouchWalk"):
			continue
		clip_count += 1
		sprite.animation = animation
		var dual := "Dual" in String(animation)
		for frame in sprite.sprite_frames.get_frame_count(animation):
			sprite.frame = frame
			for hand: String in (["right", "left"] if dual else ["right"]):
				state["machine_gun_ammo"] = (2 if hand == "left" else 3) if dual else 0
				state["pistol_ammo"] = 6
				game.world_barrels.clear()
				game.active_projectiles.clear()
				game.active_muzzle_smoke_particles.clear()
				game._spawn_pistol_shot(0)
				assert(game.active_projectiles.size() == 1)
				var shot: Dictionary = game.active_projectiles[0]
				assert(String(shot["muzzle_hand"]) == hand)
				var height: float = shot["storefront_world_height"] - game.town_walk_height(state["world_position"])
				var label := "%s frame %d %s" % [animation, frame, hand]
				rows.append({"animation": String(animation), "frame": frame, "hand": hand, "shot_height_world": height})
				samples += 1
				if height > maximum:
					maximum = height
					highest = label
				for barrel: bool in [false, true]:
					for distance: float in [0.26, 0.65]:
						game.world_barrels.clear()
						var width: float = game.gpu_lattice_barrel_radius * 2.0 if barrel else game.gpu_lattice_barrel_height
						var center: Vector2 = Vector2(shot["spawn_position"]) + Vector2(shot["direction"]) * distance
						game._register_semantic_gameplay_prop({"id": "barrel_crouch_probe" if barrel else "crate_crouch_probe", "position": center,
							"side_length": width, "depth": width, "height": game.gpu_lattice_barrel_height, "town_cover": true})
						var prop: Dictionary = game.world_barrels[0]
						var probe: Dictionary = shot.duplicate(true)
						for step in 16:
							if not game._advance_projectile(probe, 1.0 / 60.0):
								break
						collisions += 1
						if int(prop["hits"]) != 1:
							failures.append("%s %s %.2f: shot %.6f, top %.6f" % [label, "barrel" if barrel else "crate", distance, height, game.gpu_lattice_barrel_height])
	print("MOVING CROUCH: %d clips, %d frame/hand samples, %d projectile/cover checks. Highest shot %.6f tiles (%s); cover top %.6f; margin %.6f." % [clip_count, samples, collisions, maximum, highest, game.gpu_lattice_barrel_height, game.gpu_lattice_barrel_height - maximum])
	var report := FileAccess.open("user://moving_crouch_cover_measurements.json", FileAccess.WRITE)
	report.store_string(JSON.stringify({"maximum_shot_height_world": maximum, "highest_sample": highest, "cover_top_world": game.gpu_lattice_barrel_height, "samples": rows, "failures": failures}, "  "))
	report.close()
	for failure in failures.slice(0, 12):
		print("OVER COVER: ", failure)
	assert(clip_count >= 48 and samples >= 288, "All moving crouch directions/families must be measured")
	assert(failures.is_empty(), "%d shots cleared cover" % failures.size())
	scene.queue_free()
	quit()
