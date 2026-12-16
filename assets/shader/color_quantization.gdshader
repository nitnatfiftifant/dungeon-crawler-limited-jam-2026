
shader_type canvas_item;

uniform sampler2D screen_texture : hint_screen_texture, repeat_disable, filter_nearest;
uniform sampler2D palette_texture : source_color, repeat_disable, filter_nearest;

uniform int palette_size : hint_range(2, 64, 1) = 64;

void fragment() {
	vec3 source = textureLod(screen_texture, SCREEN_UV, 0.0).rgb;

	vec3 best_color = vec3(0.0);
	float min_distance = 1e10;

	for (int i = 0; i < 64; i++) {
		if (i >= palette_size) {
			break;
		}

		vec2 palette_uv = vec2((float(i) + 0.5) / 64.0, 0.5);
		vec3 palette_color = textureLod(palette_texture, palette_uv, 0.0).rgb;

		float distance = dot(source - palette_color, source - palette_color);

		if (distance < min_distance) {
			min_distance = distance;
			best_color = palette_color;
		}
	}

	COLOR = vec4(best_color, 1.0);
}
