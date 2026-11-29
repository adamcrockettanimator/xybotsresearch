shader_type canvas_item;
render_mode unshaded;

#include "res://scripts/coordinate_frame_daylight.gdshaderinc"
#include "res://scripts/coordinate_frame_bayer2.gdshaderinc"

uniform vec3 eye;
uniform vec2 forward;
uniform vec2 right;
uniform vec2 projection_center;
uniform float focal_length;
uniform float cell_scale;
uniform float haze_depth;
// Player screen offset, world depth, cutaway core and feather in logical pixels.
uniform vec4 camera_cutaway;
uniform vec3 sun_direction;
uniform vec2 ground_world_x;
uniform vec4 skin : source_color;
uniform vec4 lit_skin : source_color;
uniform vec4 shade_skin : source_color;
uniform vec4 rib_shadow : source_color;
uniform vec4 rib_highlight : source_color;
uniform vec4 floor_shadow : source_color;
uniform vec4 thorn : source_color;
uniform int rib_width;
uniform int lod;
uniform float relief;

// Ring centers and radii measured from Cactus 01 LOD1–4, in source units.
// The horizontal axes are Blender Y and -X, relative to the trunk base.
// The shared nodes make each elbow a continuous tapered stem.
const vec4 KNOTS[12] = {
	vec4(0.000, 0.000, 0.00, 0.130),
	vec4(0.005, -0.025, 1.22, 0.171),
	vec4(0.054, 0.092, 2.40, 0.186),
	vec4(0.080, 0.121, 2.50, 0.094),
	vec4(-0.050, 0.002, 1.29, 0.104),
	vec4(-0.391, -0.010, 1.38, 0.107),
	vec4(-0.453, 0.004, 1.57, 0.124),
	vec4(-0.466, 0.058, 2.02, 0.121),
	vec4(0.081, -0.012, 1.02, 0.108),
	vec4(0.451, 0.016, 1.14, 0.117),
	vec4(0.531, 0.025, 1.34, 0.139),
	vec4(0.451, 0.054, 1.85, 0.132)
};
const int LINKS[9] = {0, 1, 2, 4, 5, 6, 8, 9, 10};
// LOD4 keeps the widest ring and a single elbow on each arm.
const vec4 COARSE_KNOTS[9] = {
	vec4(0.000, 0.000, 0.000, 0.134), vec4(0.006, -0.024, 1.221, 0.171), vec4(0.050, 0.099, 2.409, 0.186),
	vec4(-0.032, 0.007, 1.291, 0.108), vec4(-0.433, -0.012, 1.378, 0.111), vec4(-0.458, 0.043, 2.009, 0.128),
	vec4(0.091, -0.013, 1.023, 0.108), vec4(0.504, 0.022, 1.138, 0.118), vec4(0.457, 0.053, 1.837, 0.145)
};
// The 51-vertex Blender LOD reduces to three axes at this screen scale.
// Keep its arm attachment heights, elbow positions, and unequal tips.
const vec3 FORK[8] = {
	vec3(0.000, 0.000, 0.000), vec3(0.087, 0.127, 2.595),
	vec3(-0.032, 0.007, 1.291), vec3(-0.433, -0.012, 1.378), vec3(-0.463, 0.058, 2.137),
	vec3(0.091, -0.013, 1.023), vec3(0.504, 0.022, 1.138), vec3(0.411, 0.063, 1.984)
};
const float NO_HIT = 1e6;
const float NEAR = 0.022;
varying vec2 logical_position;
varying flat vec2 snapped_projection_center;
varying flat vec2 snapped_anchor;
varying flat vec2 fork_cells[8];
varying flat float projected_height;
varying flat int fork_active;
varying flat vec2 thorn_sample;

vec2 screen_offset(vec3 point) {
	vec3 relative = point - eye;
	float depth = max(dot(relative.xy, forward), NEAR);
	return vec2(dot(relative.xy, right), -relative.z) * focal_length / depth;
}

float fork_column(vec2 a, vec2 b, float row) {
	float t = a.y == b.y ? 0.0 : (row - a.y) / (b.y - a.y);
	return floor(mix(a.x, b.x, clamp(t, 0.0, 1.0)) + 0.5);
}

// x is the across-band coordinate. y tips the normal upwards at a crown
// or on the top of a horizontal arm. A negative x means no coverage.
vec2 fork_stroke(vec2 cell, vec2 a, vec2 b, float width, bool crown) {
	vec2 span = abs(b - a);
	bool horizontal = span.x > span.y;
	if (horizontal) {
		cell = cell.yx;
		a = a.yx;
		b = b.yx;
	}
	if (cell.y < min(a.y, b.y) || cell.y > max(a.y, b.y)) return vec2(-1.0);
	float lane = cell.x - fork_column(a, b, cell.y) + floor((width - 1.0) * 0.5);
	if (lane < 0.0 || lane >= width) return vec2(-1.0);
	if (width < 2.0) return vec2(0.5, 0.0);
	float face = lane / (width - 1.0);
	if (horizontal) return vec2(0.5, 1.0 - face * 2.0);
	if (crown && a.y - b.y >= 2.0 && cell.y == b.y) {
		float crown_lane = width > 2.0 ? 1.0 : float(dot(right, sun_direction.xy) > 0.0);
		if (lane != crown_lane) return vec2(-1.0);
		return vec2(face, 0.72);
	}
	return vec2(face, 0.0);
}

vec2 fork_surface(vec2 cell) {
	float arm_width = lod >= 7 ? 1.0 : 2.0;
	float trunk_width = lod == 5 ? 3.0 : arm_width;
	vec2 hit = fork_stroke(cell, fork_cells[0], fork_cells[1], trunk_width, true);
	if (hit.x >= 0.0) return hit;
	hit = fork_stroke(cell, fork_cells[3], fork_cells[4], arm_width, true);
	if (hit.x >= 0.0) return hit;
	hit = fork_stroke(cell, fork_cells[6], fork_cells[7], arm_width, true);
	if (hit.x >= 0.0) return hit;
	hit = fork_stroke(cell, fork_cells[2], fork_cells[3], arm_width, false);
	if (hit.x >= 0.0) return hit;
	return fork_stroke(cell, fork_cells[5], fork_cells[6], arm_width, false);
}

float first_root(float a, float b, float c) {
	if (abs(a) < 0.00001) {
		float linear = -c / min(-0.00001, 2.0 * b);
		return b < 0.0 && linear > NEAR ? linear : NO_HIT;
	}
	float determinant = b * b - a * c;
	if (determinant < 0.0) return NO_HIT;
	float entry = (-b - sqrt(determinant)) / a;
	return entry > NEAR ? entry : NO_HIT;
}

// The conical flank is tangent to the two rounded ends. Nearest surface
// wins across all links so an arm can pass in front of the trunk at an angle.
vec2 stem_surface(vec3 ray, vec4 start, vec4 end) {
	vec3 span = end.xyz - start.xyz;
	float span_length = length(span);
	vec3 axis = span / span_length;
	vec3 relative = eye - start.xyz;
	float ray_axis = dot(ray, axis);
	float from_axis = dot(relative, axis);
	vec3 radial_ray = ray - axis * ray_axis;
	vec3 radial_from = relative - axis * from_axis;
	float taper = (end.w - start.w) / span_length;
	float cone = 1.0 - taper * taper;
	float radius = start.w + from_axis * taper;
	float change = ray_axis * taper;
	float side = first_root(
		cone * dot(radial_ray, radial_ray) - change * change,
		cone * dot(radial_ray, radial_from) - change * radius,
		cone * dot(radial_from, radial_from) - radius * radius);
	float axial = from_axis + side * ray_axis;
	if (axial < -start.w * taper || axial > span_length - end.w * taper) side = NO_HIT;
	float ray_sq = dot(ray, ray);
	float start_cap = first_root(ray_sq, dot(ray, relative), dot(relative, relative) - start.w * start.w);
	vec3 tip_offset = eye - end.xyz;
	float end_cap = first_root(ray_sq, dot(ray, tip_offset), dot(tip_offset, tip_offset) - end.w * end.w);
	// The root sphere is buried where it passes below the floor.
	if (eye.z + ray.z * start_cap < 0.0) start_cap = NO_HIT;
	if (eye.z + ray.z * side < 0.0) side = NO_HIT;
	if (start_cap < min(side, end_cap)) return vec2(start_cap, 0.0);
	if (end_cap < side) return vec2(end_cap, span_length);
	return vec2(side, clamp((axial + start.w * taper) / cone, 0.0, span_length));
}

vec4 cage_knot(int knot) {
	return lod >= 4 ? COARSE_KNOTS[knot] : KNOTS[knot];
}

// The two links on either side of an elbow use the same frame at their
// shared ring. The shaded faces can follow the bend without changing phase.
vec3 knot_axis(int knot) {
	int count = lod >= 4 ? 3 : 4;
	int index = knot % count;
	if (index == 0) return normalize(cage_knot(knot + 1).xyz - cage_knot(knot).xyz);
	vec3 incoming = normalize(cage_knot(knot).xyz - cage_knot(knot - 1).xyz);
	if (index == count - 1) return incoming;
	return normalize(incoming + normalize(cage_knot(knot + 1).xyz - cage_knot(knot).xyz));
}

vec3 ring_direction(vec3 axis, float angle) {
	vec3 across = normalize(cross(axis, vec3(0.0, 1.0, 0.0)));
	return cos(angle) * cross(across, axis) + sin(angle) * across;
}

vec3 skin_tone(float sunlight) {
	vec3 paint = mix(skin.rgb, lit_skin.rgb, clamp(sunlight, 0.0, 1.0) * 0.82);
	return mix(paint, shade_skin.rgb, clamp(-sunlight, 0.0, 1.0) * 0.82);
}

vec3 stem_face(vec3 normal, vec3 axis, vec3 view, float diameter_px) {
	vec3 front = view - axis * dot(view, axis);
	float axial = dot(normal, axis);
	float radial = sqrt(max(0.0, 1.0 - axial * axial));
	if (dot(front, front) < 0.03 || radial < 0.05) return normal;
	front = normalize(front);
	vec3 across = cross(axis, front);
	float side = clamp(dot(normal, across) / radial, -1.0, 1.0);
	// Two equally broad front faces and two thinner faces at the edges.
	// Join the edge faces to the front pair once they no longer have a cell.
	float edge = step(0.72, abs(side)) * smoothstep(4.0, 6.0, diameter_px);
	float face = side < 0.0 ? -1.0 : 1.0;
	face *= mix(0.36, 0.90, edge);
	return (front * sqrt(1.0 - face * face) + across * face) * radial + axis * axial;
}

float arm_drop_shadow(vec3 point, vec4 join, vec3 arm, float pixel_size) {
	vec2 outward = normalize(arm.xy - join.xy);
	vec2 side = vec2(-outward.y, outward.x);
	vec2 from_join = point.xy - join.xy;
	float drop = join.z - join.w * 0.25 - point.z;
	if (drop < 0.0 || dot(from_join, outward) <= 0.0) return 0.0;
	// A narrow vertical strip on the receiving side of the trunk.
	float width = max(join.w, pixel_size * 0.62);
	float strip = 1.0 - smoothstep(width * 0.82, width, abs(dot(from_join, side)));
	return strip * (1.0 - smoothstep(0.035, 0.19, drop)) * 0.40;
}

vec3 rib_at(vec4 knot, vec3 axis, float angle) {
	return knot.xyz + ring_direction(axis, angle) * knot.w;
}

bool rib_edge_cell(vec2 cell, vec2 a, vec2 b, bool vertical, bool bounded) {
	if (!vertical) {
		cell = cell.yx;
		a = a.yx;
		b = b.yx;
	}
	if (bounded && (cell.y < floor(min(a.y, b.y)) || cell.y > floor(max(a.y, b.y)))) return false;
	float column = fork_column(a - vec2(0.5), b - vec2(0.5), cell.y);
	return cell.x >= column && cell.x < column + float(rib_width);
}

bool crown_edge_cell(vec2 cell, vec4 crown, vec3 axis, float angle, vec2 shoulder) {
	// The cap is spherical. Follow a meridian through two projected chords
	// whose radius shrinks as the rib approaches the pole.
	vec3 radial = ring_direction(axis, angle);
	vec2 middle = snapped_projection_center + screen_offset(crown.xyz + crown.w * (radial * 0.908 + axis * 0.42));
	vec2 upper = snapped_projection_center + screen_offset(crown.xyz + crown.w * (radial * 0.60 + axis * 0.80));
	vec2 low_span = abs(middle - shoulder);
	vec2 high_span = abs(upper - middle);
	return rib_edge_cell(cell, shoulder, middle, low_span.y >= low_span.x, true)
		|| rib_edge_cell(cell, middle, upper, high_span.y >= high_span.x, true);
}

float rib_light(float angle, float step_angle, float recess, vec3 axis, float axial, float radial, vec3 sun) {
	float crest = floor(angle / step_angle + 0.5) * step_angle;
	float half_step = step_angle * 0.5;
	float slope = atan(1.0 - recess * cos(half_step), recess * sin(half_step));
	vec3 facet = ring_direction(axis, crest + (angle < crest ? -slope : slope));
	return round(dot(facet * radial + axis * axial, sun) * 3.0) / 3.0;
}

vec3 stem_paint(vec2 cell, vec3 point, float depth, int knot, float along) {
	vec4 start = cage_knot(knot);
	vec4 end = cage_knot(knot + 1);
	vec3 span = end.xyz - start.xyz;
	float section = along / length(span);
	vec3 center = mix(start.xyz, end.xyz, section);
	vec3 normal = normalize(point - center);
	vec3 first_axis = knot_axis(knot);
	vec3 last_axis = knot_axis(knot + 1);
	vec3 axis = normalize(mix(first_axis, last_axis, section));
	vec3 view = normalize(eye - center);
	vec3 sun = sun_direction;
	float radius = mix(start.w, end.w, section);
	float pixel_size = depth * cell_scale / focal_length;
	float diameter_px = 2.0 * radius / pixel_size;
	bool trunk = knot < (lod >= 4 ? 3 : 4);
	float sunlight = dot(stem_face(normal, axis, view, diameter_px), sun);
	float crest_light = 0.0;
	float valley_shade = 0.0;
	float axial = dot(normal, axis);
	float radial = sqrt(max(0.0, 1.0 - axial * axial));
	if (lod <= 3 && projected_height > 46.0 && diameter_px > 4.0 && radial > 0.42) {
		float step_angle = TAU / (trunk ? 12.0 : 8.0);
		vec3 ring_front = ring_direction(axis, 0.0);
		vec3 ring_side = ring_direction(axis, PI * 0.5);
		float angle = atan(dot(normal, ring_side), dot(normal, ring_front));
		float sector = floor(angle / step_angle + 0.5);
		float crest_angle = sector * step_angle;
		float flank = (angle - crest_angle) / step_angle;
		float half_step = step_angle * 0.5;
		float slope_side = flank < 0.0 ? -1.0 : 1.0;
		// Whole projected size owns the paint transition across grid LODs.
		// Each finer rib family blends into the broader form under it.
		float support = smoothstep(4.0, 9.0, diameter_px) * smoothstep(0.42, 0.92, radial);
		float broad = support * smoothstep(46.0, 87.0, projected_height);
		float fine = support * smoothstep(105.0, 193.0, projected_height);
		float broad_step = TAU / (trunk ? 8.0 : 6.0);
		sunlight = mix(sunlight, rib_light(angle, broad_step, 0.76, axis, axial, radial, sun), broad * 0.83);
		if (fine > 0.0) {
			sunlight = mix(sunlight, rib_light(angle, step_angle, 0.85, axis, axial, radial, sun), fine * 0.83);
		}

		if (lod == 1 && relief > 0.0) {
			// Rasterize whole cells between the shared ring points. Face
			// shading and the projected strokes use the same crest angles.
			vec2 spine = screen_offset(end.xyz) - screen_offset(start.xyz);
			bool vertical = abs(spine.y) >= abs(spine.x);
			vec3 middle_axis = normalize(first_axis + last_axis);
			vec3 middle_view = normalize(eye - (start.xyz + end.xyz) * 0.5);
			float mean_pitch = 0.5 * (start.w + end.w) * step_angle * focal_length
				/ max(dot((start.xy + end.xy) * 0.5 - eye.xy, forward), NEAR);
			vec3 crest = ring_direction(middle_axis, crest_angle);
			float valley_angle = crest_angle + slope_side * half_step;
			vec3 valley = ring_direction(middle_axis, valley_angle);
			float crest_facing = dot(crest, middle_view);
			float valley_facing = dot(valley, middle_view);
			vec2 crest_a = snapped_projection_center + screen_offset(rib_at(start, first_axis, crest_angle));
			vec2 crest_b = snapped_projection_center + screen_offset(rib_at(end, last_axis, crest_angle));
			vec2 valley_a = snapped_projection_center + screen_offset(rib_at(start, first_axis, valley_angle));
			vec2 valley_b = snapped_projection_center + screen_offset(rib_at(end, last_axis, valley_angle));
			float cap_rise = dot(normal, last_axis);
			bool on_crown = knot % 4 == 2 && section >= 0.999 && cap_rise > 0.0;
			float ink = relief * (on_crown ? 1.0 - smoothstep(0.34, 0.80, cap_rise) : 1.0);
			if (crest_facing > 0.36 && mean_pitch * crest_facing > 1.8 && dot(crest, sun) > 0.12
					&& (on_crown ? crown_edge_cell(cell, end, last_axis, crest_angle, crest_b)
						: rib_edge_cell(cell, crest_a, crest_b, vertical, false))) {
				crest_light = ink;
			}
			if (valley_facing > 0.36 && mean_pitch * valley_facing > 1.8
					&& (on_crown ? crown_edge_cell(cell, end, last_axis, valley_angle, valley_b)
						: rib_edge_cell(cell, valley_a, valley_b, vertical, false))) {
				valley_shade = ink;
			}
		}

	}
	vec3 paint = skin_tone(sunlight);
	paint = mix(paint, rib_highlight.rgb, crest_light * 0.49);
	paint = mix(paint, rib_shadow.rgb, valley_shade * 0.47);
	float base = (1.0 - smoothstep(0.0, 0.43, point.z)) * 0.37;
	float junction = 0.0;
	if (trunk) {
		int high = lod >= 4 ? 3 : 4;
		int low = lod >= 4 ? 6 : 8;
		junction = max(
			arm_drop_shadow(point, cage_knot(high), cage_knot(high + 1).xyz, pixel_size),
			arm_drop_shadow(point, cage_knot(low), cage_knot(low + 1).xyz, pixel_size));
	}
	paint = mix(paint, rib_shadow.rgb * 0.64, max(base, junction));
	return daylight_color(paint, haze_depth);
}

float ground_cast_shadow(vec3 ray) {
	if (ray.z >= -0.0001) return 0.0;
	float depth = -eye.z / ray.z;
	if (depth <= NEAR) return 0.0;
	vec2 hit = eye.xy + ray.xy * depth;
	vec2 world = vec2(dot(hit, ground_world_x), dot(hit, vec2(-ground_world_x.y, ground_world_x.x)));
	return (1.0 - smoothstep(0.4, 1.0, length((world - vec2(0.24, 0.036)) / vec2(0.42, 0.16)))) * 0.42;
}

vec4 project_thorn(vec2 seed, vec2 screen_center, float height_px) {
	if (height_px <= 53.0) return vec4(0.0);
	int encoded = int(-seed.x) - 1;
	int branch = encoded / 2;
	int part = encoded % 2;
	int row = int(seed.y) / 12;
	int sector = int(seed.y) % 12;
	int row_group = (row + sector / 2) % 3;
	bool sparse = row_group == 0 && sector % (branch == 0 ? 3 : 2) == 0;
	// Stable ranks thin the pattern while the remaining one-pixel thorns
	// become translucent and reveal the same skin underneath.
	float distance_alpha = smoothstep(53.0, 75.0, height_px);
	float density = distance_alpha;
	if (!sparse) {
		if ((row + sector) % 2 != 0) return vec4(0.0);
		density *= row_group < 1 ? smoothstep(128.0, 204.0, height_px)
			: smoothstep(152.0, 228.0, height_px);
	}
	float rank = (float((row * 17 + sector * 11 + branch * 7) % 31) + 0.5) / 31.0;
	float opacity = distance_alpha * smoothstep(max(0.0, rank - 0.18), rank, density);
	if (opacity <= 0.0) return vec4(0.0);

	float along = float(row) * 0.25 + float(sector % 2) * 0.10;
	int first = branch * 4;
	for (int knot = first; knot < first + 3; knot++) {
		vec4 start = KNOTS[knot];
		vec4 end = KNOTS[knot + 1];
		float length_world = distance(start.xyz, end.xyz);
		if (along >= length_world) {
			along -= length_world;
			continue;
		}
		if (along < 0.035 || along > length_world - 0.035) return vec4(0.0);
		float t = along / length_world;
		float angle = float(sector) * TAU / (branch == 0 ? 12.0 : 8.0);
		vec3 axis = normalize(mix(knot_axis(knot), knot_axis(knot + 1), t));
		vec3 outward = ring_direction(axis, angle);
		vec3 center = mix(start.xyz, end.xyz, t);
		float radius = mix(start.w, end.w, t);
		vec3 root = center + outward * (radius + 0.006);
		float root_depth = dot(root.xy - eye.xy, forward);
		if (root_depth <= NEAR) return vec4(0.0);
		float facing = dot(outward, normalize(eye - root));
		float diameter_px = 2.0 * radius * focal_length / root_depth;
		float tip_budget = smoothstep(72.0, 133.0, height_px) * smoothstep(9.0, 18.0, diameter_px);
		bool has_tip = tip_budget > rank;
		vec2 root_screen = screen_center + screen_offset(root);
		if (part == 0) {
			if (facing < -0.04) return vec4(0.0);
			return vec4(floor(root_screen), root_depth, has_tip ? -opacity : opacity);
		}
		if (!has_tip) return vec4(0.0);
		// Keep the tip's depth even on the far side. It can clear the
		// outline until a stem crosses in front of its snapped pixel.
		vec3 tip = root + outward * 0.052 + axis * 0.036;
		float tip_depth = dot(tip.xy - eye.xy, forward);
		if (tip_depth <= NEAR) return vec4(0.0);
		vec2 delta = screen_offset(tip) - screen_offset(root);
		float side = abs(delta.x) >= 0.45 ? sign(delta.x) : 0.0;
		float rise = delta.y > 0.35 ? 1.0 : -1.0;
		return vec4(floor(root_screen) + vec2(side, rise), tip_depth, opacity);
	}
	return vec4(0.0);
}

void vertex() {
	// Move the whole cage as one sprite on the logical grid. The trunk's
	// middle ring is the anchor for the silhouette, strokes, and contact.
	vec2 anchor = projection_center + screen_offset(KNOTS[1].xyz);
	snapped_anchor = floor(anchor) + vec2(0.5);
	snapped_projection_center = projection_center + snapped_anchor - anchor;
	projected_height = FORK[1].z * focal_length / max(dot(KNOTS[1].xy - eye.xy, forward), NEAR);
	// An oblique arm stays in its projected 3D overlap at middle distance.
	fork_active = int(lod >= 7 || (lod >= 5 && projected_height <= 22.0
		&& abs(eye.y) > length(eye.xy) * 0.80));
	thorn_sample = vec2(0.0);
	if (UV.x < -0.5) {
		vec4 sample_data = lod <= 3 && thorn.a > 0.0
			? project_thorn(UV, snapped_projection_center, projected_height) : vec4(0.0);
		thorn_sample = sample_data.zw;
		VERTEX = sample_data.z > 0.0 ? VERTEX + sample_data.xy : vec2(-4096.0);
	} else if (fork_active != 0) {
		for (int i = 0; i < 8; i++) {
			fork_cells[i] = floor(snapped_projection_center + screen_offset(FORK[i]));
		}
		if (lod >= 7) {
			// One vertical column per upright, with a single square elbow.
			fork_cells[0].x = floor(snapped_anchor.x);
			fork_cells[1].x = fork_cells[0].x;
			fork_cells[3] = vec2(fork_cells[4].x, fork_cells[2].y);
			fork_cells[6] = vec2(fork_cells[7].x, fork_cells[5].y);
		} else {
			// Where an arm is visibly out to the side, retain a background
			// column between the two-pixel arm and the widened trunk.
			for (int elbow = 3; elbow <= 6; elbow += 3) {
				int tip = elbow + 1;
				float trunk_at_tip = fork_column(fork_cells[0], fork_cells[1], fork_cells[tip].y);
				float offset = fork_cells[tip].x - trunk_at_tip;
				if (abs(offset) >= 2.0) {
					float side = sign(offset);
					float spacing = lod == 5 && side < 0.0 ? 4.0 : 3.0;
					for (int i = elbow; i <= tip; i++) {
						float trunk = fork_column(fork_cells[0], fork_cells[1], fork_cells[i].y);
						fork_cells[i].x = trunk + side * max(spacing, (fork_cells[i].x - trunk) * side);
					}
				}
			}
		}
		fork_cells[2].x = fork_column(fork_cells[0], fork_cells[1], fork_cells[2].y);
		fork_cells[5].x = fork_column(fork_cells[0], fork_cells[1], fork_cells[5].y);
	}
	logical_position = VERTEX;
}

bool cutaway_keeps_pixel(vec2 pixel, float depth) {
	if (camera_cutaway.y <= 0.0 || depth * cell_scale >= camera_cutaway.y) return true;
	float screen_distance = abs(pixel.x - projection_center.x - camera_cutaway.x);
	float coverage = smoothstep(camera_cutaway.z, camera_cutaway.z + camera_cutaway.w, screen_distance);
	return coverage >= bayer2_threshold(pixel);
}

void fragment() {
	vec2 pixel = floor(logical_position) + vec2(0.5);
	vec2 slope = (pixel - snapped_projection_center) / focal_length;
	vec3 ray = vec3(forward + right * slope.x, -slope.y);
	vec2 nearest = vec2(NO_HIT, 0.0);
	int member = 0;
	vec2 fork_hit = vec2(-1.0);
	if (fork_active != 0) {
		fork_hit = fork_surface(floor(pixel));
	} else {
		int link_count = lod >= 4 ? 6 : 9;
		for (int link = 0; link < link_count; link++) {
			int knot = lod >= 4 ? link + link / 2 : LINKS[link];
			vec2 hit = stem_surface(ray, cage_knot(knot), cage_knot(knot + 1));
			if (hit.x < nearest.x) {
				nearest = hit;
				member = knot;
			}
		}
	}
	if (thorn_sample.x > 0.0) {
		if (nearest.x + 0.028 < thorn_sample.x || !cutaway_keeps_pixel(pixel, thorn_sample.x)) discard;
		vec3 paint = mix(rib_highlight.rgb, thorn.rgb, thorn_sample.y < 0.0 ? 0.5 : 1.0);
		COLOR = vec4(daylight_color(paint, haze_depth), abs(thorn_sample.y) * thorn.a);
	} else if (fork_hit.x >= 0.0 && cutaway_keeps_pixel(pixel, -dot(eye.xy, forward))) {
		float across = (fork_hit.x * 2.0 - 1.0) * 0.57;
		vec3 normal = normalize(vec3(-forward * sqrt(1.0 - across * across) + right * across, fork_hit.y));
		vec3 paint = skin_tone(dot(normal, sun_direction));
		COLOR = vec4(daylight_color(paint, haze_depth), 1.0);
	} else if (nearest.x < NO_HIT && cutaway_keeps_pixel(pixel, nearest.x)) {
		COLOR = vec4(stem_paint(floor(pixel), eye + ray * nearest.x, nearest.x, member, nearest.y), 1.0);
	} else {
		float shadow = ground_cast_shadow(ray);
		if (shadow <= 0.0) discard;
		COLOR = vec4(floor_shadow.rgb, floor_shadow.a * shadow);
	}
}
