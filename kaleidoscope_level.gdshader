
shader_type spatial;
render_mode cull_disabled;
render_mode blend_mix;

uniform vec2 kaleidoscope_center = vec2(0.5, 0.5);
uniform float kaleidoscope_amount : hint_range(0.0, 1.0) = 1.0;
uniform float kaleidoscope_rotation = 0.0;
uniform float kaleidoscope_speed = 1.0;
uniform float kaleidoscope_offset = 0.0;
uniform float kaleidoscope_sectors = 6.0;
uniform float kaleidoscope_azimuth_fill = 1.0;
uniform float kaleidoscope_azimuth_min = 0.0;
uniform float kaleidoscope_azimuth_fold = 1.0;
uniform float kaleidoscope_radius = 1.0;
uniform vec2 kaleidoscope_uv_scale = vec2(1.0, 1.0);

uniform vec3 kaleidoscope_rgb_offset = vec3(-1.0472, 0.0, 1.0472);
uniform vec3 kaleidoscope_floor_rgb_offset = vec3(0.0, 2.0944, 4.18879);

uniform vec3 kaleidoscope_albedo = vec3(1.0, 1.0, 1.0);
uniform vec3 kaleidoscope_outline_color = vec3(0.0, 0.0, 0.0);
uniform float kaleidoscope_outline_width = 0.18;
uniform float kaleidoscope_metallic = 1.0;
uniform float kaleidoscope_roughness = 0.0;

uniform vec3 spiral_center = vec3(0.0, 0.0, 0.0);
uniform vec3 spiral_axis = vec3(1.0, 1.0, 0.0);
uniform float spiral_strength = 1.0;
uniform float spiral_clear_radius = 0.0;
uniform float spiral_phase = 0.0;
uniform float spiral_amount : hint_range(0.0, 1.0) = 0.0;

// Kaleidoscope vertex reflection
uniform vec3 kaleido_center = vec3(0.0, 0.0, 0.0);
uniform float kaleido_copy_index = 0.0;
uniform float kaleido_clear_radius = 1.0;
uniform bool kaleido_active = false;


void vertex() {
	if (spiral_amount > 0.001) {
		vec3 to_vertex = VERTEX - spiral_center;

		float angle = atan(spiral_center.z, spiral_center.x)
			+ kaleidoscope_offset
			+ spiral_center.z * spiral_strength;

		float c = cos(angle);
		float s = sin(angle);

		float x = to_vertex.x * c - to_vertex.y * s;
		float y = to_vertex.x * s + to_vertex.y * c;

		VERTEX = spiral_center + vec3(x, y, to_vertex.z);
	}

	if (kaleido_active) {
		vec3 relative = VERTEX - kaleido_center;
		float radius = max(length(relative.xz), kaleido_clear_radius);
		float angle = atan(relative.z, relative.x);

		float slice = PI / 3.0;

		float sector_angle = mod(angle, slice);
		if (sector_angle < 0.0) {
			sector_angle += slice;
		}

		float target_angle;
		if (mod(kaleido_copy_index, 2.0) > 0.5) {
			target_angle = kaleido_copy_index * slice + (slice - sector_angle);
		} else {
			target_angle = kaleido_copy_index * slice + sector_angle;
		}

		VERTEX = kaleido_center + vec3(
			cos(target_angle) * radius,
			relative.y,
			sin(target_angle) * radius
		);
	}
}


// Generate the colour pattern from the reflected UV.
float fold_channel(vec2 uv, float angle_offset) {
	float r = length(uv);

	if (r < 0.001) {
		return 0.5;
	}

	float angle = atan(uv.y, uv.x);
	angle += angle_offset;

	float slice = PI * 2.0 / max(kaleidoscope_sectors, 2.0);

	float x = mod(angle / slice + 0.5, 1.0);

	float folded_az =
		(abs(x - 0.5) * 2.0 - 0.5) * slice;

	float fill =
		4.0 * x * (1.0 - x) * kaleidoscope_azimuth_fill;

	float local_amount = clamp(
		kaleidoscope_amount
		* fill
		* kaleidoscope_azimuth_fold,
		0.0,
		1.0
	);

	float lerp_az = mix(angle, folded_az, local_amount);

	return (lerp_az + PI) / (PI * 2.0);
}


void fragment() {

	vec2 uv = (UV * kaleidoscope_uv_scale)
		- kaleidoscope_center;

	float radius = length(uv);

	vec3 color = kaleidoscope_albedo;

	if (radius <= kaleidoscope_radius && radius > 0.001) {

		// --------------------------------
		// UNIFORM ROTATION
		// --------------------------------

		float time_rot =
			atan(kaleidoscope_center.y, kaleidoscope_center.x)
			+ kaleidoscope_offset
			+ kaleidoscope_rotation;


		// --------------------------------
		// ANGULAR POSITION
		// --------------------------------

		float angle = atan(uv.y, uv.x) + time_rot;

		float full_circle = PI * 2.0;

		angle = mod(angle, full_circle);


		// --------------------------------
		// SIX SECTIONS / THREE PAIRS
		// --------------------------------

		// Ensure the sector count is even.
		float sector_count = max(
			2.0,
			floor(kaleidoscope_sectors / 2.0) * 2.0
		);

		float sector_angle = full_circle / sector_count;

		// Find the current section.
		float sector_index = floor(angle / sector_angle);

		// Position inside the current section.
		float local_angle = mod(angle, sector_angle);


		// --------------------------------
		// MIRROR EVERY SECOND SECTION
		// --------------------------------

		// Even sections use the original direction.
		// Odd sections reverse the direction.
		// This makes adjacent sections reflections.

		if (mod(sector_index, 2.0) >= 1.0) {
			local_angle = sector_angle - local_angle;
		}


		// --------------------------------
		// CREATE REFLECTED UV
		// --------------------------------

		// All six sections now map into
		// the same 60-degree source region.

		vec2 reflected_uv = vec2(
			cos(local_angle),
			sin(local_angle)
		) * radius;


		// --------------------------------
		// FLOOR / WALL COLOUR
		// --------------------------------

		bool is_floor = abs(NORMAL.y) > 0.5;

		vec3 rgb_offset = is_floor
			? kaleidoscope_floor_rgb_offset
			: kaleidoscope_rgb_offset;


		// --------------------------------
		// RGB PATTERN
		// --------------------------------

		vec3 tex_color = vec3(
			fold_channel(reflected_uv, rgb_offset.r),
			fold_channel(reflected_uv, rgb_offset.g),
			fold_channel(reflected_uv, rgb_offset.b)
		);

		color = tex_color * kaleidoscope_albedo;


		// --------------------------------
		// SECTION OUTLINES
		// --------------------------------

		float dist_to_boundary = min(
			local_angle,
			sector_angle - local_angle
		);

		float outline = smoothstep(
			0.0,
			kaleidoscope_outline_width,
			dist_to_boundary
		);

		color = mix(
			kaleidoscope_outline_color,
			color,
			outline
		);

		ALBEDO = color;
		ALPHA = 1.0;

	} else {

		ALBEDO = color;
		ALPHA = 1.0;
	}

	METALLIC = 0.0;
	ROUGHNESS = 1.8;
}
