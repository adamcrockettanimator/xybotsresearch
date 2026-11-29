extends ColorRect

signal chosen(index: int)

const CATALOG := preload("res://scripts/wave_upgrades.gd")
const HEADLINE := preload("res://assets/Fonts/High Noon.woff")
const INK := Color("#3b1b12")
const PAPER := Color("#eee4ca")
const PRESS_DEPTH := 2.0
const CONFIRM_SOUND := preload("res://assets/Audio/SFX/636650__cogfirestudios__ui-app.wav")
var touch_controls := false
var heading: Label
var cards: Array[Button] = []
var prompts: Array[Label] = []
var titles: Array[Label] = []
var descriptions: Array[Label] = []
var confirmation_sound: AudioStreamPlayer


func _ready() -> void:
	name = "WaveUpgradePicker"
	color = Color(0.08, 0.036, 0.018, 0.86)
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	z_index = 690
	hide()
	confirmation_sound = AudioStreamPlayer.new()
	confirmation_sound.stream = CONFIRM_SOUND
	confirmation_sound.volume_db = -7.0
	add_child(confirmation_sound)
	var center := CenterContainer.new()
	add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var content := VBoxContainer.new()
	content.add_theme_constant_override("separation", 26 if touch_controls else 18)
	center.add_child(content)
	heading = _label(content, "", 38 if touch_controls else 25, PAPER, HEADLINE)
	if touch_controls:
		heading.add_theme_constant_override("line_spacing", 8)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 24 if touch_controls else 16)
	content.add_child(row)
	for index in range(2):
		var slot := Control.new()
		slot.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(slot)
		var card := Button.new()
		card.focus_mode = Control.FOCUS_NONE
		card.pressed.connect(func() -> void: chosen.emit(index))
		card.add_theme_stylebox_override("normal", _card_style(Color("#d4d1c9"), Color("#746e63"), 3))
		var hover_style := _card_style(Color("#e4e0d7"), Color("#746e63"), 3)
		card.add_theme_stylebox_override("hover", hover_style)
		card.add_theme_stylebox_override("pressed", hover_style)
		slot.add_child(card)
		card.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		cards.append(card)
		var margin := MarginContainer.new()
		card.add_child(margin)
		margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
		for edge: String in ["left", "right", "top", "bottom"]:
			margin.add_theme_constant_override("margin_" + edge, 24 if touch_controls else 12)
		var copy := VBoxContainer.new()
		copy.alignment = BoxContainer.ALIGNMENT_CENTER
		copy.add_theme_constant_override("separation", 15 if touch_controls else 7)
		copy.mouse_filter = Control.MOUSE_FILTER_IGNORE
		margin.add_child(copy)
		prompts.append(_label(copy, "", 20 if touch_controls else 13, INK))
		titles.append(_label(copy, "", 34 if touch_controls else 20, INK, HEADLINE))
		descriptions.append(_label(copy, "", 26 if touch_controls else 15, INK))
		margin.minimum_size_changed.connect(_layout_cards)
	resized.connect(_layout_cards)
	_layout_cards()


func _layout_cards() -> void:
	var available_width := size.x
	var width := clampf((available_width - 80.0) * 0.5, 140.0, 540.0) if touch_controls else clampf((available_width - 40.0) * 0.5, 140.0, 255.0)
	var height := clampf(size.y * 0.46, 225.0, 340.0) if touch_controls else 150.0
	for card in cards:
		var slot := card.get_parent() as Control
		var margin := card.get_child(0) as MarginContainer
		slot.custom_minimum_size = Vector2(width, maxf(height, margin.get_combined_minimum_size().y))


func _label(parent: Control, caption: String, font_size: int, tint: Color, font: Font = null) -> Label:
	var label := Label.new()
	label.text = caption
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", tint)
	if font != null:
		label.add_theme_font_override("font", font)
	parent.add_child(label)
	return label


func present(choices: Array[String], wave: int) -> void:
	heading.text = "WAVE %d CLEARED\nCHOOSE AN UPGRADE" % wave
	for index in range(choices.size()):
		var card := cards[index]
		card.offset_top = 0.0
		card.offset_bottom = 0.0
		card.disabled = false
		prompts[index].text = "TAP TO PICK" if touch_controls else ["LB / Q", "RB / E"][index]
		titles[index].text = CATALOG.CARDS[choices[index]][0]
		descriptions[index].text = CATALOG.CARDS[choices[index]][1]
		_set_card_ink(index, INK)


func confirm_selection(selected_index: int, wave: int) -> void:
	heading.text = "WAVE %d CLEARED\nUPGRADE CONFIRMED" % wave
	for index in range(cards.size()):
		var selected := index == selected_index
		var card := cards[index]
		var style := _card_style(Color("#fff8e5"), Color("#ffc660"), 4, false) if selected else _card_style(Color("#969696"), Color("#616161"), 3)
		card.add_theme_stylebox_override("disabled", style)
		var displacement := PRESS_DEPTH if selected else 0.0
		card.offset_top = displacement
		card.offset_bottom = displacement
		card.disabled = true
		prompts[index].text = "CHOSEN" if selected else ""
		_set_card_ink(index, INK if selected else Color("#353535"))
	confirmation_sound.play()


func _card_style(fill: Color, border: Color, width: int, raised := true) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = border
	style.set_border_width_all(width)
	if raised:
		style.shadow_color = Color(0.0, 0.0, 0.0, 0.9)
		style.shadow_size = 4
		style.shadow_offset = Vector2(0, 4)
	return style


func _set_card_ink(index: int, tint: Color) -> void:
	for label in [prompts[index], titles[index], descriptions[index]]:
		label.add_theme_color_override("font_color", tint)
