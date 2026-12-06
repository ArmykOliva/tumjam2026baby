// The other, his alter ego (ui/ending/confrontation.gd), drawn from the plain art: the close-ups
// and his body from above. The greys are pushed into the dark through an ordered (Bayer) dither
// that crawls, a haze drifts up through him and breathes, where he is darkest he comes apart into
// the void, thin dark wisps of smoke rise off his edges, and rows of him waver like air over heat.
// Everything snaps to the art's own pixels and steps at a low frame rate, like the sprites.
shader_type canvas_item;

// steps per second (the crawl, the waver, the smoke)
uniform float fps = 8.0;
// how far down the ramp each pixel drops: base + dot(uv - centre, slope) (the light is upper left)
uniform float shade_base = 0.25;
uniform vec2 shade_slope = vec2(3.0, 1.2);
uniform vec2 shade_centre = vec2(0.5, 0.55);
// the haze: how many ramp steps it darkens at most, and the size of its clouds (art pixels)
uniform float haze = 1.1;
uniform float haze_size = 22.0;
// how much a slow breath darkens and lightens all of him (ramp steps)
uniform float breath = 0.35;
// where he comes apart: how much of his darkest part flickers out (0..1)
uniform float fray = 0.4;
// a mist drifting across him: it catches the light over his dark parts (0 = none)
uniform float mist = 0.9;
// the smoke rising off his edges: how far out it goes (art pixels, 0 = none) and how much of it.
// Thin wisps, mostly gaps: never a band round him (that reads as a second, bigger him).
uniform float smoke_reach = 6.0;
uniform float smoke = 0.8;
uniform float mist_size = 16.0;
// rows sliding side to side (art pixels)
uniform float waver = 1.0;
// whites in this uv rect (x0, y0, x1, y1) stay white: the grin's teeth. Empty: none.
uniform vec4 keep_white = vec4(0.0);
uniform vec3 cold = vec3(0.93, 0.97, 1.06);
// the picture magnified (1 = as drawn) about this point (uv): the end leans into his grin
uniform float zoom = 1.0;
uniform vec2 zoom_centre = vec2(0.51, 0.6);

const float BAYER[16] = float[16](0.0, 8.0, 2.0, 10.0, 12.0, 4.0, 14.0, 6.0, 3.0, 11.0, 1.0, 9.0, 15.0, 7.0, 13.0, 5.0);
// the close-ups' own greys, light to dark, and two deeper ones for the shadow
const vec3 RAMP[7] = vec3[7](vec3(1.0), vec3(0.6), vec3(0.4), vec3(0.294), vec3(0.2), vec3(0.118, 0.118, 0.133), vec3(0.063, 0.063, 0.078));

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x),
			mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

float fbm(vec2 p) {
	return noise(p) * 0.55 + noise(p * 2.03 + 17.0) * 0.3 + noise(p * 4.1 + 41.0) * 0.15;
}

float bayer(vec2 px) {
	int x = int(mod(px.x, 4.0));
	int y = int(mod(px.y, 4.0));
	return (BAYER[y * 4 + x] + 0.5) / 16.0;
}

int step_of(vec3 rgb) {
	float lum = dot(rgb, vec3(0.299, 0.587, 0.114));
	int best = 0;
	float d = 9.0;
	for (int i = 0; i < 7; i++) {
		float e = abs(RAMP[i].r - lum);
		if (e < d) {
			d = e;
			best = i;
		}
	}
	return best;
}

// One art pixel (px: its column and row) as he looks this step: rgb and alpha, not yet tinted
// by the node's colour.
vec4 texel(sampler2D tex, vec2 px, vec2 tps, vec2 size, float frame, float t) {
	// the waver: now and then a band of rows slides a pixel
	float band = noise(vec2(px.y * 0.15, t * 1.3));
	float slide = band > 0.66 ? waver * sign(sin(px.y * 0.7 + t * 5.0)) : 0.0;
	vec2 src = px + vec2(slide, 0.0);
	vec4 c = texture(tex, (src + 0.5) * tps);
	// the dither's grid creeps a pixel each step
	vec2 crawl = vec2(frame, floor(frame * 0.5));

	if (c.a < 0.5) {
		// outside him: smoke, only close to him and only where a wisp rises
		if (smoke_reach <= 0.0 || smoke <= 0.0) {
			return vec4(0.0);
		}
		// how far his outline is (the nearest hit on rings round this pixel)
		float d = 99.0;
		for (int k = 0; k < 8; k++) {
			float a = float(k) * 0.785398;
			for (int r = 1; r <= 6; r++) {
				float rr = float(r) * smoke_reach / 6.0;
				vec2 q = src + round(vec2(cos(a), sin(a)) * rr);
				if (texture(tex, (q + 0.5) * tps).a > 0.5) {
					d = min(d, rr);
				}
			}
		}
		if (d > 98.0) {
			return vec4(0.0);
		}
		float near = 1.0 - d / (smoke_reach + 1.0);
		// streaky noise drifting upward, two layers multiplied: mostly nothing
		float wisp = noise(vec2(px.x / 2.5, px.y / 7.0 + t * 2.0))
				* noise(vec2(px.x / 5.0 + 9.0, px.y / 11.0 + t * 1.3));
		float thick = near * near * smoke * smoothstep(0.22, 0.5, wisp);
		return thick > bayer(px + crawl) ? vec4(RAMP[5] * cold, 1.0) : vec4(0.0);
	}
	int st = step_of(c.rgb);
	vec2 uv = (px + 0.5) / size;
	float h = fbm(px / haze_size + vec2(t * 0.12, t * 0.4));
	float s = shade_base + dot(uv - shade_centre, shade_slope);
	s += (h - 0.35) * haze + breath * sin(TIME * 1.1);
	s = max(s, 0.0);
	float drop = floor(s);
	if (fract(s) > bayer(px + crawl)) {
		drop += 1.0;
	}
	int nw = min(6, st + int(drop));
	bool in_keep = keep_white.z > keep_white.x && uv.x >= keep_white.x && uv.x <= keep_white.z
			&& uv.y >= keep_white.y && uv.y <= keep_white.w;
	// the mist: drifting veils that lift his darkest pixels to a cold mid grey
	float veil = fbm(px / mist_size + vec2(-t * 0.35, t * 0.2)) - 0.5;
	if (nw >= 4 && veil * mist * 2.5 > bayer(px + crawl.yx + vec2(2.0, 1.0))) {
		nw = 3;
	}
	if (st == 0 && in_keep) {
		nw = 0;
	}
	// where he is darkest the haze eats at him: pixels flicker out into the void
	float eat = fbm(px / 4.0 + vec2(t * 0.5, -t * 1.6));
	if (nw >= 6 && eat > 1.0 - fray) {
		return vec4(0.0);
	}
	return vec4(RAMP[nw] * cold, 1.0);
}

void fragment() {
	vec2 tps = TEXTURE_PIXEL_SIZE;
	vec2 size = 1.0 / tps;
	float frame = floor(TIME * fps);
	float t = frame / fps;
	// where in the art (in art pixels, not yet whole) this screen pixel is, magnified about the grin
	vec2 f = (zoom_centre + (UV - zoom_centre) / max(zoom, 0.01)) * size;
	// Four looks inside the screen pixel: at any size (he grows, the focus scales him) an art pixel
	// that only partly covers this screen pixel blends in, so the art keeps even pixels instead of
	// some rows and columns coming out doubled.
	vec2 q = fwidth(f) * 0.25;
	vec2 p0 = floor(f + vec2(-q.x, -q.y));
	vec2 p1 = floor(f + vec2(q.x, -q.y));
	vec2 p2 = floor(f + vec2(-q.x, q.y));
	vec2 p3 = floor(f + vec2(q.x, q.y));
	vec4 c0 = texel(TEXTURE, p0, tps, size, frame, t);
	vec4 c1 = p1 == p0 ? c0 : texel(TEXTURE, p1, tps, size, frame, t);
	vec4 c2 = p2 == p0 ? c0 : texel(TEXTURE, p2, tps, size, frame, t);
	vec4 c3 = p3 == p0 ? c0 : (p3 == p1 ? c1 : (p3 == p2 ? c2 : texel(TEXTURE, p3, tps, size, frame, t)));
	float alpha = (c0.a + c1.a + c2.a + c3.a) * 0.25;
	vec3 rgb = (c0.rgb * c0.a + c1.rgb * c1.a + c2.rgb * c2.a + c3.rgb * c3.a) / max(alpha * 4.0, 0.0001);
	COLOR = vec4(rgb, alpha) * COLOR;
}
