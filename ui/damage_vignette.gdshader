shader_type canvas_item;
render_mode unshaded;

void fragment() {
	vec2 from_center = abs(UV * 2.0 - 1.0);
	float corners = smoothstep(0.56, 1.24, length(from_center));
	float rim = smoothstep(0.68, 1.0, max(from_center.x, from_center.y));
	float opacity = max(corners * 0.86, rim * 0.64);
	vec3 red = mix(vec3(0.84, 0.026, 0.070), vec3(0.38, 0.004, 0.025), corners);
	COLOR = vec4(red, opacity * COLOR.a);
}
