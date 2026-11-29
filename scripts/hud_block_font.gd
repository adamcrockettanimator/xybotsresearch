extends RefCounted

const HEIGHT := 5
const GLYPHS := {
	"0": ["111", "101", "101", "101", "111"],
	"1": ["010", "110", "010", "010", "111"],
	"2": ["111", "001", "111", "100", "111"],
	"3": ["111", "001", "111", "001", "111"],
	"4": ["101", "101", "111", "001", "001"],
	"5": ["111", "100", "111", "001", "111"],
	"6": ["111", "100", "111", "101", "111"],
	"7": ["111", "001", "001", "010", "010"],
	"8": ["111", "101", "111", "101", "111"],
	"9": ["111", "101", "111", "001", "111"],
	":": ["0", "1", "0", "1", "0"],
	"I": ["111", "010", "010", "010", "111"],
	"N": ["1001", "1101", "1011", "1001", "1001"],
	"F": ["111", "100", "110", "100", "100"],
	"∞": ["00000", "11011", "10101", "11011", "00000"],
}

static var _font: FontFile


static func get_font() -> FontFile:
	if _font != null:
		return _font
	var atlas := Image.create_empty(GLYPHS.size() * 6, HEIGHT, false, Image.FORMAT_RGBA8)
	var font := FontFile.new()
	font.fixed_size = HEIGHT
	font.fixed_size_scale_mode = TextServer.FIXED_SIZE_SCALE_INTEGER_ONLY
	font.antialiasing = TextServer.FONT_ANTIALIASING_NONE
	font.set_cache_ascent(0, HEIGHT, HEIGHT)
	var cache_size := Vector2i(HEIGHT, 0)
	var offset := 0
	for character: String in GLYPHS:
		var rows: Array = GLYPHS[character]
		var width: int = rows[0].length()
		for y in HEIGHT:
			for x in width:
				if rows[y][x] == "1":
					atlas.set_pixel(offset + x, y, Color.WHITE)
		var glyph := character.unicode_at(0)
		font.set_glyph_advance(0, HEIGHT, glyph, Vector2(width + 1, 0))
		font.set_glyph_offset(0, cache_size, glyph, Vector2(0, -HEIGHT))
		font.set_glyph_size(0, cache_size, glyph, Vector2(width, HEIGHT))
		font.set_glyph_uv_rect(0, cache_size, glyph, Rect2(offset, 0, width, HEIGHT))
		font.set_glyph_texture_idx(0, cache_size, glyph, 0)
		offset += 6
	font.set_texture_image(0, cache_size, 0, atlas)
	_font = font
	return _font
