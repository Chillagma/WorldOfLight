shader_type canvas_item;

uniform sampler2D SCREEN_TEXTURE : hint_screen_texture, filter_linear_mipmap;

void fragment() {
	vec2 uv = SCREEN_UV - 0.5;
	float angle = atan(uv.y, uv.x);
	float radius = length(uv);

	float segments = 2.0;
	float slice = 3.14159 * 2.0 / segments;
	float a = mod(angle, slice * 2.0);
	if (a > slice) {
		a = slice * 2.0 - a;
	}

	vec2 sample_uv = 0.5 + radius * vec2(cos(a), sin(a));
	sample_uv = clamp(sample_uv, 0.001, 0.999);
	COLOR = texture(SCREEN_TEXTURE, sample_uv);
	COLOR.a = 1.0;
}
