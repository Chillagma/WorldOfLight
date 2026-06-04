shader_type spatial;
render_mode cull_back;

void fragment() {
	ALBEDO = vec3(1.0);
	ROUGHNESS = 0.0;
	METALLIC = 1.0;
}
