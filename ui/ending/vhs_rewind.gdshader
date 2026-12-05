// A VHS tape rewinding (the replay's rewind, Scripts/ReplayPlayer.gd): scanlines, tracking bands
// rolling up the picture with the lines in them torn sideways, a little line jitter and tape
// noise, the colour slightly washed. No colour split. Reads the screen under it.
shader_type canvas_item;

uniform sampler2D screen : hint_screen_texture, filter_nearest;
uniform float amount : hint_range(0.0, 1.0) = 1.0;
// How fast the tape runs (0..1): more tearing and noise at speed.
uniform float speed : hint_range(0.0, 1.0) = 1.0;
// How fast the bands roll up the screen (screens per second).
uniform float roll = 1.4;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

void fragment() {
	vec2 uv = SCREEN_UV;
	float lines = 1.0 / SCREEN_PIXEL_SIZE.y;
	float line = floor(uv.y * lines);
	float frame = floor(TIME * 30.0);

	// two tracking bands rolling up, a wide one and a thin one
	float y1 = fract(-TIME * roll);
	float y2 = fract(-TIME * roll * 0.73 + 0.45);
	float band = smoothstep(0.05, 0.0, abs(uv.y - y1));
	float thin = smoothstep(0.018, 0.0, abs(uv.y - y2));
	float n = hash(vec2(line, frame));
	float tear = (band * 0.045 + thin * 0.02) * (n - 0.25);
	float jitter = (hash(vec2(line * 0.37, frame)) - 0.5) * 0.003 * speed;
	uv.x += (tear * (0.4 + 0.6 * speed) + jitter) * amount;

	vec3 c = texture(screen, uv).rgb;
	float lum = dot(c, vec3(0.299, 0.587, 0.114));
	c = mix(c, vec3(lum), 0.3);           // washed out
	c = c * 0.9 + vec3(0.04, 0.045, 0.05); // lifted blacks
	// tape noise: specks, mostly in the bands
	float speck = step(0.994 - 0.05 * band - 0.03 * thin - 0.004 * speed,
		hash(vec2(floor(uv.x * 400.0), line + frame * 7.0)));
	c = mix(c, vec3(0.92), speck * 0.7);
	c += band * 0.06;
	// scanlines
	c *= 0.82 + 0.18 * step(0.5, fract(line * 0.5));
	vec3 original = texture(screen, SCREEN_UV).rgb;
	COLOR = vec4(mix(original, c, amount), 1.0);
}
