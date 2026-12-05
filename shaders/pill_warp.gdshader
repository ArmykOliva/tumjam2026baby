// The pill kicking in (levels/intro.gd): the screen waves and splits into colours, the colour
// drains into the delusion look (greys, the warm light turning to honey), then it goes white.
shader_type canvas_item;

uniform sampler2D screen_tex : hint_screen_texture, filter_nearest;
// Waves and the colour split.
uniform float warp : hint_range(0.0, 1.0) = 0.0;
// 0 = as drawn, 1 = the delusion look.
uniform float drain : hint_range(0.0, 1.0) = 0.0;
// Fades to this colour.
uniform float fade : hint_range(0.0, 1.0) = 0.0;
uniform vec3 fade_color : source_color = vec3(1.0);
uniform vec3 delusion_dark : source_color = vec3(0.30, 0.30, 0.32);
uniform vec3 delusion_light : source_color = vec3(0.88, 0.88, 0.86);
uniform vec3 honey : source_color = vec3(1.0, 0.72, 0.2);

void fragment() {
	vec2 px = SCREEN_PIXEL_SIZE;
	vec2 cell = floor(SCREEN_UV / px);
	float t = TIME;
	// Rows of two pixels slide sideways, columns bob: whole pixels only.
	float band = floor(cell.y / 2.0);
	float dx = sin(band * 0.21 + t * 5.0) * 5.0 * warp + sin(band * 0.047 - t * 1.7) * 14.0 * warp * warp;
	float dy = sin(cell.x * 0.035 + t * 2.6) * 4.0 * warp * warp;
	vec2 uv = (cell + floor(vec2(dx, dy)) + 0.5) * px;
	float split = floor((1.5 + 2.5 * abs(sin(t * 6.0))) * warp + 0.5);
	vec3 c;
	c.r = texture(screen_tex, uv + vec2(split * px.x, 0.0)).r;
	c.g = texture(screen_tex, uv).g;
	c.b = texture(screen_tex, uv - vec2(split * px.x, split * 0.5 * px.y)).b;

	float lum = dot(c, vec3(0.299, 0.587, 0.114));
	float warmth = clamp((c.r - c.b) * 3.0 - 0.1, 0.0, 1.0) * clamp(lum * 4.0, 0.0, 1.0);
	vec3 grey = mix(delusion_dark, delusion_light, clamp(lum * 1.8, 0.0, 1.0));
	vec3 del = mix(grey, honey * (0.55 + lum * 0.6), warmth);
	c = mix(c, del, drain);
	c = mix(c, fade_color, fade);
	COLOR = vec4(c, 1.0);
}
