extends Node2D

const HEART := preload("res://assets/Items/Heart/hud_heart_icon.tres")
const GUN := preload("res://assets/Items/Gun/gun_01.png")
const SIZE := Vector2(13, 9)
const FIVE := ["111", "110", "001", "110"]
const TEN := ["10111", "10101", "10101", "10111"]
const PRICE_SCALE := 0.75
const DISABLED_PRICE_COLOR := Color("#808080")

static var grey_heart: ImageTexture
static var grey_gun: ImageTexture

var price := 5
var affordable := false


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	if grey_heart == null:
		grey_heart = _grey_texture(HEART.atlas.get_image().get_region(Rect2i(HEART.region)))
		grey_gun = _grey_texture(GUN.get_image())


func set_coins(coins: int) -> void:
	var can_afford := coins >= price
	if can_afford != affordable:
		affordable = can_afford
		queue_redraw()


func _draw() -> void:
	var heart := price == 5
	var icon: Texture2D = HEART if heart else GUN
	if not affordable:
		icon = grey_heart if heart else grey_gun
	if heart:
		draw_texture_rect(icon, Rect2(2, 1, 5, 5), false)
	else:
		draw_texture_rect(icon, Rect2(0, 0, 8, 8), false)
	var digits := FIVE if heart else TEN
	var corner := Vector2(7 if heart else 9, 0)
	var ink := Color.BLACK if affordable else DISABLED_PRICE_COLOR
	var width: int = digits[0].length()
	draw_set_transform(corner, 0.0, Vector2.ONE * PRICE_SCALE)
	for y in digits.size():
		for x in width:
			if digits[y][x] == "1":
				draw_rect(Rect2(Vector2(x, y), Vector2.ONE), ink)


static func _grey_texture(image: Image) -> ImageTexture:
	image.convert(Image.FORMAT_RGBA8)
	for y in image.get_height():
		for x in image.get_width():
			var pixel := image.get_pixel(x, y)
			var grey := 0.24 + pixel.get_luminance() * 0.46
			image.set_pixel(x, y, Color(grey, grey, grey, pixel.a))
	return ImageTexture.create_from_image(image)
