shader_type canvas_item;
render_mode blend_add, unshaded;

uniform float pulse_speed : hint_range(0.0, 6.0) = 2.4;
uniform float stripe_freq : hint_range(4.0, 80.0) = 36.0;
uniform vec4 core_cyan : source_color = vec4(0.25, 1.0, 1.0, 1.0);
uniform vec4 rim_magenta : source_color = vec4(1.0, 0.2, 0.95, 0.75);

void fragment() {
	float u = UV.x;
	float v = abs(UV.y - 0.5) * 2.0;
	float scan = sin(u * stripe_freq - TIME * pulse_speed) * 0.5 + 0.5;
	float plasma = sin(u * stripe_freq * 0.37 + TIME * pulse_speed * 0.6)
		* cos(v * 8.0 + TIME * 1.3) * 0.5 + 0.5;
	float core = 1.0 - smoothstep(0.0, 0.42, v);
	float mid = smoothstep(0.35, 0.55, v) * (1.0 - smoothstep(0.55, 1.0, v));
	float edge = smoothstep(0.62, 1.0, v);
	vec3 col = core_cyan.rgb * core * (0.65 + 0.35 * scan + 0.2 * plasma);
	col += mix(core_cyan.rgb, rim_magenta.rgb, 0.55) * mid * (0.4 + 0.5 * plasma);
	col += rim_magenta.rgb * edge * 0.85;
	float a = clamp(core * 0.95 + mid * 0.5 + edge * 0.45, 0.0, 1.0) * COLOR.a;
	COLOR = vec4(col, a);
}
