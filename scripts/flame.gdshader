shader_type canvas_item;
render_mode unshaded;

// One flame per rectangle, drawn pixel by pixel. The rectangle's colour carries its data: r = seed, g and b = size in pixels / 255.

uniform float t = 0.0;
varying vec4 info;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float vnoise(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), u.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), u.x), u.y);
}

void vertex() { info = COLOR; }

void fragment() {
	vec2 size = floor(info.gb * 255.0 + 0.5);
	vec2 px = floor(UV * size);
	float seed = info.r * 97.0;
	float ft = floor(t * 14.0) / 14.0;  // stepped, like hand-drawn frames
	float up = (size.y - px.y) / size.y;  // 0 at the base, 1 at the tip
	float h = size.y - px.y;
	float x = (px.x + 0.5) / size.x * 2.0 - 1.0;
	x += sin(ft * 5.0 + seed + up * 4.0) * 0.22 * up;
	float n = 0.65 * vnoise(vec2(px.x / 5.0 + seed, h / 8.0 - ft * 4.5)) + 0.35 * vnoise(vec2(px.x / 2.5 + seed, h / 4.0 - ft * 7.0));
	float heat = 1.0 - abs(x) * (0.85 + 0.6 * up) - up * 0.95 + (n - 0.5) * 1.3;
	vec4 c = vec4(0.0);
	if (heat > 0.78) c = vec4(1.0, 0.93, 0.62, 1.0);
	else if (heat > 0.52) c = vec4(1.0, 0.72, 0.24, 1.0);
	else if (heat > 0.3) c = vec4(0.93, 0.42, 0.12, 0.95);
	else if (heat > 0.14) c = vec4(0.62, 0.17, 0.08, 0.8);
	COLOR = c;
}
