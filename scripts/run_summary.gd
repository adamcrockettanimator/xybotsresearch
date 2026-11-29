extends ColorRect

const WaveUpgrades := preload("res://scripts/wave_upgrades.gd")

signal continued

const FeedbackAccess := preload("res://scripts/feedback_access.gd")
const HEADLINE := preload("res://assets/Fonts/High Noon.woff")
const HudBlockFont := preload("res://scripts/hud_block_font.gd")
const INK := Color("#3b1b12")
const PAPER := Color("#eee4ca")
const ACCENT := Color("#813b25")
const FADE_SECONDS := 0.35
const STAT_GROUPS := [
	["Enemies defeated", [
		["Green enemies", &"green"], ["Yellow enemies", &"yellow"], ["Red enemies", &"red"],
	]],
	["Kills by voice", [
		["Zach", &"voice_zach"], ["Devin", &"voice_devin"],
		["Rowan", &"voice_rowan"], ["Adam", &"voice_adam"],
	]],
	["Gunplay", [
		["Shots fired", &"shots"], ["Enemy hits landed", &"hits"], ["Misses", &"misses"],
		["Reloads started", &"reloads"], ["Hits from enemies", &"enemy_hits"],
	]],
	["Loot collected", [
		["Coins", &"coins"],
		["Hearts", &"hearts"],
		["Dual Pistols", &"dual_pistols"],
		["Full Health", &"full_health"],
	]],
	["Props destroyed", [
		["Crates broken", &"crates"], ["Barrels broken", &"barrels"],
		["Cacti destroyed", &"cacti"], ["Furniture broken", &"furniture"],
	]],
]

var headline_font: FontFile
var body_font: Font
var panel: PanelContainer
var scroll: ScrollContainer
var stats: GridContainer
var actions: BoxContainer
var continue_button: Button
var feedback_button: Button
var title: Label
var killer_line: Label
var run_line: Label
var fade: Tween
var upgrade_list: RichTextLabel
var values: Dictionary = {}
var waves_played := 0


func _ready() -> void:
	name = "RunSummary"
	color = Color.TRANSPARENT
	z_index = 710
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hide()

	# The canvas content scale can be smaller than the summary scale. Rasterize
	# glyphs at their authored size so the enlarged phone layout stays sharp.
	headline_font = HEADLINE.duplicate()
	headline_font.oversampling = 1.0
	headline_font.antialiasing = TextServer.FONT_ANTIALIASING_NONE
	body_font = ThemeDB.fallback_font.duplicate()
	if body_font is FontFile:
		body_font.oversampling = 1.0

	panel = PanelContainer.new()
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var frame := StyleBoxFlat.new()
	frame.bg_color = Color(PAPER, 0.5)
	frame.border_color = INK
	frame.set_border_width_all(4)
	frame.set_content_margin(SIDE_LEFT, 14)
	frame.set_content_margin(SIDE_RIGHT, 14)
	frame.set_content_margin(SIDE_TOP, 10)
	frame.set_content_margin(SIDE_BOTTOM, 10)
	panel.add_theme_stylebox_override("panel", frame)
	add_child(panel)

	var page := VBoxContainer.new()
	page.mouse_filter = Control.MOUSE_FILTER_IGNORE
	page.add_theme_constant_override("separation", 7)
	panel.add_child(page)
	title = _label(page, "YOU DIED", 43, INK, headline_font)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var details := VBoxContainer.new()
	details.mouse_filter = Control.MOUSE_FILTER_IGNORE
	details.add_theme_constant_override("separation", 1)
	page.add_child(details)
	killer_line = _label(details, "", 19, ACCENT)
	killer_line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	run_line = _label(details, "", 19, INK)
	run_line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	run_line.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_rule(page)

	scroll = ScrollContainer.new()
	scroll.name = "RunStatsScroll"
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_RESERVE
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.custom_minimum_size.y = 46
	scroll.scroll_deadzone = 8
	page.add_child(scroll)
	var scrollbar := scroll.get_v_scroll_bar()
	var track := StyleBoxFlat.new()
	track.bg_color = Color("#d6c6a5")
	track.set_content_margin(SIDE_LEFT, 4)
	track.set_content_margin(SIDE_RIGHT, 4)
	scrollbar.add_theme_stylebox_override("scroll", track)
	var thumb := StyleBoxFlat.new()
	thumb.bg_color = ACCENT
	for style in ["grabber", "grabber_highlight", "grabber_pressed"]:
		scrollbar.add_theme_stylebox_override(style, thumb)

	var inset := MarginContainer.new()
	inset.mouse_filter = Control.MOUSE_FILTER_PASS
	inset.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	inset.add_theme_constant_override("margin_right", 10)
	scroll.add_child(inset)
	var sheet := VBoxContainer.new()
	sheet.mouse_filter = Control.MOUSE_FILTER_PASS
	sheet.add_theme_constant_override("separation", 12)
	inset.add_child(sheet)
	stats = GridContainer.new()
	stats.mouse_filter = Control.MOUSE_FILTER_PASS
	stats.add_theme_constant_override("h_separation", 24)
	stats.add_theme_constant_override("v_separation", 12)
	sheet.add_child(stats)
	for group: Array in STAT_GROUPS:
		var column := VBoxContainer.new()
		column.mouse_filter = Control.MOUSE_FILTER_PASS
		column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		column.add_theme_constant_override("separation", 3)
		stats.add_child(column)
		_label(column, group[0].to_upper(), 15, ACCENT, headline_font)
		_rule(column)
		for entry: Array in group[1]:
			var row := HBoxContainer.new()
			row.mouse_filter = Control.MOUSE_FILTER_PASS
			column.add_child(row)
			var caption := _label(row, entry[0], 17, INK)
			caption.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			caption.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			var value := _label(row, "0", 15, INK, HudBlockFont.get_font())
			value.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			values[entry[1]] = value
	var upgrades := VBoxContainer.new()
	upgrades.mouse_filter = Control.MOUSE_FILTER_PASS
	sheet.add_child(upgrades)
	_label(upgrades, "UPGRADES USED", 15, ACCENT, headline_font)
	upgrade_list = RichTextLabel.new()
	upgrade_list.bbcode_enabled = true
	upgrade_list.fit_content = true
	upgrade_list.scroll_active = false
	upgrade_list.mouse_filter = Control.MOUSE_FILTER_PASS
	upgrade_list.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	upgrade_list.add_theme_font_override("normal_font", body_font)
	upgrade_list.add_theme_font_size_override("normal_font_size", 17)
	upgrade_list.add_theme_color_override("default_color", INK)
	upgrade_list.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	upgrades.add_child(upgrade_list)
	_rule(page)

	actions = BoxContainer.new()
	actions.mouse_filter = Control.MOUSE_FILTER_IGNORE
	actions.add_theme_constant_override("separation", 8)
	page.add_child(actions)
	feedback_button = _button("GIVE FEEDBACK", false)
	feedback_button.visible = FeedbackAccess.available()
	feedback_button.pressed.connect(_open_feedback)
	continue_button = _button("CONTINUE", true)
	continue_button.pressed.connect(func() -> void: continued.emit())
	continue_button.focus_neighbor_left = continue_button.get_path_to(feedback_button)
	feedback_button.focus_neighbor_right = feedback_button.get_path_to(continue_button)
	var prompt := _label(page, "START / SPACE TO CONTINUE", 14, INK)
	prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	resized.connect(_layout)
	get_window().size_changed.connect(_layout)


func present(counts: Dictionary, elapsed: float, played: int, cleared: int, upgrades: Dictionary, killer: String) -> void:
	if fade != null and fade.is_running():
		fade.kill()
	waves_played = played
	killer_line.text = "Killed by " + killer
	killer_line.visible = not killer.is_empty()
	var seconds := int(elapsed)
	var duration := "%d:%02d" % [seconds / 60, seconds % 60]
	run_line.text = "%s  •  %d waves played  •  %d cleared" % [duration, played, cleared]
	for key: StringName in values:
		values[key].text = str(counts.get(key, 0))
	upgrade_list.text = WaveUpgrades.labeled_upgrades(upgrades, "None")
	modulate.a = 0.0
	continue_button.disabled = true
	feedback_button.disabled = true
	show()
	_layout()
	scroll.scroll_vertical = 0
	fade = create_tween()
	fade.tween_property(self, "modulate:a", 1.0, FADE_SECONDS).set_trans(Tween.TRANS_SINE)
	fade.tween_callback(func() -> void:
		continue_button.disabled = false
		feedback_button.disabled = false
		if visible:
			continue_button.grab_focus()
	)


func accepts_input() -> bool:
	return visible and not continue_button.disabled


func scroll_stats(direction: int) -> void:
	scroll.scroll_vertical += direction * 64


func _layout() -> void:
	if not visible or size.x <= 0 or size.y <= 0:
		return
	# Keep body type readable when the game canvas shrinks on a small window.
	var screen_scale := get_viewport().get_screen_transform().get_scale().x
	if OS.has_feature("web"):
		screen_scale /= maxf(1.0, float(JavaScriptBridge.eval("window.devicePixelRatio || 1")))
	var ui_scale := maxf(1.0, 0.95 / maxf(screen_scale, 0.01))
	var available := size / ui_scale
	var gutter := clampf(minf(available.x, available.y) * 0.035, 6, 28)
	var page_size := Vector2(minf(available.x - 2 * gutter, 880), minf(available.y - 2 * gutter, 680))
	stats.columns = 1
	if page_size.x >= 790:
		stats.columns = 3
	elif page_size.x >= 550:
		stats.columns = 2
	var short_and_narrow := page_size.y < 290 and page_size.x < 370
	actions.vertical = page_size.x < 370 and not short_and_narrow
	for button in [continue_button, feedback_button]:
		button.add_theme_font_size_override("font_size", 11 if short_and_narrow else 14)
	var compact := page_size.x < 400 or page_size.y < 390
	var short := page_size.y < 290
	title.add_theme_font_size_override("font_size", 25 if short else (31 if compact else 43))
	killer_line.add_theme_font_size_override("font_size", 16 if compact else 19)
	run_line.add_theme_font_size_override("font_size", 16 if compact else 19)
	scroll.custom_minimum_size.y = 24 if short else 46
	panel.scale = Vector2.ONE * ui_scale
	panel.size = page_size
	panel.position = (size - page_size * ui_scale) * 0.5


func _open_feedback() -> void:
	FeedbackAccess.open_form("Town Waves results, wave %d" % waves_played, get_viewport_rect().size)


func _label(parent: Control, copy: String, point_size: int, ink: Color, font: Font = null) -> Label:
	var label := Label.new()
	label.text = copy
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_color_override("font_color", ink)
	label.add_theme_font_size_override("font_size", point_size)
	label.add_theme_font_override("font", font if font != null else body_font)
	parent.add_child(label)
	return label


func _rule(parent: Control) -> void:
	var line := ColorRect.new()
	line.custom_minimum_size.y = 2
	line.color = INK
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(line)


func _button(copy: String, primary: bool) -> Button:
	var button := Button.new()
	button.text = copy
	button.custom_minimum_size.y = 46
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.add_theme_font_override("font", headline_font)
	button.add_theme_font_size_override("font_size", 14)
	for state in ["normal", "hover", "pressed", "focus", "disabled"]:
		var style := StyleBoxFlat.new()
		var filled: bool = primary or state in ["hover", "pressed"]
		style.bg_color = Color.TRANSPARENT if state == "focus" else (INK if filled else PAPER)
		style.border_color = ACCENT if state == "focus" else INK
		style.set_border_width_all(3)
		style.set_content_margin(SIDE_LEFT, 10)
		style.set_content_margin(SIDE_RIGHT, 10)
		button.add_theme_stylebox_override(state, style)
	button.add_theme_color_override("font_color", PAPER if primary else INK)
	button.add_theme_color_override("font_focus_color", PAPER if primary else INK)
	button.add_theme_color_override("font_disabled_color", PAPER if primary else INK)
	button.add_theme_color_override("font_hover_color", PAPER)
	button.add_theme_color_override("font_pressed_color", PAPER)
	actions.add_child(button)
	return button
