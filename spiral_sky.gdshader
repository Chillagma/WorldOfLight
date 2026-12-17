shader_type sky;

uniform vec3 sky_spiral_axis = vec3(0.0, 1.0, 0.0);
uniform int kaleidoscope_segments = 2;
uniform vec3 sky_color = vec3(1.0, 1.0, 1.0);

uniform float pattern_strength = 1.0;

// Different shades of cyan.
const vec3 deep_cyan = vec3(0.0, 0.10, 0.15);
const vec3 dark_cyan = vec3(0.0, 0.28, 0.36);
const vec3 medium_cyan = vec3(0.0, 0.55, 0.65);
const vec3 bright_cyan = vec3(0.05, 0.82, 0.90);
const vec3 ice_cyan = vec3(0.55, 0.96, 1.0);


vec3 generate_kaleidoscope(float x, float y) {

	// Interlocking geometric petals.
	float petals = cos(
		(x - 0.5) * TAU * 2.0
		+ sin(y * PI * 8.0) * 1.5
	);

	// Repeating concentric geometric structures.
	float rings = cos(
		y * TAU * 6.0
		+ cos(x * TAU * 4.0) * 1.5
	);

	// Fine intersecting patterns.
	float lattice =
		sin(x * TAU * 4.0)
		* sin(y * TAU * 8.0);

	// Combine the geometric structures.
	float pattern =
		petals * 0.4
		+ rings * 0.4
		+ lattice * 0.2;

	// Cyan color distribution.
	float band = 0.5 + 0.5 * cos(pattern * 5.0);

	vec3 color = mix(
		deep_cyan,
		dark_cyan,
		smoothstep(-0.6, 0.1, pattern)
	);

	color = mix(
		color,
		medium_cyan,
		smoothstep(0.0, 0.7, band)
	);

	color = mix(
		color,
		bright_cyan,
		smoothstep(0.7, 0.95, band)
	);

	// Bright crystalline highlights.
	float highlights = smoothstep(
		0.88,
		0.98,
		rings
	);

	color = mix(
		color,
		ice_cyan,
		highlights * 0.8
	);

	return color;
}


void sky() {

	vec3 direction = normalize(EYEDIR);
	vec3 axis = normalize(sky_spiral_axis);

	vec3 reference = abs(axis.y) < 0.99
		? vec3(0.0, 1.0, 0.0)
		: vec3(1.0, 0.0, 0.0);

	vec3 basis_u = normalize(cross(reference, axis));
	vec3 basis_v = normalize(cross(axis, basis_u));

	// Spherical coordinates.
	float polar = acos(
		clamp(dot(direction, axis), -1.0, 1.0)
	);

	float azimuth = atan(
		dot(direction, basis_v),
		dot(direction, basis_u)
	);

	// No TIME, no phase, no rotation.
	// The kaleidoscope remains stationary.

	float segment_count = float(
		max(kaleidoscope_segments, 2)
	);

	float segment_width = TAU / segment_count;

	float wrapped = mod(azimuth + PI, TAU);

	float segment_index = floor(
		wrapped / segment_width
	);

	float local_angle = mod(
		wrapped,
		segment_width
	);

	// Mirror alternating sections.
	if (mod(segment_index, 2.0) > 0.5) {
		local_angle = segment_width - local_angle;
	}

	float x = local_angle / segment_width;
	float y = polar / PI;

	// Make the pattern converge naturally at the poles.
	x = mix(
		0.5,
		x,
		sin(polar)
	);

	// Generate the final cyan kaleidoscope.
	COLOR = generate_kaleidoscope(x, y) * sky_color;
}
