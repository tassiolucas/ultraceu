shader_type spatial;
// Fitas com largura constante em pixels, sempre viradas para a tela.
// NORMAL traz a direção do trecho; UV.x, o lado da fita.
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;

uniform vec4 cor : source_color = vec4(0.44, 0.53, 0.71, 0.75);
uniform float largura = 2.2;
uniform float altura = 900.0;   // da interface; a largura está nos mesmos pixels
varying float lado;

void vertex() {
	vec4 a = PROJECTION_MATRIX * MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	vec4 b = PROJECTION_MATRIX * MODELVIEW_MATRIX * vec4(VERTEX + NORMAL * 0.05, 1.0);
	float prop = VIEWPORT_SIZE.x / VIEWPORT_SIZE.y;
	vec2 d = b.xy / b.w - a.xy / a.w;
	d.x *= prop;
	d = length(d) > 1e-7 ? normalize(d) : vec2(1.0, 0.0);
	vec2 n = vec2(-d.y, d.x);
	n.x /= prop;
	lado = UV.x;
	a.xy += n * UV.x * (largura + 1.5) / altura * a.w;
	POSITION = a;
}

void fragment() {
	ALBEDO = cor.rgb;
	ALPHA = cor.a * smoothstep(1.0, 0.45, abs(lado));
}
