shader_type canvas_item;
render_mode unshaded;

#include "res://scripts/coordinate_frame_daylight.gdshaderinc"
#include "res://scripts/town_storefront_projection.gdshaderinc"
#include "res://scripts/semantic_bench_cage.gdshaderinc"

uniform vec3 eye;
uniform vec3 axis_scale = vec3(1.0);
uniform vec2 forward;
uniform vec2 right;
uniform vec2 projection_center;
uniform float focal_length;
uniform float haze_depth;
uniform vec4 wood : source_color;
uniform vec4 floor_shadow : source_color;
uniform float drop_shadow_strength;
uniform float ao_strength;
uniform float ridge_strength;
uniform float valley_strength;
uniform float cavity_width;
uniform vec2 cavity_fade;
varying vec2 logical_position;
varying flat vec4 upright_projection[7];
varying flat vec2 slat_widths;
varying flat vec2 leg_widths;

vec2 receiver_coordinates(vec3 point, int axis) {
	if (axis == 0) return point.yz;
	if (axis == 1) return point.xz;
	return point.xy;
}

vec3 receiver_point(vec2 point, int axis, float bound) {
	if (axis == 0) return vec3(bound, point);
	if (axis == 1) return vec3(point.x, bound, point.y);
	return vec3(point, bound);
}

float bench_edge_distance(vec2 pixel, vec3 a, vec3 b) {
	return town_projected_edge_distance(pixel, a * axis_scale, b * axis_scale, eye * axis_scale, forward, right, projection_center, focal_length);
}

vec3 bench_view_point(vec3 point) {
	vec3 relative = (point - eye) * axis_scale;
	return vec3(dot(relative.xy, right), -relative.z, dot(relative.xy, forward));
}

// The vertical edges share the same screen X at every height. Store the
// common corner, the far edge of each visible face, and the near depth.
vec4 project_upright(int member) {
	vec3 lower = BENCH_LOWER[member];
	vec3 upper = BENCH_UPPER[member];
	vec2 mid = (lower.xy + upper.xy) * 0.5;
	vec2 near_corner = mix(lower.xy, upper.xy, step(mid, eye.xy));
	vec2 far_corner = lower.xy + upper.xy - near_corner;
	vec3 corner = bench_view_point(vec3(near_corner, 0.0));
	vec3 front = bench_view_point(vec3(far_corner.x, near_corner.y, 0.0));
	vec3 side = bench_view_point(vec3(near_corner.x, far_corner.y, 0.0));
	if (eye.y >= lower.y && eye.y <= upper.y) front = corner;
	if (eye.x >= lower.x && eye.x <= upper.x) side = corner;
	vec3 depths = vec3(corner.z, front.z, side.z);
	vec3 columns = projection_center.x + vec3(corner.x, front.x, side.x) * focal_length / max(depths, vec3(0.005));
	return vec4(columns, min(min(depths.x, depths.y), depths.z));
}

vec2 choose_upright_widths(int member, float depth) {
	// Pick widths once from depth and heading. A sideways camera move can
	// slide the projected columns without changing this face budget.
	vec2 spans = abs(right) * (BENCH_UPPER[member].xy - BENCH_LOWER[member].xy) * axis_scale.xy * focal_length / max(depth, 0.005);
	vec2 dominant = spans.x >= spans.y ? vec2(1.0, 0.0) : vec2(0.0, 1.0);
	if (depth >= 3.25) return dominant;
	// Leave room for the gaps as the seat turns edge-on. The thinner side
	// reads as a full column until the whole slat drops to one column.
	bool two_faces = spans.x >= 0.48 && spans.y >= 0.20;
	if (depth >= 1.80) return two_faces ? vec2(1.0) : dominant;
	vec2 close_widths = max(vec2(1.0), floor(spans + vec2(0.5)));
	return two_faces ? close_widths : close_widths * dominant;
}

void vertex() {
	logical_position = VERTEX;
	for (int slot = 0; slot < 7; slot++) {
		upright_projection[slot] = project_upright(BENCH_UPRIGHT_MEMBER[slot]);
	}
	vec3 slat_center = (BENCH_LOWER[BENCH_CENTER_BACK_SLAT] + BENCH_UPPER[BENCH_CENTER_BACK_SLAT]) * 0.5;
	float back_depth = bench_view_point(slat_center).z;
	slat_widths = choose_upright_widths(BENCH_CENTER_BACK_SLAT, back_depth);
	leg_widths = choose_upright_widths(BENCH_LEFT_FRONT_LEG, bench_view_point(vec3(0.0)).z);
}

bool bench_project_segment(vec3 first, vec3 last, out vec2 start, out vec2 end) {
	vec3 a = bench_view_point(first);
	vec3 b = bench_view_point(last);
	const float near_depth = 0.005;
	if (max(a.z, b.z) < near_depth) return false;
	if (a.z < near_depth) a = mix(a, b, (near_depth - a.z) / (b.z - a.z));
	if (b.z < near_depth) b = mix(b, a, (near_depth - b.z) / (a.z - b.z));
	start = projection_center + a.xy * focal_length / a.z;
	end = projection_center + b.xy * focal_length / b.z;
	return true;
}

int bench_major_axis(vec2 span) {
	return abs(span.x) >= abs(span.y) ? 0 : 1;
}

vec3 bench_screen_ray(vec2 pixel) {
	vec2 screen = (pixel - projection_center) / focal_length;
	return vec3(forward + screen.x * right, -screen.y) / axis_scale;
}

bool sample_face_band(float pixel, float edge, vec2 spans, vec2 widths, out float sample_pos) {
	if (abs(spans.x) < 0.0001) widths = vec2(0.0, widths.x + widths.y);
	if (abs(spans.y) < 0.0001) widths = vec2(widths.x + widths.y, 0.0);
	if (min(widths.x, widths.y) > 0.0) {
		// Both faces meet at the same snapped pixel boundary. Each owns
		// its chosen width regardless of the projected subpixel phase.
		float corner = floor(edge + 0.5);
		vec2 along = (pixel - corner) * sign(spans);
		if (along.x > 0.0 && along.x < widths.x) sample_pos = edge + spans.x * along.x / widths.x;
		else if (along.y > 0.0 && along.y < widths.y) sample_pos = edge + spans.y * along.y / widths.y;
		else return false;
	} else {
		float width = widths.x + widths.y;
		float span = widths.x > 0.0 ? spans.x : spans.y;
		float start = floor(edge + span * 0.5 - width * 0.5 + 0.5);
		float along = (pixel - start) / width;
		if (along <= 0.0 || along >= 1.0) return false;
		sample_pos = edge + span * along;
	}
	return true;
}

vec2 upright_hit(vec2 pixel, int member, vec2 exact, inout vec3 sample_ray) {
	vec4 projection = upright_projection[BENCH_UPRIGHT_SLOT[member]];
	vec3 lower = BENCH_LOWER[member];
	vec3 upper = BENCH_UPPER[member];
	vec2 spans = projection.yz - projection.xx;
	if (projection.w < 0.005 || max(abs(spans.x), abs(spans.y)) < 0.0001) {
		return exact;
	}
	float sample_x;
	vec2 widths = member >= BENCH_FIRST_BACK_SLAT ? slat_widths : leg_widths;
	if (!sample_face_band(pixel.x, projection.x, spans, widths, sample_x)) return vec2(-1.0);
	// Recover the real face and depth for paint and occlusion at this row.
	sample_ray = bench_screen_ray(vec2(sample_x, pixel.y));
	return town_wood_box_surface(eye, sample_ray, lower, upper);
}

bool beam_edge(vec3 edge, vec3 upper, int run, out vec2 start, out vec2 end) {
	vec3 last = town_with_axis_component(edge, run, town_axis_component(upper, run));
	return bench_project_segment(edge, last, start, end);
}

bool beam_slice(vec2 start, vec2 end, int major, float position, out float minor_position) {
	float span = town_axis_component(end, major) - town_axis_component(start, major);
	if (abs(span) < 0.0001) return false;
	float fraction = (position - town_axis_component(start, major)) / span;
	minor_position = mix(town_axis_component(start, 1 - major), town_axis_component(end, 1 - major), fraction);
	return fraction >= 0.0 && fraction <= 1.0;
}

vec2 choose_beam_widths(vec3 size, float cap_z, int run, bool cap_visible, bool side_visible) {
	int across = 1 - run;
	float depth = max(bench_view_point(vec3(0.0)).z, 0.005);
	float rise = (cap_z - eye.z) / depth;
	vec2 axis = vec2(town_axis_component(right, run), rise * -town_axis_component(forward, run));
	vec2 transverse = vec2(town_axis_component(right, across), rise * -town_axis_component(forward, across));
	float scale = focal_length / (depth * max(max(abs(axis.x), abs(axis.y)), 0.0001));
	vec2 spans = vec2(abs(axis.x * transverse.y - axis.y * transverse.x) * town_axis_component(size, across),
		abs(axis.x) * size.z) * scale * vec2(float(cap_visible), float(side_visible));
	vec2 dominant = spans.x >= spans.y ? vec2(1.0, 0.0) : vec2(0.0, 1.0);
	if (depth >= 3.25 && spans.x + spans.y < 1.65) return dominant;
	vec2 widths = max(vec2(1.0), floor(spans + vec2(0.5)));
	return spans.x >= 0.045 && spans.y >= 0.20 ? widths : widths * dominant;
}

vec2 beam_hit(vec2 pixel, int member, vec2 exact, inout vec3 sample_ray) {
	vec3 lower = BENCH_LOWER[member];
	vec3 upper = BENCH_UPPER[member];
	bool seat = member == BENCH_SEAT;
	// The seat is a broad plane with a perspective taper. Keep its real
	// footprint and depth. Only the thin fascia uses a fixed pixel band.
	if (seat && abs(exact.y) == 3.0) return exact;
	int run = BENCH_RUN_AXIS[member];
	// Across a timber's end, treat its end face as the visible side.
	if (abs(town_axis_component(right, run)) < 0.28) run = 1 - run;
	int across = 1 - run;
	float bench_depth = bench_view_point(vec3(0.0)).z;
	if (bench_depth < 0.28) return exact;
	bool cap_above = eye.z > (lower.z + upper.z) * 0.5;
	bool near_high = town_axis_component(eye, across) > (town_axis_component(lower, across) + town_axis_component(upper, across)) * 0.5;
	bool cap_visible = eye.z > upper.z || eye.z < lower.z;
	bool side_visible = town_axis_component(eye, across) > town_axis_component(upper, across) || town_axis_component(eye, across) < town_axis_component(lower, across);
	vec3 corner = lower;
	corner = town_with_axis_component(corner, across, near_high ? town_axis_component(upper, across) : town_axis_component(lower, across));
	corner.z = cap_above ? upper.z : lower.z;
	vec2 start;
	vec2 end;
	if (!beam_edge(corner, upper, run, start, end)) return exact;
	int major = bench_major_axis(end - start);
	int minor = 1 - major;
	float join;
	if (!beam_slice(start, end, major, town_axis_component(pixel, major), join)) return exact;
	vec3 cap_edge = corner;
	cap_edge = town_with_axis_component(cap_edge, across, near_high ? town_axis_component(lower, across) : town_axis_component(upper, across));
	vec3 side_edge = corner;
	side_edge.z = cap_above ? lower.z : upper.z;
	vec2 spans = vec2(0.0);
	float edge;
	if (cap_visible && !seat) {
		if (!beam_edge(cap_edge, upper, run, start, end)) return exact;
		if (!beam_slice(start, end, major, town_axis_component(pixel, major), edge)) return exact;
		spans.x = edge - join;
	}
	if (side_visible) {
		if (!beam_edge(side_edge, upper, run, start, end)) return exact;
		if (!beam_slice(start, end, major, town_axis_component(pixel, major), edge)) return exact;
		spans.y = edge - join;
	}
	if (max(abs(spans.x), abs(spans.y)) < 0.0001) return exact;
	// At the end of the run an actual facing end cap keeps its depth and
	// outline. Along the run, both visible planes use the same pixel bands.
	bool has_end = exact.x >= 0.005 && abs(exact.y) == float(run + 1);
	float sample_minor;
	vec2 widths = choose_beam_widths((upper - lower) * axis_scale, corner.z, run, cap_visible && !seat, side_visible);
	if (seat) {
		// Anchor the fascia below the actual seat edge so rounding its
		// thickness cannot lift or widen the top plane.
		float across_band = (town_axis_component(pixel, minor) - floor(join + 0.5)) * sign(spans.y);
		if (across_band <= 0.0 || across_band >= widths.y) return has_end ? exact : vec2(-1.0);
		sample_minor = join + spans.y * across_band / widths.y;
	} else if (!sample_face_band(town_axis_component(pixel, minor), join, spans, widths, sample_minor)) {
		return has_end ? exact : vec2(-1.0);
	}
	vec2 sample_pixel = pixel;
	if (minor == 0) sample_pixel.x = sample_minor;
	else sample_pixel.y = sample_minor;
	vec3 beam_ray = bench_screen_ray(sample_pixel);
	vec2 hit = town_wood_box_surface(eye, beam_ray, lower, upper);
	if (has_end && (hit.x < 0.005 || exact.x < hit.x)) return exact;
	if (seat && abs(hit.y) == 3.0) return exact;
	sample_ray = beam_ray;
	return hit;
}

bool covers_physical_joint(int member, vec3 point, float depth) {
	int joins = BENCH_JOINS[member];
	float reach = min(1.45 * depth / focal_length, 0.041);
	for (int i = 0; i < 16; i++) {
		if ((joins & (1 << i)) == 0) continue;
		vec3 clearance = max(max(BENCH_LOWER[i] - point, point - BENCH_UPPER[i]), vec3(0.0)) * axis_scale;
		if (dot(clearance, clearance) <= reach * reach) return true;
	}
	return false;
}

float rail_top_detail(vec3 point, vec3 lower, vec3 upper) {
	vec2 near_lip;
	vec2 far_lip;
	if (!bench_project_segment(vec3(point.x, lower.y, upper.z), vec3(point.x, upper.y, upper.z), near_lip, far_lip)) return 0.0;
	// Measure the narrow top across its run, in logical pixels.
	float width = bench_edge_distance(far_lip, vec3(lower.x, lower.y, upper.z), vec3(upper.x, lower.y, upper.z));
	return smoothstep(0.90, 1.75, width);
}

bool lower_rail_ridge_covered(vec2 pixel, float edge_y, float edge_z) {
	for (int slat = BENCH_FIRST_BACK_SLAT; slat < 16; slat++) {
		vec2 start;
		vec2 end;
		if (!bench_project_segment(vec3(BENCH_LOWER[slat].x, edge_y, edge_z),
				vec3(BENCH_UPPER[slat].x, edge_y, edge_z), start, end)) continue;
		int major = bench_major_axis(end - start);
		if (town_axis_component(pixel, major) >= min(town_axis_component(start, major), town_axis_component(end, major)) - 0.5 &&
				town_axis_component(pixel, major) <= max(town_axis_component(start, major), town_axis_component(end, major)) + 0.5) return true;
	}
	return false;
}

vec2 joinery(vec2 pixel, vec3 point, int member, int axis, float face, float pixel_world) {
	ivec2 range = BENCH_FACE_MARKS[member * 6 + axis * 2 + int(face > 0.0)];
	vec2 local = receiver_coordinates(point, axis);
	vec2 result = vec2(0.0);
	for (int i = range.x; i < range.x + range.y; i++) {
		vec4 segment = BENCH_MARK_SEGMENT[i];
		vec2 profile = BENCH_MARK_PROFILE[i];
		vec2 span = segment.zw - segment.xy;
		float along = dot(local - segment.xy, span) / dot(span, span);
		float distance_world = distance(local, segment.xy + span * clamp(along, 0.0, 1.0));
		float width = abs(profile.x);
		float soft = 1.0 - smoothstep(0.0, width, distance_world);
		result.x = max(result.x, soft * profile.y);
		if (profile.x > 0.0 && along >= 0.0 && along <= 1.0) {
			vec3 a = receiver_point(segment.xy, axis, town_axis_component(point, axis));
			vec3 b = receiver_point(segment.zw, axis, town_axis_component(point, axis));
			float edge = bench_edge_distance(pixel, a, b);
			// At oblique angles the line can appear near more than one joint.
			// Keep it local to the receiving face in world space as well.
			if (distance_world < max(width, pixel_world * 1.5) && edge < cavity_width) {
				result.y = max(result.y, clamp(profile.y * 4.0, 0.35, 1.0));
			}
		}
	}
	return result;
}

float downward_gradient(float height, float caster_bottom, float reach) {
	float below = caster_bottom - height;
	if (below < 0.0) return 0.0;
	return 1.0 - smoothstep(0.0, reach, below);
}

float form_shadow(vec3 point, int member, int axis, float face) {
	// Each gradient belongs to the face directly beneath a timber.
	if (axis == 2) return 0.0;
	if (axis == 1 && (member == BENCH_FRONT_APRON || member == BENCH_REAR_APRON)) {
		return 0.28 * downward_gradient(point.z, BENCH_LOWER[BENCH_SEAT].z, 0.034);
	}
	if (member == BENCH_LEFT_FRONT_LEG || member == BENCH_RIGHT_FRONT_LEG) {
		int arm = member == BENCH_LEFT_FRONT_LEG ? BENCH_LEFT_ARM : BENCH_RIGHT_ARM;
		return 0.24 * downward_gradient(point.z, BENCH_LOWER[arm].z, 0.047);
	}
	if (member == BENCH_LEFT_BACK_POST || member == BENCH_RIGHT_BACK_POST) {
		bool left = member == BENCH_LEFT_BACK_POST;
		if (face == -2.0) {
			int arm = left ? BENCH_LEFT_ARM : BENCH_RIGHT_ARM;
			return 0.24 * downward_gradient(point.z, BENCH_LOWER[arm].z, 0.047);
		}
		if (face == (left ? 1.0 : -1.0)) {
			vec3 lower = BENCH_LOWER[BENCH_UPPER_RAIL];
			vec3 upper = BENCH_UPPER[BENCH_UPPER_RAIL];
			float outside_joint = max(max(lower.y - point.y, point.y - upper.y), 0.0);
			return 0.32 * (1.0 - smoothstep(0.0, 0.016, outside_joint))
				* downward_gradient(point.z, lower.z, 0.040);
		}
	}
	if (member == BENCH_UPPER_RAIL && axis == 1) {
		float end_distance = min(point.x - BENCH_LOWER[member].x, BENCH_UPPER[member].x - point.x);
		float lower_edge = 1.0 - smoothstep(BENCH_LOWER[member].z, BENCH_UPPER[member].z, point.z);
		return 0.20 * (1.0 - smoothstep(0.0, 0.027, end_distance)) * lower_edge;
	}
	if (member >= BENCH_FIRST_BACK_SLAT) {
		return 0.23 * downward_gradient(point.z, BENCH_LOWER[BENCH_UPPER_RAIL].z, 0.041);
	}
	return 0.0;
}

float exposed_ridge(vec2 pixel, vec3 point, int member, int axis, float pixel_world, float rail_detail) {
	if (axis == 2) return 0.0;
	vec3 lower = BENCH_LOWER[member];
	vec3 upper = BENCH_UPPER[member];
	int across = 1 - axis;
	vec3 a = point;
	vec3 b = point;
	a = town_with_axis_component(a, across, town_axis_component(lower, across));
	b = town_with_axis_component(b, across, town_axis_component(upper, across));
	a.z = upper.z;
	b.z = upper.z;
	float cap = float(bench_edge_distance(pixel, a, b) < cavity_width);
	cap *= smoothstep(0.65, 2.0, (upper.z - lower.z) / pixel_world);
	// The arms cover the top of the front legs. The lower back rail's
	// bright lip also ends at each of the three slat sockets.
	bool under_arm = member == BENCH_LEFT_FRONT_LEG || member == BENCH_RIGHT_FRONT_LEG;
	if (under_arm) cap = 0.0;
	if (member == BENCH_LOWER_RAIL || member == BENCH_UPPER_RAIL) {
		cap *= rail_detail;
		if (cap > 0.0 && member == BENCH_LOWER_RAIL && axis == 1 &&
				lower_rail_ridge_covered(pixel, point.y, upper.z)) cap = 0.0;
	}
	// The leading vertical edge of posts and slats is owned by one face.
	// As the camera rounds a corner, transfer the stroke to the wider face.
	vec3 size = (upper - lower) * axis_scale;
	float upright = smoothstep(1.4, 2.8, size.z / max(size.x, size.y));
	if (upright <= 0.0) return cap;
	vec2 relative_eye = (eye.xy - (lower.xy + upper.xy) * 0.5) * axis_scale.xy;
	float edge_coord = town_axis_component(relative_eye, across) < 0.0 ? town_axis_component(lower, across) : town_axis_component(upper, across);
	float span = abs(town_axis_component(relative_eye, axis)) * town_axis_component(size, across);
	float adjacent = abs(town_axis_component(relative_eye, across)) * town_axis_component(size, axis);
	float ownership = smoothstep(0.46, 0.54, span / max(span + adjacent, 0.00001));
	a = point;
	b = point;
	a = town_with_axis_component(a, across, edge_coord);
	b = town_with_axis_component(b, across, edge_coord);
	a.z = lower.z;
	b.z = upper.z;
	float side = float(bench_edge_distance(pixel, a, b) < cavity_width);
	side *= ownership * upright * smoothstep(0.8, 2.4, town_axis_component(size, across) / pixel_world);
	if (under_arm) side *= smoothstep(1.2, 2.2, (upper.z - point.z) / pixel_world);
	return max(cap, side * 0.82);
}

float floor_contact(vec3 ray) {
	if (ray.z >= -0.0001) return 0.0;
	float depth = -eye.z / ray.z;
	if (depth < 0.005) return 0.0;
	vec2 point = eye.xy + ray.xy * depth;
	vec2 clearance = max(abs(point) - vec2(0.228, 0.067), vec2(0.0));
	float shade = 0.45 * (1.0 - smoothstep(0.0, 0.042, length(clearance)));
	vec2 foot = abs(abs(point) - vec2(0.2375, 0.0625));
	float local_shade = 1.0 - smoothstep(0.010, 0.035, length(foot));
	return max(shade, local_shade);
}

void fragment() {
	vec2 pixel = floor(logical_position) + vec2(0.5);
	vec3 ray = bench_screen_ray(pixel);
	vec3 surface_ray = ray;
	float depth = 1e10;
	float face = 0.0;
	int member = -1;
	vec2 physical_hit = vec2(1e10, 0.0);
	int physical_member = -1;
	for (int i = 0; i < 16; i++) {
		vec2 exact = town_wood_box_surface(eye, ray, BENCH_LOWER[i], BENCH_UPPER[i]);
		if (exact.x >= 0.005 && exact.x < physical_hit.x) {
			physical_hit = exact;
			physical_member = i;
		}
		vec3 sample_ray = ray;
		vec2 hit;
		if (BENCH_UPRIGHT_SLOT[i] >= 0) hit = upright_hit(pixel, i, exact, sample_ray);
		else hit = beam_hit(pixel, i, exact, sample_ray);
		if (hit.x >= 0.005 && hit.x < depth) {
			depth = hit.x;
			face = hit.y;
			member = i;
			surface_ray = sample_ray;
		}
	}
	// A band may move a hit across the ray for another piece. Keep the
	// actual seat top in front where the pixel-center ray sees it. At
	// timber joints, retain the real bridge if both bands skipped it.
	bool visible_seat_top = physical_member == BENCH_SEAT && physical_hit.y == 3.0;
	bool open_joint = member < 0 && physical_member >= 0
		&& covers_physical_joint(physical_member, eye + ray * physical_hit.x, physical_hit.x);
	if (visible_seat_top || open_joint) {
		member = physical_member;
		depth = physical_hit.x;
		face = physical_hit.y;
		surface_ray = ray;
	}
	vec4 paint;
	if (member < 0) {
		float shade = floor_contact(ray);
		if (shade <= 0.0) discard;
		paint = vec4(floor_shadow.rgb, floor_shadow.a * shade);
	} else {
		vec3 point = eye + surface_ray * depth;
		bool back_rail = member == BENCH_LOWER_RAIL || member == BENCH_UPPER_RAIL;
		int axis = int(abs(face)) - 1;
		float pixel_world = depth / focal_length;
		float tone = axis == 2 ? (face > 0.0 ? 1.40 : 0.72) : town_post_face_tone(axis == 0, face < 0.0);
		float shade = drop_shadow_strength * form_shadow(point, member, axis, face);
		float detail = 1.0 - smoothstep(cavity_fade.x, cavity_fade.y, depth);
		if (detail > 0.0) {
			float rail_detail = back_rail ? rail_top_detail(point, BENCH_LOWER[member], BENCH_UPPER[member]) : 1.0;
			vec2 joins = joinery(pixel, point, member, axis, face, pixel_world);
			// The baked seat is darkest just ahead of the lower rail.
			if (member == BENCH_SEAT && face == 3.0) {
				float rear_band = smoothstep(-0.075, 0.0425, point.y)
					* (1.0 - 0.58 * smoothstep(0.0425, 0.065, point.y));
				joins.x = max(joins.x, rear_band * 0.14);
			}
			float ridge = exposed_ridge(pixel, point, member, axis, pixel_world, rail_detail);
			// Soft and sharp crevice paint share the same close-range fade.
			ridge *= 1.0 - clamp(max(joins.x * 2.8, joins.y), 0.0, 1.0);
			tone *= 1.0 + detail * ridge_strength * ridge;
			float crevice = max(ao_strength * joins.x, valley_strength * joins.y);
			shade = max(shade, detail * crevice);
		}
		tone *= 1.0 - min(shade, 0.9);
		paint = vec4(daylight_color(town_weathered_wood(wood.rgb) * tone, haze_depth), 1.0);
	}
	COLOR = paint;
}
