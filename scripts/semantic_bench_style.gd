extends Resource

@export var wood := Color("#443421"):
	set(value):
		if wood == value:
			return
		wood = value
		emit_changed()
@export var floor_shadow := Color(0.11, 0.073, 0.042, 0.48):
	set(value):
		if floor_shadow == value:
			return
		floor_shadow = value
		emit_changed()
@export_range(0.0, 1.0, 0.01) var drop_shadow_strength := 0.85:
	set(value):
		if drop_shadow_strength == value:
			return
		drop_shadow_strength = value
		emit_changed()
@export_range(0.0, 2.0, 0.05) var ao_strength := 0.90:
	set(value):
		if ao_strength == value:
			return
		ao_strength = value
		emit_changed()
@export_range(0.0, 1.0, 0.01) var ridge_strength := 0.29:
	set(value):
		if ridge_strength == value:
			return
		ridge_strength = value
		emit_changed()
@export_range(0.0, 1.0, 0.01) var valley_strength := 0.21:
	set(value):
		if valley_strength == value:
			return
		valley_strength = value
		emit_changed()
@export_range(0.5, 2.0, 0.05) var cavity_width := 1.0:
	set(value):
		if cavity_width == value:
			return
		cavity_width = value
		emit_changed()
## Forward depths for the baked joint shadows and cavity strokes.
@export var cavity_fade := Vector2(0.38, 0.68):
	set(value):
		if cavity_fade == value:
			return
		cavity_fade = value
		emit_changed()
