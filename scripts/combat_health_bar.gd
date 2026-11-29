extends Node2D

const HEART_TEXTURE := preload("res://assets/Items/Heart/heart_icon.png")

# Small self-contained HUD element for the first playable combat milestone.
# It deliberately draws in source pixels so the split-screen layout can place
# one bar beside each player view without relying on a separate UI scene.

static var empty_heart_texture: ImageTexture

var current_health := 3
var maximum_health := 3
var player_index := 0
# Zero keeps the original single-row layout.
var columns := 0
var heart_spacing := 5.0

func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	if empty_heart_texture == null:
		var image := HEART_TEXTURE.get_image()
		image.convert(Image.FORMAT_RGBA8)
		for y in range(image.get_height()):
			for x in range(image.get_width()):
				var pixel := image.get_pixel(x, y)
				var grey := 0.20 + pixel.v * 0.34
				image.set_pixel(x, y, Color(grey, grey, grey, pixel.a))
		empty_heart_texture = ImageTexture.create_from_image(image)

func set_health(value: int, maximum: int) -> void:
	current_health = clampi(value, 0, maximum)
	maximum_health = maxi(maximum, 1)
	queue_redraw()

func _draw() -> void:
	for heart_index in range(maximum_health):
		var column := heart_index if columns <= 0 else heart_index % columns
		var row := 0 if columns <= 0 else int(heart_index / columns)
		var rect := Rect2(Vector2(float(column) * heart_spacing, float(row) * 10.0), Vector2(10.0, 10.0)) # Draw the new icon at its authored 10x10 canvas size so its pixels map directly to the logical game grid.
		var texture: Texture2D = HEART_TEXTURE if heart_index < current_health else empty_heart_texture
		draw_texture_rect(texture, rect, false)
