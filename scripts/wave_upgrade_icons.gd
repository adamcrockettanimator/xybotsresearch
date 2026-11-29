extends Control

const CATALOG := preload("res://scripts/wave_upgrades.gd")
const CombatCompass := preload("res://scripts/combat_compass.gd")
const HudBlockFont := preload("res://scripts/hud_block_font.gd")
const MISSING_ICON := preload("res://assets/UI/WaveUpgrades/no_image.png")
const NO_BREAK_SPACE := "\u00a0"
const ICON_SLOT := Vector2(14.0, 13.0)
const ICON_GAP := 2.0
const SIDE_MARGIN := 2.0
const ICONS := {
	"health": preload("res://assets/UI/WaveUpgrades/extra_health.png"),
	"speed": preload("res://assets/UI/WaveUpgrades/quick_feet.png"),
	"ammo": preload("res://assets/UI/WaveUpgrades/extra_bullet.png"),
	"interrupt": preload("res://assets/UI/WaveUpgrades/quick_draw.png"),
	"full_heal": preload("res://assets/UI/WaveUpgrades/med.png"),
	"enemy_gold": preload("res://assets/UI/WaveUpgrades/blood_money.png"),
	"prop_health": preload("res://assets/UI/WaveUpgrades/hidden_meds.png"),
	"prop_gold": preload("res://assets/UI/WaveUpgrades/hidden_stash.png"),
	"spread": preload("res://assets/UI/WaveUpgrades/split_shot.png"),
	"permanent_dual": preload("res://assets/UI/WaveUpgrades/two_iron_outlaw.png"),
	"infinite": preload("res://assets/UI/WaveUpgrades/infinite_ammo.png"),
	"speedload": preload("res://assets/UI/WaveUpgrades/fast_loader.png"),
	"fire": preload("res://assets/UI/WaveUpgrades/flame_shot.png"),
	"regen": preload("res://assets/UI/WaveUpgrades/regem.png"),
	"kill_heal": preload("res://assets/UI/WaveUpgrades/life_steal.png"),
	"prop_respawn": preload("res://assets/UI/WaveUpgrades/restock.png"),
}

var touch_controls := false
var ranks: Dictionary = {}


static func texture_for(id: String) -> Texture2D:
	return ICONS.get(id, MISSING_ICON)


static func labeled_upgrades(upgrades: Dictionary, icon_scale: int, empty_label: String) -> String:
	var entries := PackedStringArray()
	for id: String in upgrades:
		var texture := texture_for(id)
		var icon_size := Vector2i(texture.get_size()) * icon_scale
		var title: String = CATALOG.CARDS[id][0]
		var rank := int(upgrades[id])
		var art := "[img=%dx%d]%s[/img]" % [icon_size.x, icon_size.y, texture.resource_path]
		var suffix := " ×%d" % rank if rank > 1 else ""
		var name_and_rank := (title + suffix).replace(" ", NO_BREAK_SPACE)
		entries.append(art + NO_BREAK_SPACE + name_and_rank)
	return "   ".join(entries) if not entries.is_empty() else empty_label


func _ready() -> void:
	name = "WaveUpgradeHUD"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	z_index = 210
	resized.connect(queue_redraw)


func display(upgrades: Dictionary) -> void:
	ranks = upgrades.duplicate()
	queue_redraw()


func _draw() -> void:
	if ranks.is_empty():
		return
	# Leave room for the compass on desktop and the touch controls on mobile.
	var top := 40.0 if touch_controls else 12.0
	var bottom := size.y - (34.0 if touch_controls else CombatCompass.SIZE + CombatCompass.MARGIN + 3.0)
	var row_step := ICON_SLOT.y + ICON_GAP
	var rows := maxi(1, floori((bottom - top + ICON_GAP) / row_step))
	var columns := ceili(float(ranks.size()) / rows)
	var column_gap := clampf(floorf((size.x - 2.0 * SIDE_MARGIN - columns * ICON_SLOT.x) / maxi(1, columns - 1)), 0.0, ICON_GAP)
	var column_step := ICON_SLOT.x + column_gap
	var index := 0
	for id: String in ranks:
		var column := floori(float(index) / rows)
		var origin := Vector2(SIDE_MARGIN + column * column_step, top + (index % rows) * row_step)
		var texture := texture_for(id)
		draw_texture(texture, origin + ((ICON_SLOT - texture.get_size()) * 0.5).floor())
		var rank := int(ranks[id])
		if rank > 1:
			var label := str(rank)
			var font := HudBlockFont.get_font()
			var width := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, HudBlockFont.HEIGHT).x
			var baseline := origin + ICON_SLOT - Vector2(width, 0.0)
			draw_string(font, baseline + Vector2.ONE, label, HORIZONTAL_ALIGNMENT_LEFT, -1, HudBlockFont.HEIGHT, Color("#382216"))
			draw_string(font, baseline, label, HORIZONTAL_ALIGNMENT_LEFT, -1, HudBlockFont.HEIGHT, Color("#ffe4a0"))
		index += 1
