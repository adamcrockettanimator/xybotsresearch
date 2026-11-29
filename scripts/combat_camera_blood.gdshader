shader_type canvas_item;
render_mode unshaded;

#include "res://scripts/combat_compass_pixels.gdshaderinc"

uniform bool compass_visible = false;
uniform vec2 compass_origin;
uniform vec2 compass_scale = vec2(1.0);
uniform float compass_radius;
uniform vec2 compass_center;
uniform vec2 north_pixel;
varying vec2 hud_position;

void vertex() {
	hud_position = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy;
}

void fragment() {
	if (compass_visible) {
		vec2 pixel = floor((hud_position - compass_origin) / compass_scale);
		vec2 distance = abs(pixel - compass_center);
		if (max(distance.x, distance.y) <= compass_rim_extent(compass_radius, min(distance.x, distance.y))
				|| compass_north_glyph(pixel - north_pixel)) {
			discard;
		}
	}
}
