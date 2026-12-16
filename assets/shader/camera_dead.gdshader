
shader_type canvas_item;

uniform float noise_strength : hint_range(0.0, 1.0) = 1.0;
uniform float scanline_strength : hint_range(0.0, 1.0) = 0.25;
uniform float block_size : hint_range(1.0, 16.0) = 3.0;

float random_value(vec2 uv) {
	return fract(sin(dot(uv, vec2(12.9898, 78.233))) * 43758.5453);
}

void fragment() {
	vec2 uv = UV;

	float time_frame = floor(TIME * 18.0);

	// Крупнозернистый шум.
	vec2 noise_uv = floor(uv * vec2(320.0, 200.0) / block_size);
	float noise = random_value(noise_uv + time_frame);

	// Горизонтальные помехи.
	float line_noise = random_value(
		vec2(floor(uv.y * 100.0), time_frame)
	);

	float distortion = step(0.985, line_noise) * 0.08;
	noise = random_value(noise_uv + vec2(distortion, 0.0) + time_frame);

	// Горизонтальные полосы.
	float scanline = sin(uv.y * 200.0) * 0.5 + 0.5;
	float brightness = noise * noise_strength;
	brightness *= 1.0 - scanline * scanline_strength;

	COLOR = vec4(vec3(brightness), 1.0);
}
