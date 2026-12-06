shader_type spatial;
render_mode world_vertex_coords, cull_back;

uniform vec2 spiral_center = vec2(40.0, 40.0);
uniform float spiral_strength = 0.10;
uniform float spiral_clear_radius = 3.0;
uniform float spiral_phase = 0.0;
uniform float spiral_amount : hint_range(0.0, 1.0) = 0.0;

void vertex() {
    if (spiral_amount <= 0.001) {
    }

    vec2 offset = VERTEX.xz - spiral_center;
    float radius = length(offset);

    if (radius < spiral_clear_radius) {
    } else {
        float angle = (radius * spiral_strength + spiral_phase) * spiral_amount;

        float c = cos(angle);
        float s = sin(angle);

        vec2 twisted = vec2(
            offset.x * c - offset.y * s,
            offset.x * s + offset.y * c
        );

        VERTEX.xz = spiral_center + twisted;

        float normal_x = dot(NORMAL, vec3(1.0, 0.0, 0.0));
        float normal_z = dot(NORMAL, vec3(0.0, 0.0, 1.0));
        NORMAL = normalize(
            vec3(normal_x * c - normal_z * s, NORMAL.y, normal_x * s + normal_z * c)
        );
    }
}
