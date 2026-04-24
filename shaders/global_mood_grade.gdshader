shader_type canvas_item;
render_mode unshaded;

uniform sampler2D screen_tex : hint_screen_texture, repeat_disable, filter_linear;

uniform vec3 shadow_tint = vec3(0.75, 0.82, 1.05);
uniform vec3 mid_tint = vec3(1.0, 0.97, 1.04);
uniform vec3 highlight_tint = vec3(0.96, 1.04, 1.08);
uniform float contrast : hint_range(0.8, 1.35) = 1.08;
uniform float saturation : hint_range(0.6, 1.4) = 0.92;
uniform float lift : hint_range(-0.08, 0.08) = -0.012;
uniform float gain : hint_range(0.85, 1.25) = 1.03;

uniform float vignette_strength : hint_range(0.0, 0.75) = 0.22;
uniform float vignette_feather : hint_range(0.2, 1.8) = 0.9;
uniform float grain_strength : hint_range(0.0, 0.08) = 0.018;

float hash12(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453123);
}

vec3 apply_saturation(vec3 c, float sat) {
	float luma = dot(c, vec3(0.2126, 0.7152, 0.0722));
	return mix(vec3(luma), c, sat);
}

void fragment() {
	vec3 col = texture(screen_tex, SCREEN_UV).rgb;
	float l = dot(col, vec3(0.2126, 0.7152, 0.0722));
	vec3 tint = mix(shadow_tint, mid_tint, smoothstep(0.12, 0.56, l));
	tint = mix(tint, highlight_tint, smoothstep(0.6, 1.0, l));
	col *= tint;
	col = (col - 0.5) * contrast + 0.5;
	col = (col + lift) * gain;
	col = apply_saturation(col, saturation);

	vec2 p = SCREEN_UV * 2.0 - 1.0;
	float vignette = 1.0 - smoothstep(vignette_feather, 1.25, length(p));
	col *= mix(1.0 - vignette_strength, 1.0, vignette);

	float grain = hash12(floor((SCREEN_UV + vec2(TIME * 0.07, TIME * 0.03)) * vec2(960.0, 540.0))) - 0.5;
	col += grain * grain_strength;
	COLOR = vec4(clamp(col, 0.0, 1.0), 1.0);
}
