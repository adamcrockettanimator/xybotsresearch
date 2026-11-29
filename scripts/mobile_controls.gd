extends Control

# Touch IDs remain bound to their original purpose until released, allowing
# movement, aiming, and firing at the same time.
var game: Node
var fingers := {}
var finger_positions := {}
var stick := Vector2.ZERO
var stick_origin := Vector2.ZERO
var stick_started_at := 0
var buttons := {}
var continue_pending := false
var fire_pending := false
var reload_pending := false
var roll_pending := false
var pause_pending := false
var roll_direction := Vector2.ZERO
var crouch_toggled := false
const EDITABLE := ["crouch", "fire", "heart", "gun"]
const GESTURES := ["Tap", "Hold", "Swipe up", "Swipe down", "Left swipe"]
const ACTION_LABELS := {
	"": "Unassigned", "fire": "Fire", "crouch": "Toggle crouch", "roll": "Dive roll",
	"reload": "Reload", "heart": "Buy heart", "gun": "Buy dual pistols",
	"crouch_on": "Crouch", "crouch_off": "Stand up",
}
const DEFAULT_BINDINGS := {"Tap": "fire", "Hold": "", "Swipe up": "crouch_off", "Swipe down": "crouch_on", "Left swipe": "roll"}
const HOLD_MS := 300
const LEFT_SWIPE_MS := 220
const BINDINGS_VERSION := 2
var layout_path := "user://mobile_control_layout.cfg"
var saved_positions := {}
var purchase_defaults := {}
var purchase_sizes := {}
var hud_targets := {}
var aim_sensitivity := 1.0
var draft_sensitivity := 1.0
var slider_finger := -1
var bindings := DEFAULT_BINDINGS.duplicate()
var draft_bindings := {}
var gesture_touches := {}
var gesture_pulses := {}
var editing := false
var editing_bindings := false
var edit_finger := -1
var edit_target := ""
var edit_offset := Vector2.ZERO
var save_failed := false

static func available() -> bool:
	if not OS.has_feature("web"):
		return false
	return bool(JavaScriptBridge.eval("(navigator.maxTouchPoints > 0) && (matchMedia('(pointer: coarse)').matches || /iPhone|iPad|iPod|Android/i.test(navigator.userAgent))"))

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	process_mode = Node.PROCESS_MODE_ALWAYS
	_load_layout()

func _process(_delta: float) -> void:
	if bindings["Hold"] != "" and visible and not editing and not editing_bindings and not game.match_paused and not game.clear_map_waiting_to_start and not _round_prompt_active():
		for touch in gesture_touches.values():
			if touch.mode == "" and not touch.moved and Time.get_ticks_msec() - int(touch.started) >= HOLD_MS:
				touch.mode = "Hold"
				_trigger_gesture(bindings["Hold"])
	queue_redraw()

func _layout() -> Dictionary:
	var s := size
	var corner := s - Vector2(45.0, 45.0)
	var arc_radius := minf(s.x, s.y) * 0.28
	var points := {
		"stick": Vector2(s.x * 0.16, s.y * 0.76),
		"crouch": corner - Vector2(cos(deg_to_rad(15.0)), sin(deg_to_rad(15.0))) * arc_radius,
		"fire": corner - Vector2.ONE.normalized() * arc_radius,
		"reload": corner - Vector2(cos(deg_to_rad(75.0)), sin(deg_to_rad(75.0))) * arc_radius,
		"heart": Vector2(s.x * 0.38, s.y * 0.91),
		"gun": Vector2(s.x * 0.53, s.y * 0.91),
		"pause": Vector2(s.x * 0.07, s.y * 0.10),
		"continue": Vector2(s.x * 0.5, s.y * 0.8),
		"menu": Vector2(s.x * 0.5, s.y * 0.68),
		"layout": Vector2(s.x * 0.5, s.y * 0.85),
		"reset": Vector2(s.x * 0.36, s.y * 0.09),
		"done": Vector2(s.x * 0.64, s.y * 0.09),
	}
	if not editing:
		points.merge(purchase_defaults, true)
	for name in EDITABLE:
		if saved_positions.has(name):
			points[name] = saved_positions[name] * s
	# Keep pause actions outside the centered pause broadside and its buttons.
	if game != null and game.match_paused and not editing:
		points["pause"] = Vector2(s.x - 75.0, s.y * 0.25)
		points["menu"] = Vector2(s.x - 75.0, s.y * 0.43)
		points["bindings"] = Vector2(s.x - 75.0, s.y * 0.61)
		points["layout"] = Vector2(s.x - 75.0, s.y * 0.79)
	return points

func place_purchase(action: String, center: Vector2, icon_size: Vector2) -> Vector2:
	purchase_defaults[action] = center
	purchase_sizes[action] = icon_size
	return Vector2(saved_positions[action]) * size if saved_positions.has(action) else center


func _game_button_hit(action: String, pos: Vector2, center: Vector2) -> bool:
	if action == "heart" and hud_targets.has("health") and hud_targets.health.has_point(pos):
		return true
	if hud_targets.has(action):
		return hud_targets[action].has_point(pos)
	if purchase_sizes.has(action):
		var target_size: Vector2 = purchase_sizes[action]
		target_size.y = maxf(target_size.y, 44.0)
		return Rect2(center - target_size * 0.5, target_size).has_point(pos)
	return pos.distance_to(center) < (56.0 if action == "fire" else 48.0)

func _load_layout() -> void:
	var config := ConfigFile.new()
	if config.load(layout_path) != OK:
		return
	var legacy := int(config.get_value("bindings", "version", 1)) < BINDINGS_VERSION
	aim_sensitivity = clampf(float(config.get_value("bindings", "aim_sensitivity", 1.0)), 0.5, 2.0)
	for gesture in GESTURES:
		var action = config.get_value("bindings", gesture, DEFAULT_BINDINGS[gesture])
		if legacy and ((gesture == "Swipe up" and action == "roll") or (gesture == "Swipe down" and action == "crouch")):
			action = DEFAULT_BINDINGS[gesture]
		if ACTION_LABELS.has(action):
			bindings[gesture] = action
	for name in EDITABLE:
		if not config.has_section_key("positions", name):
			continue
		var value = config.get_value("positions", name)
		if value is Vector2 and value.x >= 0.0 and value.x <= 1.0 and value.y >= 0.0 and value.y <= 1.0:
			saved_positions[name] = value

func _save_layout() -> bool:
	var config := ConfigFile.new()
	for name in saved_positions:
		config.set_value("positions", name, saved_positions[name])
	var active_bindings := draft_bindings if editing_bindings else bindings
	config.set_value("bindings", "version", BINDINGS_VERSION)
	config.set_value("bindings", "aim_sensitivity", draft_sensitivity if editing_bindings else aim_sensitivity)
	for gesture in GESTURES:
		config.set_value("bindings", gesture, active_bindings[gesture])
	return config.save(layout_path) == OK

func clear_gameplay_input() -> void:
	fingers.clear()
	finger_positions.clear()
	buttons.clear()
	gesture_touches.clear()
	gesture_pulses.clear()
	stick = Vector2.ZERO
	fire_pending = false
	reload_pending = false
	roll_pending = false
	pause_pending = false
	roll_direction = Vector2.ZERO
	stick_started_at = 0

func _start_editing() -> void:
	editing = true
	save_failed = false
	clear_gameplay_input()
	if game.options_overlay != null:
		game.options_overlay.visible = false

func _finish_editing() -> void:
	if not _save_layout():
		save_failed = true
		return
	editing = false
	edit_finger = -1
	edit_target = ""
	if game.options_overlay != null:
		game.options_overlay.visible = true

func _start_binding_edit() -> void:
	editing_bindings = true
	save_failed = false
	draft_bindings = bindings.duplicate()
	draft_sensitivity = aim_sensitivity
	clear_gameplay_input()
	if game.options_overlay != null:
		game.options_overlay.hide()

func _close_binding_edit() -> void:
	editing_bindings = false
	slider_finger = -1
	if game.options_overlay != null:
		game.options_overlay.show()

func _binding_rect(row: int) -> Rect2:
	var width := minf(size.x - 48.0, 610.0)
	return Rect2((size.x - width) * 0.5, size.y * 0.5 + (row - 2.5) * 60.0 - 24.0, width, 50.0)

func _sensitivity_track() -> Rect2:
	var row := _binding_rect(GESTURES.size())
	return Rect2(row.position + Vector2(row.size.x * 0.49, 20.0), Vector2(row.size.x * 0.36, 10.0))

func _set_draft_sensitivity(x: float) -> void:
	var track := _sensitivity_track()
	var fraction := clampf((x - track.position.x) / track.size.x, 0.0, 1.0)
	draft_sensitivity = snappedf(lerpf(0.5, 2.0, fraction), 0.05)

func _binding_input(pos: Vector2) -> void:
	for i in range(GESTURES.size()):
		var row := _binding_rect(i)
		if row.has_point(pos):
			var gesture: String = GESTURES[i]
			var actions := ACTION_LABELS.keys()
			var step := -1 if pos.x < row.get_center().x else 1
			draft_bindings[gesture] = actions[posmod(actions.find(draft_bindings[gesture]) + step, actions.size())]
			return
	var footer := _binding_rect(GESTURES.size() + 1)
	if not footer.has_point(pos):
		return
	var column := int(3.0 * (pos.x - footer.position.x) / footer.size.x)
	match column:
		0:
			_close_binding_edit()
		1:
			draft_bindings = DEFAULT_BINDINGS.duplicate()
			draft_sensitivity = 1.0
		2:
			if _save_layout():
				bindings = draft_bindings.duplicate()
				aim_sensitivity = draft_sensitivity
				_close_binding_edit()
			else:
				save_failed = true

func _gesture_button_visible(action: String) -> bool:
	var assigned := bindings.values()
	if action == "crouch":
		return "crouch" not in assigned and not ("crouch_on" in assigned and "crouch_off" in assigned)
	return action != "fire" or action not in assigned

func _trigger_gesture(action: String, swipe_direction := Vector2.ZERO) -> void:
	match action:
		"fire":
			fire_pending = true
		"reload":
			reload_pending = true
		"roll":
			roll_pending = true
			roll_direction = swipe_direction
		"crouch":
			crouch_toggled = not crouch_toggled
		"crouch_on":
			crouch_toggled = true
		"crouch_off":
			crouch_toggled = false
		"heart", "gun":
			gesture_pulses[action] = true

func _turn_camera(horizontal: float) -> void:
	if not game.player_states.is_empty():
		var yaw := float(game.player_states[0].get("continuous_camera_yaw", 0.0))
		game.player_states[0]["continuous_camera_yaw"] = wrapf(yaw + horizontal * 0.006 * aim_sensitivity, -PI, PI)

func _drag_gesture(touch: Dictionary, pos: Vector2, previous: Vector2) -> void:
	var slop := minf(size.x, size.y) * 0.018
	var motion := pos - previous
	if touch.mode == "":
		motion = pos - Vector2(touch.origin)
		if motion.length() < slop:
			return
		touch.mode = "Look"
		touch.moved = true
	_turn_camera(motion.x)
	if absf(motion.y) < absf(motion.x) * 0.8:
		touch.vertical_distance = 0.0
		return
	touch.vertical_distance += motion.y
	if absf(touch.vertical_distance) >= 1.35 * slop:
		var vertical := "Swipe up" if touch.vertical_distance < 0.0 else "Swipe down"
		touch.vertical_distance = 0.0
		if vertical != touch.vertical_action:
			_trigger_gesture(bindings[vertical])
			touch.vertical_action = vertical

func _edit_input(event: InputEvent, points: Dictionary) -> void:
	var pos: Vector2 = event.position
	if event is InputEventScreenTouch:
		if not event.pressed:
			if event.index == edit_finger:
				edit_finger = -1
				edit_target = ""
			return
		if edit_finger != -1:
			return
		if pos.distance_to(points.done) < 55.0:
			_finish_editing()
			return
		if pos.distance_to(points.reset) < 55.0:
			saved_positions.clear()
			return
		var nearest := 999999.0
		for name in EDITABLE:
			if not _gesture_button_visible(name):
				continue
			var distance: float = pos.distance_to(points[name])
			if distance < (56.0 if name == "fire" else 48.0) and distance < nearest:
				nearest = distance
				edit_target = name
		if not edit_target.is_empty():
			edit_finger = event.index
			edit_offset = points[edit_target] - pos
	elif event is InputEventScreenDrag and event.index == edit_finger and not edit_target.is_empty():
		var radius := 56.0 if edit_target == "fire" else 48.0
		var target := pos + edit_offset
		target.x = clampf(target.x, radius, size.x - radius)
		target.y = clampf(target.y, 125.0, size.y - radius)
		saved_positions[edit_target] = target / size

# A clear-map victory remains playable until its fade and loot window ends.
func _round_prompt_active() -> bool:
	return game.clear_map_waiting_to_start or (game.combat_round_complete and (not game.clear_map_finish_pending or game.get("post_kill_active") == true))


func _input(event: InputEvent) -> void:
	if not (event is InputEventScreenTouch or event is InputEventScreenDrag):
		return
	if not visible and (event is InputEventScreenDrag or event.pressed):
		return
	var id: int = event.index
	var pos: Vector2 = event.position
	var points := _layout()
	if editing_bindings:
		if event is InputEventScreenTouch:
			if event.pressed and _binding_rect(GESTURES.size()).has_point(pos):
				if slider_finger == -1:
					slider_finger = id
					_set_draft_sensitivity(pos.x)
			elif event.pressed and slider_finger == -1:
				_binding_input(pos)
			elif not event.pressed and id == slider_finger:
				slider_finger = -1
		elif id == slider_finger:
			_set_draft_sensitivity(pos.x)
		get_viewport().set_input_as_handled()
		return
	if editing:
		_edit_input(event, points)
		queue_redraw()
		return
	if event is InputEventScreenTouch:
		if event.pressed:
			var selected := ""
			if game.match_paused:
				if pos.distance_to(points.bindings) < 56.0:
					_start_binding_edit()
					get_viewport().set_input_as_handled()
					return
				elif pos.distance_to(points.layout) < 60.0:
					_start_editing()
					queue_redraw()
					return
				elif pos.distance_to(points.menu) < 60.0:
					selected = "menu"
				elif pos.distance_to(points.pause) < 55.0 or (hud_targets.has("pause") and hud_targets.pause.has_point(pos)):
					selected = "pause"
				else:
					return
			elif game.clear_map_waiting_to_start or (game.wanted_tally_overlay != null and game.wanted_tally_overlay.visible):
				return # Let the briefing and results buttons receive touches independently.
			elif game.get("post_kill_active") == true:
				if pos.distance_to(points.continue) < 65.0:
					selected = "continue"
					continue_pending = true
				else:
					selected = "look"
			elif _round_prompt_active():
				selected = "continue"
				continue_pending = true
			else:
				for name in ["pause", "crouch", "fire", "reload", "heart", "gun"]:
					if _gesture_button_visible(name) and _game_button_hit(name, pos, points[name]):
						selected = name
						break
				if selected.is_empty():
					selected = "stick" if pos.x < size.x * 0.5 else "gesture"
				elif selected == "crouch":
					crouch_toggled = not crouch_toggled
				elif selected == "reload":
					reload_pending = true
				elif selected == "fire":
					fire_pending = true
				elif selected == "heart" or selected == "gun":
					_trigger_gesture(selected)
			if selected == "stick" and not fingers.values().has("stick"):
				stick_origin = pos
				stick_started_at = Time.get_ticks_msec()
				stick = Vector2.ZERO
			elif selected == "stick":
				return
			fingers[id] = selected
			finger_positions[id] = pos
			buttons[selected] = true
			if selected == "pause":
				pause_pending = true
			if selected == "gesture":
				gesture_touches[id] = {"origin": pos, "started": Time.get_ticks_msec(), "mode": "", "moved": false, "vertical_distance": 0.0, "vertical_action": ""}
		else:
			var selected: String = fingers.get(id, "")
			if gesture_touches.has(id):
				var touch: Dictionary = gesture_touches[id]
				gesture_touches.erase(id)
				if not event.canceled and visible and not game.match_paused and not game.clear_map_waiting_to_start and not _round_prompt_active():
					_drag_gesture(touch, pos, finger_positions.get(id, pos))
					if touch.mode == "" and not touch.moved:
						_trigger_gesture(bindings["Hold" if Time.get_ticks_msec() - int(touch.started) >= HOLD_MS else "Tap"])
			fingers.erase(id)
			finger_positions.erase(id)
			if not fingers.values().has(selected):
				buttons.erase(selected)
			if selected == "stick":
				stick = Vector2.ZERO
				# A quick release completes the swipe. Moving a held stick only steers.
				if not event.canceled and visible and not game.match_paused and not game.clear_map_waiting_to_start and not _round_prompt_active():
					var motion := pos - stick_origin
					if Time.get_ticks_msec() - stick_started_at <= LEFT_SWIPE_MS and motion.length() >= maxf(56.0, minf(size.x, size.y) * 0.115):
						_trigger_gesture(bindings["Left swipe"], motion.normalized())
	elif fingers.has(id):
		var selected: String = fingers[id]
		var previous: Vector2 = finger_positions.get(id, pos)
		finger_positions[id] = pos
		if selected == "stick":
			stick = (pos - stick_origin).limit_length(70.0) / 70.0
		elif not game.match_paused and not game.clear_map_waiting_to_start:
			if selected == "gesture" and not _round_prompt_active():
				_drag_gesture(gesture_touches[id], pos, previous)
			elif selected == "look" or selected == "fire":
				_turn_camera(pos.x - previous.x)
	queue_redraw()

func pressed(name: String) -> bool:
	if name == "crouch":
		return crouch_toggled
	return bool(buttons.get(name, false)) or (name == "fire" and holding_fire())

func holding_fire() -> bool:
	if bindings["Hold"] == "fire":
		for touch in gesture_touches.values():
			if touch.mode == "Hold":
				return true
	return false

func take_roll() -> bool:
	var result := roll_pending
	roll_pending = false
	roll_direction = Vector2.ZERO
	return result

func take_pause() -> bool:
	var result := pause_pending
	pause_pending = false
	return result

func take_purchase(action: String) -> bool:
	var requested := gesture_pulses.has(action)
	gesture_pulses.erase(action)
	return pressed(action) or requested

func take_fire() -> bool:
	var result := fire_pending or pressed("fire")
	fire_pending = false
	return result

func take_reload() -> bool:
	var result := reload_pending or pressed("reload")
	reload_pending = false
	return result

func take_continue() -> bool:
	var result := continue_pending
	continue_pending = false
	return result

func _draw() -> void:
	var p := _layout()
	if editing_bindings:
		_draw_bindings()
		return
	if editing:
		draw_rect(Rect2(Vector2.ZERO, size), Color(0, 0, 0, 0.45))
		_draw_button(p.reset, "RESET", 48.0)
		_draw_button(p.done, "SAVE", 48.0)
		var instruction := "DRAG BUTTONS TO POSITION" if not save_failed else "COULD NOT SAVE - TRY AGAIN"
		var font := ThemeDB.fallback_font
		var text_width := font.get_string_size(instruction, HORIZONTAL_ALIGNMENT_LEFT, -1, 20).x
		draw_string(font, Vector2((size.x - text_width) * 0.5, 130), instruction, HORIZONTAL_ALIGNMENT_LEFT, -1, 20, Color.WHITE)
		_draw_game_buttons(p)
		return
	if game.match_paused:
		_draw_button(p.layout, "LAYOUT", 55.0)
		_draw_button(p.bindings, "BINDINGS", 55.0)
		_draw_button(p.pause, "RESUME", 45.0)
		_draw_button(p.menu, "MENU", 55.0)
		return
	if _round_prompt_active():
		if not game.clear_map_waiting_to_start and (game.wanted_tally_overlay == null or not game.wanted_tally_overlay.visible):
			_draw_button(p.continue, "CONTINUE", 65.0)
		return
	_draw_game_buttons(p)

func _draw_bindings() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.09, 0.07, 0.05, 0.98))
	var first := _binding_rect(0)
	_draw_binding_text(Rect2(first.position - Vector2(0, 106), Vector2(first.size.x, 48)), "MOBILE BINDINGS", 26)
	_draw_binding_text(Rect2(first.position - Vector2(0, 56), Vector2(first.size.x, 48)), "Tap either half of a row to change its action", 18)
	for i in range(GESTURES.size()):
		var row := _binding_rect(i)
		var gesture: String = GESTURES[i]
		var action: String = ACTION_LABELS[draft_bindings[gesture]]
		draw_rect(row, Color(0.24, 0.19, 0.13))
		var caption := "Left swipe" if gesture == "Left swipe" else "Right " + gesture.to_lower().replace("swipe ", "")
		_draw_binding_text(row, "‹     %s    /    %s     ›" % [caption, action], 20)
	var slider_row := _binding_rect(GESTURES.size())
	draw_rect(slider_row, Color(0.24, 0.19, 0.13))
	var slider_label := Rect2(slider_row.position, Vector2(slider_row.size.x * 0.47, slider_row.size.y))
	_draw_binding_text(slider_label, "Aim sensitivity", 20)
	var track := _sensitivity_track()
	var thumb_x := lerpf(track.position.x, track.end.x, inverse_lerp(0.5, 2.0, draft_sensitivity))
	draw_rect(track, Color(0.12, 0.085, 0.06))
	draw_rect(Rect2(track.position, Vector2(thumb_x - track.position.x, track.size.y)), Color(0.78, 0.53, 0.30))
	draw_circle(Vector2(thumb_x, track.get_center().y), 11.0, Color(1.0, 0.86, 0.61))
	var value_rect := Rect2(Vector2(slider_row.end.x - 80.0, slider_row.position.y), Vector2(76.0, slider_row.size.y))
	_draw_binding_text(value_rect, "%d%%" % roundi(draft_sensitivity * 100.0), 18)
	var footer := _binding_rect(GESTURES.size() + 1)
	var width := footer.size.x / 3.0
	for i in range(3):
		var button := Rect2(footer.position + Vector2(i * width, 0), Vector2(width - 4, footer.size.y))
		draw_rect(button, Color(0.34, 0.26, 0.16))
		_draw_binding_text(button, ["Cancel", "Reset", "Save"][i], 20)
	if save_failed:
		_draw_binding_text(_binding_rect(GESTURES.size() + 2), "Could not save. Try again.", 18)

func _draw_binding_text(rect: Rect2, label: String, font_size: int) -> void:
	draw_string(ThemeDB.fallback_font, Vector2(rect.position.x, rect.get_center().y + font_size * 0.3),
		label, HORIZONTAL_ALIGNMENT_CENTER, rect.size.x, font_size, Color(1, 0.9, 0.72))

func _draw_game_buttons(p: Dictionary) -> void:
	if _gesture_button_visible("crouch"):
		_draw_button(p.crouch, "DUCK ON" if crouch_toggled else "DUCK", 42.0)
	if _gesture_button_visible("fire"):
		_draw_button(p.fire, "FIRE", 52.0)
	if not hud_targets.has("reload") and not editing:
		_draw_button(p.reload, "RELOAD", 42.0)
	if editing:
		_draw_button(p.heart, "HEART 5", 39.0)
		_draw_button(p.gun, "GUN 10", 39.0)
	if not hud_targets.has("pause") and not editing:
		_draw_button(p.pause, "II", 35.0)

func _draw_button(center: Vector2, label: String, radius: float) -> void:
	draw_circle(center, radius, Color(0.1, 0.08, 0.05, 0.58))
	draw_arc(center, radius, 0.0, TAU, 40, Color(1, 0.9, 0.6, 0.8), 3.0)
	var font := ThemeDB.fallback_font
	var font_size := 18
	var width := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	draw_string(font, center + Vector2(-width / 2.0, 6), label, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, Color.WHITE)
