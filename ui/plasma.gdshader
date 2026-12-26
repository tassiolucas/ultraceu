shader_type spatial;
render_mode unshaded, blend_add, cull_back, depth_draw_never, shadows_disabled;
// Onda de choque da entrada: forte na frente (x = +0,5), rasgada para trás.
uniform float forca = 1.0;
varying vec3 p;

void vertex() { p = VERTEX; }

void fragment() {
	float frente = smoothstep(-0.45, 0.5, p.x);
	float borda = pow(1.0 - abs(dot(NORMAL, VIEW)), 1.3);
	float ang = atan(p.y, p.z);
	float fios = 0.65 + 0.35 * sin(ang * 13.0 + sin(TIME * 21.0) * 2.0) * sin(p.x * 14.0 + TIME * 34.0);
	float a = (borda * 1.1 + 0.25 + frente * 0.9) * smoothstep(0.0, 0.35, frente) * fios;
	ALBEDO = mix(vec3(1.0, 0.22, 0.06), vec3(1.0, 0.86, 0.62), frente * frente);
	ALPHA = clamp(a * forca, 0.0, 1.0);
}
