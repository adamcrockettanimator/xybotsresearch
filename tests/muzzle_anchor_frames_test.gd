extends SceneTree

const Library := preload("res://scripts/muzzle_anchor_library.gd")


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var library := Library.new()
	library.set_anchor(&"WalkN", &"right", Vector2i(10, 20))
	library.set_anchor(&"WalkN", &"right", Vector2i(11, 22), 0)
	library.set_anchor(&"WalkN", &"left", Vector2i(5, 21), 0)
	assert(library.get_anchor(&"WalkN", &"right") == Vector2i(10, 20))
	assert(library.get_anchor(&"WalkN", &"right", 0) == Vector2i(11, 22))
	assert(library.get_anchor(&"WalkN", &"right", 1) == Vector2i(10, 20))
	library.clear_anchor(&"WalkN", &"right", 0)
	assert(library.get_anchor(&"WalkN", &"right", 0) == Vector2i(10, 20))
	assert(library.get_anchor(&"WalkN", &"left", 0) == Vector2i(5, 21))
	set_meta("grudge_public_build", true)
	var game: Node = load("res://main.tscn").instantiate()
	root.add_child(game)
	game.set_process(false)
	game.set_physics_process(false)
	var hero: AnimatedSprite2D = game.player_views[0]["player_sprite"]
	hero.animation = &"RunN_AimN"
	hero.frame = 0
	assert(game._muzzle_anchor_for_animation(hero.animation, &"right", hero) == Vector2i(56, 35))
	hero.frame = 5
	assert(game._muzzle_anchor_for_animation(hero.animation, &"right", hero) == Vector2i(58, 34))
	hero.animation = &"DiveRightN"
	hero.frame = 0
	assert(game._muzzle_anchor_for_animation(hero.animation, &"right", hero) == Vector2i(58, 56))
	hero.frame = 12
	assert(game._muzzle_anchor_for_animation(hero.animation, &"right", hero) == Vector2i(58, 71))
	var enemy: AnimatedSprite2D = game._create_character_sprite("AnchorVariantProbe", 1)
	enemy.animation = &"CrouchWalkN"
	enemy.frame = 0
	for variant: String in ["regular", "green", "strong"]:
		enemy.set_meta("synty_variant", variant)
		var expected: Vector2i = {"regular": Vector2i(51, 36), "green": Vector2i(55, 45), "strong": Vector2i(52, 35)}[variant]
		assert(game._muzzle_anchor_for_animation(enemy.animation, &"right", enemy) == expected)
	enemy.free()
	print("Frame-specific muzzle anchors: playback, mirrored rolls, enemy variants, and editor override fallback passed.")
	game.queue_free()
	quit()
