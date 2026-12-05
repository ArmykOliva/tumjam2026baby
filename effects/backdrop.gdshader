// The void outside the building (Hotline Miami style): slow turning bands and rings that pump
// with the music, flash on every kill and send a ring out from where the body fell.
// Drawn on a full-screen rect in a CanvasLayer behind the level (effects/level_fx.gd).
shader_type canvas_item;

uniform vec2 size = vec2(640.0, 360.0);
// Animation clock (the script speeds it up with the music).
uniform float clock = 0.0;
// 0 = quiet, 1 = the last music layer.
uniform float intensity : hint_range(0.0, 1.0) = 0.0;
// 1 on each strong hit of the music, decaying.
uniform float pulse : hint_range(0.0, 1.0) = 0.0;
// 1 on a kill, decaying.
uniform float flash : hint_range(0.0, 1.0) = 0.0;
// 0 = delusion, 1 = real world (dark and still).
uniform float real_amount : hint_range(0.0, 1.0) = 0.0;
// Rings from kills: xy = screen position (px), z = age (s), w = strength (0 = unused).
uniform vec4 ripples[8];
// Size of the backdrop's pixels.
uniform float pixel = 2.0;

uniform vec3 col_deep : source_color = vec3(0.09, 0.04, 0.10);
uniform vec3 col_mid : source_color = vec3(0.36, 0.12, 0.26);
uniform vec3 col_hot : source_color = vec3(1.0, 0.70, 0.22);
uniform vec3 col_cold : source_color = vec3(0.32, 0.62, 0.92);
uniform vec3 col_flash : source_color = vec3(1.0, 0.94, 0.72);
uniform vec3 col_real : source_color = vec3(0.045, 0.045, 0.055);

void fragment() {
	vec2 p = floor(UV * size / pixel) * pixel;
	vec2 c = size * 0.5;
	float t = clock;

	float angle = 0.65 + 0.2 * sin(t * 0.11);
	vec2 dir = vec2(cos(angle), sin(angle));
	float bands = sin(dot(p, dir) * 0.032 - t * 1.1);
	float rings = sin(length(p - c) * 0.05 - t * 1.6 - pulse * 2.0);
	float v = 0.5 + 0.5 * (bands * 0.6 + rings * 0.4);
	v += pulse * (0.12 + 0.25 * intensity);

	float ring = 0.0;
	for (int i = 0; i < 8; i++) {
		vec4 r = ripples[i];
		if (r.w <= 0.0) {
			continue;
		}
		float radius = r.z * 520.0;
		float width = 10.0 + r.z * 30.0;
		float d = abs(length(p - r.xy) - radius);
		float fade = 1.0 - smoothstep(0.2, 1.1, r.z);
		ring = max(ring, step(d, width) * r.w * fade);
	}

	// Posterized into four steps, like pixel art.
	float q = floor(clamp(v, 0.0, 0.999) * 4.0) / 3.0;
	vec3 col = mix(col_deep, col_mid, q);
	vec3 accent = mix(col_cold, col_hot, 0.5 + 0.5 * sin(t * 0.37));
	col = mix(col, accent, step(0.99, q) * (0.2 + 0.6 * intensity));
	// Quiet: mostly dark, it only breathes.
	col = mix(col_deep, col, 0.35 + 0.65 * max(intensity, flash));
	col = mix(col, col_hot, ring);
	col = mix(col, col_flash, flash);
	col = mix(col, col_real + 0.015 * q, real_amount);
	COLOR = vec4(col, 1.0);
}
