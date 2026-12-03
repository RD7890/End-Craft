shader_type spatial;
render_mode blend_add, depth_draw_never, cull_disabled, unshaded;

uniform vec4 beam_color : source_color = vec4(0.25, 0.92, 1.0, 0.75);
uniform float speed = 3.5;
uniform float density = 18.0;
uniform float intensity = 2.2;

void fragment() {
	float fresnel = pow(1.0 - clamp(abs(dot(normalize(NORMAL), normalize(VIEW))), 0.0, 1.0), 1.6);
	float scan = sin(UV.y * density - TIME * speed) * 0.5 + 0.5;
	float edge_fade = sin(UV.y * 3.14159);
	float alpha = clamp((0.35 + fresnel * 0.65) * (0.55 + scan * 0.45) * edge_fade, 0.0, 1.0) * beam_color.a;
	ALBEDO = beam_color.rgb * intensity;
	ALPHA = alpha;
}
