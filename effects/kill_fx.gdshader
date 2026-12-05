// The kick on the whole screen when someone dies: a faint warm flash and the edges pulsing dark red. Drawn over the level, under the HUD (effects/level_fx.gd).
shader_type canvas_item;

uniform sampler2D screen_tex : hint_screen_texture, filter_nearest;
uniform float flash : hint_range(0.0, 1.0) = 0.0;
uniform vec3 flash_col : source_color = vec3(1.0, 0.86, 0.55);
uniform float vignette : hint_range(0.0, 1.0) = 0.0;
uniform vec3 vignette_col : source_color = vec3(0.28, 0.03, 0.04);

void fragment() {
	vec2 uv = SCREEN_UV;
	vec3 col = texture(screen_tex, uv).rgb;
	col += flash_col * flash;
	vec2 q = uv - 0.5;
	q.x *= 1.7778;
	float edge = smoothstep(0.38, 1.0, length(q));
	col = mix(col, vignette_col, edge * vignette);
	COLOR = vec4(col, 1.0);
}
