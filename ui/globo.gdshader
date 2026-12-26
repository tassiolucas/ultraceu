shader_type canvas_item;
// Transforma a textura plana de um mundo num globo iluminado que gira devagar.
void fragment() {
	vec2 p = (UV - 0.5) * 2.06;
	float r2 = dot(p, p);
	float z = sqrt(max(0.0, 1.0 - r2));
	vec2 uv = vec2(atan(p.x, z) / 6.28318 + 0.5 + TIME * 0.01, asin(clamp(p.y, -1.0, 1.0)) / 3.14159 + 0.5);
	float luz = clamp(dot(vec3(p.x, p.y, z), normalize(vec3(-0.5, -0.45, 0.75))), 0.0, 1.0) * 1.15 + 0.06;
	COLOR = vec4(textureLod(TEXTURE, fract(uv), 0.0).rgb * luz, 1.0 - smoothstep(0.94, 1.0, sqrt(r2)));
}
