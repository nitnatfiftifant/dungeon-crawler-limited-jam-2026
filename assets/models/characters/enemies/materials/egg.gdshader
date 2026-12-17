
shader_type spatial;

render_mode blend_mix, depth_draw_opaque, cull_back;

uniform vec4 base_color : source_color = vec4(0.95, 0.35, 0.22, 1.0);
uniform vec4 pattern_color : source_color = vec4(1.0, 0.85, 0.35, 1.0);
uniform vec4 secondary_color : source_color = vec4(0.3, 0.8, 0.75, 1.0);

uniform float glossiness : hint_range(0.0, 1.0) = 0.85;
uniform float pattern_scale : hint_range(1.0, 30.0) = 8.0;
uniform float stripe_width : hint_range(0.01, 0.5) = 0.12;
uniform float pattern_speed : hint_range(0.0, 3.0) = 0.0;

uniform float rim_strength : hint_range(0.0, 2.0) = 0.25;
uniform float emission_strength : hint_range(0.0, 2.0) = 0.0;

varying vec3 local_pos;

void vertex() {
	local_pos = VERTEX;
}

void fragment() {
	vec3 p = normalize(local_pos);

	// Горизонтальные полосы по поверхности яйца.
	float bands = sin(
		(local_pos.y * pattern_scale + TIME * pattern_speed) * 6.28318
	);

	float stripe = smoothstep(
		1.0 - stripe_width,
		1.0,
		bands
	);

	// Дополнительные декоративные точки.
	float dots = sin(p.x * 35.0) * sin(p.z * 35.0);
	float dot_pattern = smoothstep(0.82, 0.95, dots);

	vec3 color = base_color.rgb;
	color = mix(color, pattern_color.rgb, stripe);
	color = mix(color, secondary_color.rgb, dot_pattern * 0.3);

	// Имитация глянцевой глазури.
	ALBEDO = color;
	ROUGHNESS = 1.0 - glossiness;
	METALLIC = 0.0;

	// Лёгкое свечение по краям.
	float rim = pow(
		1.0 - abs(dot(normalize(NORMAL), normalize(VIEW))),
		3.0
	);

	EMISSION = color * rim * rim_strength * emission_strength;
}
