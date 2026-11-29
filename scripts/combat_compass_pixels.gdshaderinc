// One boundary pixel per row in each octant, reflected across the axes.
float compass_rim_extent(float radius, float minor) {
	return floor(sqrt(max(radius * radius - minor * minor, 0.0)) + 0.5);
}

bool compass_north_glyph(vec2 delta) {
	return abs(delta.x) <= 1.0 && abs(delta.y) <= 1.0 && (delta.x != 0.0 || delta.y == -1.0);
}
