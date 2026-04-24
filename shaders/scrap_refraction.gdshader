shader_type canvas_item;
render_mode blend_mix, unshaded;

uniform sampler2D screen_texture : hint_screen_texture, repeat_disable, filter_linear_mipmap;
uniform float shift_strength : hint_range(0.0, 0.06) = 0.015;
uniform float chroma_sep : hint_range(0.0, 0.01) = 0.0022;
uniform float fill_alpha : hint_range(0.0, 1.0) = 0.34;
/// Extra UV warp on damage pulse (set from script).
uniform float pulse_boost : hint_range(0.0, 0.04) = 0.0;

void fragment() {
	vec2 suv = SCREEN_UV;
	float pb = pulse_boost;
	vec2 warble = vec2(
		sin(TIME * 2.45 + dot(suv, vec2(88.0, 61.0))),
		cos(TIME * 2.05 + dot(suv, vec2(69.0, 91.0)))
	) * (shift_strength + pb);
	vec2 off = warble;
	float c = chroma_sep + pb * 0.45;
	vec3 rgb;
	rgb.r = textureLod(screen_texture, suv + off + vec2(c, 0.0), 0.0).r;
	rgb.g = textureLod(screen_texture, suv + off, 0.0).g;
	rgb.b = textureLod(screen_texture, suv + off - vec2(c, 0.0), 0.0).b;
	COLOR = vec4(rgb, fill_alpha);
}
