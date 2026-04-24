shader_type canvas_item;
render_mode blend_mix, unshaded;

uniform vec4 deep1 : source_color = vec4(0.028, 0.022, 0.055, 1.0);
uniform vec4 deep2 : source_color = vec4(0.055, 0.042, 0.1, 1.0);
uniform vec4 band_cyan : source_color = vec4(0.05, 0.35, 0.48, 0.22);
uniform vec4 band_magenta : source_color = vec4(0.42, 0.06, 0.38, 0.18);
uniform vec4 accent : source_color = vec4(0.15, 0.75, 0.9, 0.1);

void fragment() {
	vec2 uv = UV;
	float t = TIME * 0.85;
	float flow = sin(uv.x * 5.0 + t * 0.12) * cos(uv.y * 3.5 - t * 0.18);
	float n = sin(uv.x * 6.5 + t * 0.15) * 0.5 + 0.5;
	float m = sin(uv.y * 4.2 - t * 0.2) * 0.5 + 0.5;
	vec3 base = mix(deep1.rgb, deep2.rgb, uv.y + flow * 0.05);
	vec3 glow = mix(band_cyan.rgb, band_magenta.rgb, n * m);
	float v = sin(uv.x * 11.0 + uv.y * 7.0 + t * 0.4) * 0.5 + 0.5;
	float sheen = pow(max(0.0, sin(uv.x * 18.0 + uv.y * 12.0 + t * 0.45)), 10.0);
	vec3 hi = accent.rgb * (0.35 + 0.65 * sheen);
	COLOR.rgb = base + glow * (0.12 + 0.22 * v) + hi;
	COLOR.a = 1.0;
}
