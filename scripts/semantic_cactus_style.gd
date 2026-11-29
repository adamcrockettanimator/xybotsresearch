extends Resource

@export_group("Paint")
@export var skin := Color("#637b35"):
	set(value):
		if skin != value:
			skin = value
			emit_changed()
@export var lit_skin := Color("#a0ad58"):
	set(value):
		if lit_skin != value:
			lit_skin = value
			emit_changed()
@export var shade_skin := Color("#35462e"):
	set(value):
		if shade_skin != value:
			shade_skin = value
			emit_changed()
@export var rib_shadow := Color("#35452a"):
	set(value):
		if rib_shadow != value:
			rib_shadow = value
			emit_changed()
@export var rib_highlight := Color("#b0b96b"):
	set(value):
		if rib_highlight != value:
			rib_highlight = value
			emit_changed()
@export var floor_shadow := Color(0.13, 0.092, 0.057, 0.54):
	set(value):
		if floor_shadow != value:
			floor_shadow = value
			emit_changed()
@export var thorn := Color("#ead89f"):
	set(value):
		if thorn != value:
			thorn = value
			emit_changed()
@export_range(1, 2) var rib_width := 1:
	set(value):
		if rib_width != value:
			rib_width = value
			emit_changed()

