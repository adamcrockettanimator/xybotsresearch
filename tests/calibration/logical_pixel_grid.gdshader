shader_type canvas_item;
render_mode unshaded;

uniform vec2 logical_size = vec2(160.0, 120.0);

void fragment() {
	vec2 logical_position = UV * logical_size;
	vec2 pixels_from_boundary = fract(logical_position + vec2(0.00001)) / fwidth(logical_position);
	// The first display pixel inside each logical cell draws its grid lines.
	vec2 line = vec2(1.0) - step(vec2(1.0), pixels_from_boundary);
	COLOR.a *= max(line.x, line.y);
}
