shader_type canvas_item;
render_mode unshaded;

// Edge haze: a wall of drifting dust where the town ends, so the map edge
// and the dead ends of the roads never show. Clear inside, solid at the edge.

uniform float map_size = 2340.0; // world size of the town square (0..map_size)
uniform float depth = 230.0;     // haze starts this far inside the edge
uniform float solid = -60.0;     // and is solid this far outside it
uniform float t = 0.0;
uniform float ws = 1.0;      // screen pixels per world unit (map.json "scale")
uniform vec4 tint : source_color = vec4(1.0);
uniform vec3 fog_dark : source_color = vec3(0.30, 0.28, 0.25);
uniform vec3 fog_light : source_color = vec3(0.50, 0.47, 0.41);

varying vec2 cpos;

void vertex() {
	cpos = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy;
}

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float vnoise(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), u.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), u.x), u.y);
}
float fbm(vec2 p) {
	float v = 0.0, a = 0.5;
	for (int k = 0; k < 4; k++) { v += a * vnoise(p); p *= 2.03; a *= 0.5; }
	return v;
}

void fragment() {
	// canvas (isometric) position back to top-down world position
	const float S = 1.41421356;
	vec2 c = cpos / ws;
	vec2 w = vec2((S * c.x + 2.0 * S * c.y) * 0.5, (2.0 * S * c.y - S * c.x) * 0.5);
	float n = fbm(w * 0.012 + vec2(t * 0.05, t * 0.02));
	// distance inside the nearest edge (negative outside), wobbled so the haze line isn't straight
	float e = min(min(w.x, w.y), min(map_size - w.x, map_size - w.y)) + (n - 0.5) * 90.0;
	float a = (1.0 - smoothstep(solid, depth, e)) * 1.15 * (0.88 + 0.24 * n);
	// retro look: four alpha steps, ordered dither on the game's pixel grid
	vec2 px = floor(cpos);
	float bayer = mod(px.x + 2.0 * px.y, 4.0) / 4.0;
	a = floor(clamp(a, 0.0, 1.0) * 4.0 + bayer) / 4.0;
	COLOR = vec4(mix(fog_dark, fog_light, n) * tint.rgb, a);
}
