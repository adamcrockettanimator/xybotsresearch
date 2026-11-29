extends Node2D


func _ready() -> void:
	get_window().size = Vector2i(960, 480)
	get_window().content_scale_size = Vector2i(240, 120)
	get_window().content_scale_mode = Window.CONTENT_SCALE_MODE_VIEWPORT
	var background := ColorRect.new()
	background.color = Color(0.18, 0.18, 0.18)
	background.size = Vector2(240, 120)
	add_child(background)
	var variants := [
		["HERO", "Cowboy2_Idle_8Dir", Color.WHITE, false, false],
		["GREEN", "SyntyEnemyGreen", Color(0.15, 0.80, 0.28), true, false],
		["YELLOW", "SyntyEnemy", Color(1.0, 0.95, 0.03), true, false],
		["TOUGH RED", "SyntyEnemyStrong", Color(0.82, 0.15, 0.12), true, true]
	]
	for index in variants.size():
		var entry: Array = variants[index]
		var sprite := Sprite2D.new()
		var path := "res://assets/Characters/Cowboy2_Idle_8Dir/N/N_001.png" if index == 0 else "res://assets/Characters/%s/Cowboy2_Idle_8Dir/N/N_001.png" % entry[1]
		sprite.texture = load(path)
		sprite.position = Vector2(30 + index * 60, 60)
		sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		if index > 0:
			var material := ShaderMaterial.new()
			material.shader = load("res://scripts/coordinate_frame_world_sprite_team2_lod.gdshader")
			material.set_shader_parameter("apply_green_costume_remap", index > 1)
			material.set_shader_parameter("costume_encoded_luma", index > 1)
			material.set_shader_parameter("costume_hue", entry[2])
			material.set_shader_parameter("costume_luma_boost", 1.5 if index == 2 else 1.0)
			sprite.material = material
		add_child(sprite)
		var caption := Label.new()
		caption.text = entry[0]
		caption.position = Vector2(index * 60 + 2, 101)
		caption.add_theme_font_size_override("font_size", 8)
		add_child(caption)
