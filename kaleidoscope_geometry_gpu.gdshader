shader_type spatial;
render_mode world_vertex_coords, cull_disabled;

uniform vec3 kaleido_center = vec3(0.0);
uniform vec3 kaleido_camera_position = vec3(0.0);

uniform float kaleido_phase = 0.0;

uniform float kaleido_metallic = 0.7;
uniform float kaleido_roughness = 0.25;
uniform float kaleido_wall_top_y = 8.0;
uniform float kaleido_clear_radius = 3.0;
uniform float kaleido_emission = 0.15;

uniform float kaleido_slice = 1.0471975512;

uniform bool kaleido_3d_mode = false;

varying vec2 v_source_direction;
varying vec3 v_reflected_world_position;
varying vec3 v_source_relative;

varying float v_sector;
varying float v_vertical_sector;
varying float v_plane_angle;
varying float v_is_mirror;


// Rotate a horizontal vector around the vertical Y axis.
vec2 rotate_2d(vec2 p, float angle) {
    float c = cos(angle);
    float s = sin(angle);

    return vec2(
        c * p.x - s * p.y,
        s * p.x + c * p.y
    );
}


// Reflect a point across a vertical mirror plane.
vec2 reflect_across_plane(vec2 p, float plane_angle) {

    vec2 plane_direction = vec2(
        cos(plane_angle),
        sin(plane_angle)
    );

	return 2.0 * dot(p, plane_direction) * plane_direction - p;
}


// Reflect a point across a 3D plane through the origin.
vec3 mirror_reflect_3d(vec3 p, vec3 plane_normal) {

    vec3 n = normalize(plane_normal);

    return p - 2.0 * dot(p, n) * n;
}


void vertex() {

    if (kaleido_3d_mode) {

        // Get original source position relative to the shared centre.
        vec3 source_relative = VERTEX - kaleido_center;

        // Preserve autonomous animation.
        source_relative.xz = rotate_2d(
            source_relative.xz,
            -kaleido_phase
        );

        v_source_relative = source_relative;

        v_source_direction = vec2(0.0);

        v_sector = mod(
            INSTANCE_CUSTOM.r +
            INSTANCE_CUSTOM.g +
            INSTANCE_CUSTOM.b,
            8.0
        );

        v_vertical_sector = 0.0;

        v_plane_angle = 0.0;
        v_is_mirror = 1.0;

        // Three common mirror planes.
        vec3 n0 = vec3(0.0, 0.0, 1.0);

        vec3 n1 = vec3(
            0.5,
            0.5,
            -0.70710678118
        );

        vec3 n2 = vec3(0.0, -1.0, 0.0);

        // Encoded reflection sequence.
        float chunk0 = INSTANCE_CUSTOM.r;
        float chunk1 = INSTANCE_CUSTOM.g;
        float chunk2 = INSTANCE_CUSTOM.b;

        float word_length = INSTANCE_CUSTOM.a;

        vec3 p = source_relative;

        // Transform normals alongside geometry.
        vec3 transformed_normal = NORMAL;

        transformed_normal.xz = rotate_2d(
            transformed_normal.xz,
            -kaleido_phase
        );

        // Apply the individual mirror operations in order.
        for (int i = 0; i < 9; i++) {

            if (float(i) >= word_length) {
                break;
            }

            float generator_id = 0.0;

            if (i < 3) {

                generator_id = mod(chunk0, 3.0);
                chunk0 = floor(chunk0 / 3.0);

            } else if (i < 6) {

                generator_id = mod(chunk1, 3.0);
                chunk1 = floor(chunk1 / 3.0);

            } else {

                generator_id = mod(chunk2, 3.0);
                chunk2 = floor(chunk2 / 3.0);
            }

            vec3 mirror_normal;

            if (generator_id < 0.5) {
                mirror_normal = n0;
            }
            else if (generator_id < 1.5) {
                mirror_normal = n1;
            }
            else {
                mirror_normal = n2;
            }

            p = mirror_reflect_3d(
                p,
                mirror_normal
            );

            transformed_normal = mirror_reflect_3d(
                transformed_normal,
                mirror_normal
            );
        }

        // Only the GPU reflection copies are transformed.
        VERTEX = kaleido_center + p;

        NORMAL = normalize(transformed_normal);

        v_reflected_world_position = VERTEX;

    } else {

        // ORIGINAL SHADER TRANSFORMATION.
        // Preserved for normal six-sector mode.

        vec3 relative = VERTEX - kaleido_center;

        v_plane_angle = INSTANCE_CUSTOM.r;
        v_is_mirror = INSTANCE_CUSTOM.g;
        v_vertical_sector = INSTANCE_CUSTOM.b;
        v_sector = floor(INSTANCE_CUSTOM.a + 0.5);

        v_source_relative = relative;

        float raw_angle = atan(relative.z, relative.x);
        float relative_angle = raw_angle - kaleido_phase;

        v_source_direction = vec2(
            cos(relative_angle),
            sin(relative_angle)
        );

        vec2 p = rotate_2d(
            relative.xz,
            -kaleido_phase
        );

        if (v_is_mirror >= 0.5) {

            p = reflect_across_plane(
                p,
                v_plane_angle
            );

        } else {

            p = rotate_2d(
                p,
                v_plane_angle
            );
        }

        float target_y = VERTEX.y;

        if (v_vertical_sector >= 0.5) {

            target_y =
                (2.0 * kaleido_wall_top_y) - VERTEX.y;

        } else {

            // Preserve your working floor correction.
            float floor_overlap = 0.03;

            float height_fraction = clamp(
                VERTEX.y / kaleido_wall_top_y,
                0.0,
                1.0
            );

            target_y -= floor_overlap * (1.0 - height_fraction);
        }

        VERTEX = vec3(
            kaleido_center.x + p.x,
            target_y,
            kaleido_center.z + p.y
        );

        // Keep the normals consistent with the reflection.
        vec2 normal_horizontal = rotate_2d(
            NORMAL.xz,
            -kaleido_phase
        );

        if (v_is_mirror >= 0.5) {

            normal_horizontal = reflect_across_plane(
                normal_horizontal,
                v_plane_angle
            );

        } else {

            normal_horizontal = rotate_2d(
                normal_horizontal,
                v_plane_angle
            );
        }

        float normal_y = NORMAL.y;

        if (v_vertical_sector >= 0.5) {
            normal_y = -normal_y;
        }

        NORMAL = normalize(vec3(
            normal_horizontal.x,
            normal_y,
            normal_horizontal.y
        ));

        v_reflected_world_position = VERTEX;
    }
}


void fragment() {

    // Preserve camera clearance.
    if (
        distance(
            v_reflected_world_position,
            kaleido_camera_position
        ) < kaleido_clear_radius
    ) {
        discard;
    }

    // Keep only geometry belonging to the original wedge.
    // Do not clamp the geometry.
    if (kaleido_3d_mode) {

        // Keep geometry inside the common 3D fundamental chamber.

        if (dot(
            v_source_relative,
            vec3(0.0, 0.0, 1.0)
        ) < -0.001) {
            discard;
        }

        if (dot(
            v_source_relative,
            vec3(0.5, 0.5, -0.70710678118)
        ) < -0.001) {
            discard;
        }

        if (dot(
            v_source_relative,
            vec3(0.0, -1.0, 0.0)
        ) < -0.001) {
            discard;
        }

    } else {

        // Original six-sector angular clipping.

        float source_angle = atan(
            v_source_direction.y,
            v_source_direction.x
        );

        if (
            source_angle < -0.001 ||
            source_angle > kaleido_slice + 0.001
        ) {
            discard;
        }
    }

    // Existing diagnostic sector colours.
    if (v_vertical_sector >= 0.5) {

        ALBEDO = vec3(0.0, 1.0, 1.0);

    } else {

        if (v_sector < 0.5) {
            ALBEDO = vec3(1.0, 0.0, 0.0);
        }
        else if (v_sector < 1.5) {
            ALBEDO = vec3(0.0, 1.0, 0.0);
        }
        else if (v_sector < 2.5) {
            ALBEDO = vec3(0.0, 0.0, 1.0);
        }
        else if (v_sector < 3.5) {
            ALBEDO = vec3(1.0, 1.0, 0.0);
        }
        else if (v_sector < 4.5) {
            ALBEDO = vec3(1.0, 0.0, 1.0);
        }
        else if (v_sector < 5.5) {
            ALBEDO = vec3(1.0, 0.5, 0.0);
        }
        else if (v_sector < 6.5) {
            ALBEDO = vec3(0.0, 0.8, 1.0);
        }
        else {
            ALBEDO = vec3(0.3, 1.0, 0.8);
        }
    }

    EMISSION = ALBEDO * kaleido_emission;

    METALLIC = kaleido_metallic;
    ROUGHNESS = kaleido_roughness;
}
