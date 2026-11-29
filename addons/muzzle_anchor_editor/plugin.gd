@tool
extends EditorPlugin

const MuzzleAnchorDock := preload("res://addons/muzzle_anchor_editor/muzzle_anchor_dock.gd")

var dock: Control


func _enter_tree() -> void:
	# A dock's hidden tabs still contribute their minimum size to the editor.
	# Keep the canvas and wrapped help text inside a scrolling viewport so they
	# cannot push Output, Debugger, and other docks below the screen.
	var scroll := ScrollContainer.new()
	scroll.name = "Muzzle Anchors"
	scroll.custom_minimum_size = Vector2(320.0, 160.0)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var content := MuzzleAnchorDock.new()
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(content)
	dock = scroll
	add_control_to_dock(DOCK_SLOT_RIGHT_UL, dock)


func _exit_tree() -> void:
	if dock != null:
		remove_control_from_docks(dock)
		dock.queue_free()
