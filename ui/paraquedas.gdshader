shader_type spatial;
render_mode cull_disabled;
varying vec3 p;
void vertex() { p = VERTEX; }
void fragment() {
	float gomo = step(0.5, fract((atan(p.x, p.z) / 6.28318 + 0.5) * 8.0));
	ALBEDO = mix(vec3(0.93, 0.92, 0.89), vec3(0.88, 0.32, 0.14), gomo);
	ROUGHNESS = 0.9;
	EMISSION = ALBEDO * 0.12;
}
