shader_type canvas_item;
render_mode blend_mix, unshaded;

uniform vec3 building_dark : source_color = vec3(0.012, 0.01, 0.04);
uniform vec3 rim_cyan : source_color = vec3(0.08, 0.55, 0.65);
uniform vec3 rim_magenta : source_color = vec3(0.55, 0.1, 0.5);

void fragment() {
	vec2 uv = UV;
	float bottom = smoothstep(0.38, 0.68, uv.y);
	if (bottom < 0.01) {
		COLOR = vec4(0.0);
	} else {
		float mask = 0.0;
		float win_glow = 0.0;
		for (float i = 0.0; i < 26.0; i++) {
			float fi = i * 1.718;
			float x0 = fract(fi * 0.173) * 0.92 + 0.04;
			float w = 0.016 + fract(fi * 0.511) * 0.052;
			float h = 0.1 + fract(fi * 0.389) * 0.4;
			float left = x0 - w * 0.5;
			if (uv.x >= left && uv.x <= left + w && uv.y >= 1.0 - h) {
				mask = max(mask, 1.0);
				float wy = (uv.y - (1.0 - h)) / max(h, 0.001);
				float wx = (uv.x - left) / max(w, 0.001);
				if (fract(wx * 6.0 + fi) > 0.62 && fract(wy * 9.0) > 0.52) {
					win_glow += 0.1 * (0.4 + 0.6 * sin(TIME * 2.2 + fi));
				}
			}
		}
		vec3 col = building_dark * mask * bottom;
		vec3 neon_mix = mix(rim_cyan, rim_magenta, fract(uv.x * 3.7 + uv.y * 1.3));
		col += neon_mix * win_glow * bottom * mask;
		COLOR = vec4(col, mask * bottom * 0.94);
	}
}
