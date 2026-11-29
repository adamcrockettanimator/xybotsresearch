@tool
class_name MuzzleAnchorLibrary
extends Resource

## Pixel-space muzzle anchors authored with the Muzzle Anchor Editor.
## Keys are SpriteFrames animation names. Each entry can contain `right` and/or
## `left` Vector2i defaults, plus zero-based frame overrides in `frames`.

@export var sprite_frames_path: String = ""
@export var anchors: Dictionary = {}


func get_anchor(animation_name: StringName, hand: StringName, frame_index := -1) -> Variant:
	var animation: Variant = anchors.get(String(animation_name), {})
	if not animation is Dictionary:
		return null
	if frame_index >= 0:
		var frames: Variant = animation.get("frames", {})
		if frames is Dictionary:
			var frame: Variant = frames.get(frame_index, {})
			if frame is Dictionary and frame.get(String(hand)) is Vector2i:
				return frame[String(hand)]
	var result: Variant = animation.get(String(hand), null)
	return result if result is Vector2i else null


func set_anchor(animation_name: StringName, hand: StringName, pixel: Vector2i, frame_index := -1) -> void:
	var animation: Dictionary = anchors.get(String(animation_name), {})
	if frame_index >= 0:
		var frames: Dictionary = animation.get("frames", {})
		var frame: Dictionary = frames.get(frame_index, {})
		frame[String(hand)] = pixel
		frames[frame_index] = frame
		animation["frames"] = frames
	else:
		animation[String(hand)] = pixel
	anchors[String(animation_name)] = animation
	emit_changed()


func clear_anchor(animation_name: StringName, hand: StringName, frame_index := -1) -> void:
	var animation: Variant = anchors.get(String(animation_name), {})
	if not animation is Dictionary:
		return
	if frame_index >= 0:
		var frames: Dictionary = animation.get("frames", {})
		var frame: Dictionary = frames.get(frame_index, {})
		frame.erase(String(hand))
		if frame.is_empty():
			frames.erase(frame_index)
		if frames.is_empty():
			animation.erase("frames")
	else:
		(animation as Dictionary).erase(String(hand))
	if (animation as Dictionary).is_empty():
		anchors.erase(String(animation_name))
	emit_changed()
