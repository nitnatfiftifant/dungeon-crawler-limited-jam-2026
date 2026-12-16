shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_back;

uniform vec4 flash_color : source_color = vec4(1.0, 0.04, 0.02, 1.0);
uniform float flash_amount : hint_range(0.0, 1.0) = 0.0;

void fragment() {
	ALBEDO = flash_color.rgb;
	EMISSION = flash_color.rgb * flash_amount;
	ALPHA = flash_amount * flash_color.a;
}
