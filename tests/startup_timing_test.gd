extends SceneTree


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	set_meta("grudge_public_build", true)
	var started := Time.get_ticks_msec()
	var packed := load("res://gable_coffee_recording.tscn") as PackedScene
	var loaded := Time.get_ticks_msec()
	print("STARTUP loaded: ", loaded - started)
	var scene := packed.instantiate()
	var instantiated := Time.get_ticks_msec()
	print("STARTUP instantiated: ", instantiated - loaded)
	root.add_child(scene)
	var ready_time := Time.get_ticks_msec()
	for frame in 8:
		await process_frame
	assert(scene.game != null and scene.shared_enabled)
	print("STARTUP ms: load=%d instantiate=%d ready=%d first_frames=%d total=%d" % [
		loaded - started, instantiated - loaded, ready_time - instantiated,
		Time.get_ticks_msec() - ready_time, Time.get_ticks_msec() - started])
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("user://cover-startup.png")
	scene.queue_free()
	quit()
