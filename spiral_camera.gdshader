shader_type canvas_item;

uniform sampler2D SCREEN_TEXTURE : hint_screen_texture, filter_linear_mipmap;
uniform float cam_angle = 0.0;

void fragment() {
	vec2 uv = SCREEN_UV - 0.5;
	float angle = atan(uv.y, uv.x);
	float radius = length(uv);

	float main_ring;
	float main_ring_idx;
	float sub_bands = 3.0;

	if (radius < 0.33) {
		main_ring = radius / 0.33;
		main_ring_idx = 0.0;
	} else if (radius < 0.66) {
		main_ring = (radius - 0.33) / 0.33;
		main_ring_idx = 1.0;
	} else {
		main_ring = (radius - 0.66) / 0.34;
		main_ring_idx = 2.0;
	}

	float sub_idx = 0.0;
	if (main_ring_idx > 0.0) {
		sub_idx = floor(main_ring * sub_bands);
	}
	float ring_idx = main_ring_idx * sub_bands + sub_idx;

	float direction = 1.0;
	if (ring_idx > 0.0 && mod(ring_idx, 2.0) < 0.5) {
		direction = -1.0;
	}
	float rotation = ring_idx * 0.15 + cam_angle * 0.3 * direction * step(1.0, ring_idx);

	float new_angle = angle + rotation;
	vec2 sample_uv = 0.5 + radius * vec2(cos(new_angle), sin(new_angle));
	sample_uv = clamp(sample_uv, 0.001, 0.999);
	COLOR = texture(SCREEN_TEXTURE, sample_uv);

	float sub_ring = fract(main_ring * sub_bands);
	float sub_edge = smoothstep(0.0, 0.03, sub_ring) * (1.0 - smoothstep(0.85, 1.0, sub_ring));
	float main_edge = smoothstep(0.0, 0.02, main_ring) * (1.0 - smoothstep(0.85, 1.0, main_ring));
	float edge = main_edge;
	if (main_ring_idx > 0.0) {
		edge = min(edge, sub_edge);
	}
	COLOR = mix(vec4(0.0, 0.0, 0.0, 1.0), COLOR, edge);
	COLOR.a = 1.0;
}
