// The real world's light (ui/ending/real_grade.gd): cold, flat, clinical white over everything,
// and only the blood keeps its colour, a deep saturated red. Reads the screen under it.
shader_type canvas_item;

uniform sampler2D screen : hint_screen_texture, filter_nearest;
uniform float amount : hint_range(0.0, 1.0) = 1.0;
// How much of the original colour stays outside the blood.
uniform float keep_colour = 0.5;
uniform vec3 cold = vec3(0.9, 0.97, 1.06);
uniform float brightness = 1.0;

void fragment() {
	vec3 c = texture(screen, SCREEN_UV).rgb;
	float lum = dot(c, vec3(0.299, 0.587, 0.114));
	// blood: much redder than it is green or blue (skin is only a little)
	float ratio = c.r / max(max(c.g, c.b), 0.02);
	float redness = smoothstep(1.9, 3.2, ratio) * smoothstep(0.04, 0.14, c.r);
	vec3 clinical = mix(vec3(lum) * cold, c, keep_colour) * brightness;
	vec3 blood = vec3(min(c.r * 1.55 + 0.05, 1.0), c.g * 0.35, c.b * 0.4);
	vec3 graded = mix(clinical, blood, redness);
	COLOR = vec4(mix(c, graded, amount), 1.0);
}
