shader_type spatial;
render_mode cull_back;

void fragment() {
	ALBEDO = vec3(0.6);
	ROUGHNESS = 0.0;
	METALLIC = 1.0;
}
