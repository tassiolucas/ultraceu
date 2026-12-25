shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never;

uniform vec3 cor : source_color = vec3(0.3, 0.6, 1.0);
void fragment() {
	ALBEDO = cor;
	ALPHA = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.6) * 0.8;
}
