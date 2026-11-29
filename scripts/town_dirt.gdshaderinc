const vec3 TOWN_DIRT_BASE = vec3(0.74, 0.55, 0.29);

vec3 town_dirt_color(vec2 world, float depth, float street_y) {
	vec2 texel = floor(world * 64.0);
	float fleck = fract(sin(dot(texel, vec2(127.1, 311.7))) * 43758.5453);
	float grain = (floor(fleck * 4.0) - 1.5) * 0.014 / (1.0 + depth * 0.25);
	// Compacted dirt through the middle, with rougher shoulders.
	float shoulder = abs(world.y - street_y) + fleck * 0.28;
	float worn = 1.0 - smoothstep(1.05, 2.40, shoulder);
	return (TOWN_DIRT_BASE + grain) * mix(vec3(1.0), vec3(0.95, 0.94, 0.90), worn);
}
