shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;
// Jato de motor: cone que nasce no bocal (y = +0,5) e some no fim (y = -0,5).
uniform vec3 cor : source_color = vec3(1.0, 0.6, 0.2);
uniform float forca = 1.0;
uniform float corte = 2.0;   // fração do jato até o chão
varying float ao_longo;

void vertex() {
	ao_longo = 0.5 - VERTEX.y;
}

void fragment() {
	float tremor = 0.86 + 0.14 * sin(TIME * 61.0 + ao_longo * 18.0) * sin(TIME * 37.0);
	float nucleo = pow(abs(dot(NORMAL, VIEW)), 1.4);
	float some = pow(clamp(1.0 - ao_longo, 0.0, 1.0), 1.5);
	ALBEDO = mix(cor, vec3(1.0), some * some * nucleo * 0.75);
	some *= 1.0 - smoothstep(corte * 0.85, corte, ao_longo);
	ALPHA = clamp(forca * some * (0.15 + 0.85 * nucleo) * tremor, 0.0, 1.0);
}
