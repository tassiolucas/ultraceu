shader_type spatial;
render_mode unshaded;

float hash(vec3 p) { return fract(sin(dot(p, vec3(127.1, 311.7, 74.7))) * 43758.5453); }
float noise(vec3 p) {
	vec3 i = floor(p); vec3 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(hash(i), hash(i + vec3(1,0,0)), f.x), mix(hash(i + vec3(0,1,0)), hash(i + vec3(1,1,0)), f.x), f.y),
		mix(mix(hash(i + vec3(0,0,1)), hash(i + vec3(1,0,1)), f.x), mix(hash(i + vec3(0,1,1)), hash(i + vec3(1,1,1)), f.x), f.y), f.z);
}
varying vec3 pos;
void vertex() { pos = VERTEX; }
void fragment() {
	vec3 q = pos * 6.0;
	float n = noise(q + TIME * 0.15) * 0.55 + noise(q * 2.3 - TIME * 0.2) * 0.3 + noise(q * 5.0) * 0.15;
	float edge = pow(clamp(dot(NORMAL, VIEW), 0.0, 1.0), 0.6);
	ALBEDO = mix(vec3(0.95, 0.32, 0.04), vec3(1.0, 0.9, 0.55), n * 0.75 + edge * 0.4);
}
