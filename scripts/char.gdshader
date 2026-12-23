shader_type canvas_item;

// Scorches a building or car that is on fire: patchy soot, heaviest at the top. Still lit by the day and the lamps.

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float vnoise(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), u.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), u.x), u.y);
}

void fragment() {
	vec2 px = floor(UV / TEXTURE_PIXEL_SIZE);
	float n = 0.65 * vnoise(px / 13.0) + 0.35 * vnoise(px / 4.0);
	float soot = smoothstep(0.25, 0.6, n + (0.5 - UV.y) * 0.7);
	COLOR.rgb *= mix(vec3(0.78, 0.7, 0.64), vec3(0.24, 0.2, 0.19), floor(soot * 4.0) / 4.0);
}
