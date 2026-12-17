shader_type spatial;
render_mode cull_disabled;

uniform float time = 0.0;

void fragment() {
	vec2 uv = UV * 2.0;

	// Swirling liquid pattern
	float angle = atan(uv.y, uv.x);
	float radius = length(uv);
	float swirl = angle + time * 2.0 + radius * 0.5;

	float pattern = sin(swirl * 4.0) * cos(radius * 3.0) * 0.5 + 0.5;

	vec3 liquid_color = vec3(1.0, 1.0, 1.0);
	vec3 liquid_emission = vec3(0.0, 0.0, 0.0);

	vec3 color = liquid_color + liquid_emission * pattern;

	ALBEDO = color * pattern;
	EMISSION = liquid_emission * pattern * 2.0;
	ROUGHNESS = 0.3;
	METALLIC = 0.1;
	ALPHA = 1.0;
}
