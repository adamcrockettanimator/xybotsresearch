shader_type canvas_item;
render_mode unshaded;

#include "res://scripts/combat_compass_pixels.gdshaderinc"

uniform float map_radius;
uniform ivec2 north_pixel;
uniform vec2 north_direction = vec2(0.0, -1.0);

vec2 north_tick() {
	vec2 offset = floor(abs(north_direction) * map_radius + vec2(0.5));
	if (abs(north_direction.x) >= abs(north_direction.y)) {
		offset.x = compass_rim_extent(map_radius, offset.y);
	} else {
		offset.y = compass_rim_extent(map_radius, offset.x);
	}
	return offset * sign(north_direction);
}

void fragment() {
	vec2 pixel = floor(UV / TEXTURE_PIXEL_SIZE);
	vec2 center = floor(vec2(0.5) / TEXTURE_PIXEL_SIZE);
	vec2 offset = pixel - center;
	vec2 distances = abs(offset);
	float major = max(distances.x, distances.y);
	float edge = compass_rim_extent(map_radius, min(distances.x, distances.y));
	if (major > edge) {
		if (!compass_north_glyph(pixel - vec2(north_pixel))) {
			discard;
		}
		COLOR = vec4(0.0, 0.0, 0.0, 1.0);
	} else if (major == edge) {
		vec2 north = north_tick();
		vec2 east = vec2(-north.y, north.x);
		bool tick = offset == north || offset == east || offset == -north || offset == -east;
		COLOR = tick ? vec4(0.0, 0.0, 0.0, 1.0) : vec4(0.48, 0.37, 0.26, 1.0);
	} else {
		vec4 map_ink = texture(TEXTURE, UV);
		vec3 field = vec3(0.15, 0.12, 0.10);
		COLOR = vec4(mix(field, map_ink.rgb, map_ink.a), mix(0.5, 1.0, map_ink.a));
	}
}
