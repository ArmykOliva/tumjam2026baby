// The player's close-up in the ending (ui/ending/confrontation.gd): the white glints in his eyes
// never sit still. They tremble a pixel this way and that, together, and shimmer at their edges,
// like eyes that are wet and can't hold a look. `blur` (0..1) puts him out of focus and into the
// dark: the end belongs to the other.
// Everything snaps to the art's own pixels and steps at a low frame rate, like the sprites.
shader_type canvas_item;

uniform float fps = 7.0;
// the eyes: centre (uv) and half size (uv) of each, where the glints live
uniform vec4 eye_left = vec4(0.422, 0.44, 0.06, 0.07);
uniform vec4 eye_right = vec4(0.563, 0.44, 0.06, 0.07);
// what is under a glint once it has moved off (the dark of the iris)
uniform vec3 iris = vec3(0.2);
// 0 = sharp, 1 = out of focus and dimmed
uniform float blur = 0.0;

const float BAYER[16] = float[16](0.0, 8.0, 2.0, 10.0, 12.0, 4.0, 14.0, 6.0, 3.0, 11.0, 1.0, 9.0, 15.0, 7.0, 13.0, 5.0);

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float bayer(vec2 px) {
	int x = int(mod(px.x, 4.0));
	int y = int(mod(px.y, 4.0));
	return (BAYER[y * 4 + x] + 0.5) / 16.0;
}

bool in_eye(vec2 uv) {
	vec2 a = (uv - eye_left.xy) / eye_left.zw;
	vec2 b = (uv - eye_right.xy) / eye_right.zw;
	return dot(a, a) < 1.0 || dot(b, b) < 1.0;
}

bool is_glint(vec4 c) {
	return c.a > 0.5 && c.r > 0.9;
}

// One art pixel (px) as he looks this step (not yet tinted by the node's colour).
vec4 texel(sampler2D tex, vec2 px, vec2 tps, vec2 size, float frame) {
	vec4 c = texture(tex, (px + 0.5) * tps);
	vec2 uv = (px + 0.5) / size;

	if (in_eye(uv)) {
		// where the glints are this step: a small jump, mostly back to the middle
		float h = hash(vec2(frame, 3.1));
		vec2 off = vec2(0.0);
		if (h > 0.45) {
			off = vec2(floor(hash(vec2(frame, 7.7)) * 3.0) - 1.0, floor(hash(vec2(frame, 1.3)) * 3.0) - 1.0);
		}
		vec4 here = texture(tex, (px - off + 0.5) * tps);
		if (is_glint(c)) {
			c.rgb = iris;  // the glint moved off this pixel
		}
		if (is_glint(here)) {
			// the shimmer: the glint's rim flickers to grey, never the same pixels twice
			bool rim = !is_glint(texture(tex, (px - off + vec2(1.0, 0.0) + 0.5) * tps))
					|| !is_glint(texture(tex, (px - off + vec2(-1.0, 0.0) + 0.5) * tps))
					|| !is_glint(texture(tex, (px - off + vec2(0.0, 1.0) + 0.5) * tps))
					|| !is_glint(texture(tex, (px - off + vec2(0.0, -1.0) + 0.5) * tps));
			float flick = 0.35 + 0.3 * sin(TIME * 2.3);
			c.rgb = (rim && hash(px + frame) < flick) ? vec3(0.6) : vec3(1.0);
		}
	}

	if (blur > 0.0) {
		// out of focus: a soft average of the pixels round it, darker, the edges going ragged
		vec4 sum = vec4(0.0);
		float r = 1.0 + floor(blur * 2.0);
		float n = 0.0;
		for (int dy = -2; dy <= 2; dy++) {
			for (int dx = -2; dx <= 2; dx++) {
				if (abs(float(dx)) > r || abs(float(dy)) > r) {
					continue;
				}
				sum += texture(tex, (px + vec2(float(dx), float(dy)) + 0.5) * tps);
				n += 1.0;
			}
		}
		vec4 soft = sum / n;
		soft.rgb = soft.a > 0.0 ? soft.rgb / max(soft.a, 0.001) : soft.rgb;
		c = mix(c, soft, clamp(blur * 1.2, 0.0, 1.0));
		c.rgb *= 1.0 - 0.45 * blur;
		// the outline dithers away into the dark
		c.a = c.a > bayer(px + vec2(frame, 0.0)) * (0.2 + blur * 0.6) ? 1.0 : 0.0;
	}
	return c;
}

void fragment() {
	vec2 tps = TEXTURE_PIXEL_SIZE;
	vec2 size = 1.0 / tps;
	float frame = floor(TIME * fps);
	vec2 f = UV * size;
	// four looks inside the screen pixel, so he keeps even pixels at any size (he shrinks at the end)
	vec2 q = fwidth(f) * 0.25;
	vec2 p0 = floor(f + vec2(-q.x, -q.y));
	vec2 p1 = floor(f + vec2(q.x, -q.y));
	vec2 p2 = floor(f + vec2(-q.x, q.y));
	vec2 p3 = floor(f + vec2(q.x, q.y));
	vec4 c0 = texel(TEXTURE, p0, tps, size, frame);
	vec4 c1 = p1 == p0 ? c0 : texel(TEXTURE, p1, tps, size, frame);
	vec4 c2 = p2 == p0 ? c0 : texel(TEXTURE, p2, tps, size, frame);
	vec4 c3 = p3 == p0 ? c0 : (p3 == p1 ? c1 : (p3 == p2 ? c2 : texel(TEXTURE, p3, tps, size, frame)));
	float alpha = (c0.a + c1.a + c2.a + c3.a) * 0.25;
	vec3 rgb = (c0.rgb * c0.a + c1.rgb * c1.a + c2.rgb * c2.a + c3.rgb * c3.a) / max(alpha * 4.0, 0.0001);
	COLOR = vec4(rgb, alpha) * COLOR;
}
