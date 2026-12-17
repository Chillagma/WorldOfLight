shader_type spatial;
render_mode world_vertex_coords;

uniform vec3 spiral_center = vec3(0.0, 0.0, 0.0);
uniform vec3 spiral_axis = vec3(1.0, 0.0, 0.0);

uniform float spiral_pitch = 42.0;
uniform float spiral_clear_radius = 4.0;
uniform float spiral_fade_width = 2.0;

uniform float spiral_phase = 0.0;
uniform float spiral_amount : hint_range(0.0, 1.0) = 0.0;

uniform vec3 spiral_albedo = vec3(0.6, 0.6, 0.6);
uniform float spiral_metallic = 1.0;
uniform float spiral_roughness = 0.0;


vec3 rotate_around_axis(vec3 v, vec3 axis, float angle) {
	axis = normalize(axis);

	float c = cos(angle);
	float s = sin(angle);

	return v * c
		+ cross(axis, v) * s
		+ axis * dot(axis, v) * (1.0 - c);
}


void vertex() {
	if (spiral_amount > 0.001) {
		vec3 axis = normalize(spiral_axis);

		vec3 to_vertex = VERTEX - spiral_center;

		// Separate the vertex into axial and radial components.
		vec3 parallel = axis * dot(to_vertex, axis);
		vec3 perpendicular = to_vertex - parallel;

		float radius = length(perpendicular);

		if (radius >= spiral_clear_radius && radius > 0.0001) {

			// Distance beyond the undistorted region.
			float spiral_distance = radius - spiral_clear_radius;

			// Smooth transition into the spiral.
			float fade_width = max(spiral_fade_width, 0.001);

			float fade_t = clamp(
				spiral_distance / fade_width,
				0.0,
				1.0
			);

			float fade = fade_t * fade_t * (3.0 - 2.0 * fade_t);

			// Derivative of the smooth fade.
			float fade_derivative = 0.0;

			if (fade_t > 0.0 && fade_t < 1.0) {
				fade_derivative =
					6.0 * fade_t * (1.0 - fade_t) / fade_width;
			}

			// Exact angular progression.
			// One complete revolution per spiral_pitch units.
			float angular_rate = 6.28318530718 / max(spiral_pitch, 0.001);

			float unscaled_angle =
				spiral_distance * angular_rate + spiral_phase;

			float angle = unscaled_angle * fade * spiral_amount;

			// Rate at which the angle changes with radius.
			float angle_derivative = (
				angular_rate * fade
				+ unscaled_angle * fade_derivative
			) * spiral_amount;

			// Rotate the radial position.
			vec3 rotated_perp = rotate_around_axis(
				perpendicular,
				axis,
				angle
			);

			VERTEX = spiral_center + parallel + rotated_perp;

			// Recalculate the normal to account for radial twisting.
			vec3 radial_dir = perpendicular / radius;
			vec3 tangent_dir = normalize(cross(axis, radial_dir));

			vec3 rotated_radial = rotate_around_axis(
				radial_dir,
				axis,
				angle
			);

			vec3 rotated_tangent = rotate_around_axis(
				tangent_dir,
				axis,
				angle
			);

			vec3 normal_parallel = axis * dot(NORMAL, axis);
			vec3 normal_perp = NORMAL - normal_parallel;

			float normal_radial = dot(normal_perp, radial_dir);
			float normal_tangent = dot(normal_perp, tangent_dir);

			float corrected_radial =
				normal_radial - radius * angle_derivative * normal_tangent;

			NORMAL = normalize(
				normal_parallel
				+ corrected_radial * rotated_radial
				+ normal_tangent * rotated_tangent
			);
		}
	}
}


void fragment() {
	ALBEDO = spiral_albedo;
	ALPHA = 1.0;
	METALLIC = spiral_metallic;
	ROUGHNESS = spiral_roughness;
}
