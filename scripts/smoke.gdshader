shader_type canvas_item;

// A smoke column: round puffs that rise, swell, lean with the wind and thin out. The rectangle's colour carries
// r = seed, g and b = size in pixels / 255. Not unshaded, so it darkens at night like everything else.

uniform float t = 0.0;
varying vec4 info;

const int PUFFS = 20;

float hash(float n) { return fract(sin(n * 91.345) * 47453.5453); }

void vertex() { info = COLOR; }

void fragment() {
	vec2 size = floor(info.gb * 255.0 + 0.5);
	vec2 px = floor(UV * size);
	float seed = info.r * 97.0;
	float ft = floor(t * 12.0) / 12.0;
	float a = 0.0;
	float shade = 0.0;
	float low = 0.0;
	for (int i = 0; i < PUFFS; i++) {
		float q = ft * 0.09 + float(i) / float(PUFFS);
		float k = fract(q);  // 0 just born, 1 gone
		float id = float(i) + floor(q) * 17.0 + seed;
		float r = size.x * mix(0.09, 0.21, k) * (0.8 + 0.5 * hash(id));
		// starts at 30% across, over the fire, and leans right as it climbs
		vec2 c = vec2(size.x * (0.3 + 0.44 * k * k + (hash(id + 3.1) - 0.5) * 0.16) + sin(ft * 0.9 + id) * 2.0, size.y - r - k * (size.y - 2.0 * r));
		vec2 d = (px + 0.5 - c) / r;
		float l = length(d);
		// bumpy edge
		l += 0.12 * sin(atan(d.y, d.x) * 5.0 + id * 3.0);
		if (l < 1.0) {
			float pa = 0.85 * smoothstep(0.0, 0.08, k) * (1.0 - smoothstep(0.5, 1.0, k));
			float s = (-d.x - d.y) * 0.5 > 0.18 ? 1.0 : 0.0;  // lit from the upper left
			shade = mix(shade, s, pa);
			low = mix(low, 1.0 - smoothstep(0.0, 0.22, k), pa);
			a = a + pa * (1.0 - a);
		}
	}
	vec3 col = mix(vec3(0.13, 0.12, 0.12), vec3(0.25, 0.235, 0.225), step(0.5, shade));
	col += vec3(0.32, 0.12, 0.03) * low;  // the fire lights its underside
	COLOR = vec4(col, min(floor(a * 6.0 + 0.5) / 6.0, 0.85));
}
