shader_type canvas_item;
render_mode blend_mix;

uniform float pulse_speed : hint_range(0.0, 6.0) = 1.2;
uniform float shimmer : hint_range(0.0, 0.35) = 0.06;
uniform float uv_displace : hint_range(0.0, 0.06) = 0.0;
uniform float flow_speed : hint_range(-4.0, 4.0) = 0.85;
uniform float noise_strength : hint_range(0.0, 0.28) = 0.08;
uniform float damage_crackle : hint_range(0.0, 1.0) = 0.0;
uniform float hit_flash : hint_range(0.0, 1.0) = 0.0;
uniform vec4 hit_flash_color : source_color = vec4(1.0, 0.85, 0.52, 1.0);
uniform float death_dissolve : hint_range(0.0, 1.0) = 0.0;

float hash12(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453123);
}

void fragment() {
	vec2 flow_uv = UV;
	flow_uv.x += TIME * flow_speed;
	float n0 = hash12(floor(flow_uv * vec2(24.0, 10.0)));
	float n1 = hash12(floor((flow_uv + vec2(0.17, 0.33)) * vec2(18.0, 7.0)));
	float n = mix(n0, n1, 0.5);
	vec2 duv = vec2(
		sin(TIME * 2.1 + UV.y * 12.0 + n * 5.0),
		cos(TIME * 1.65 + UV.x * 9.0 + n * 4.0)
	) * (uv_displace + noise_strength * 0.12);
	vec4 tex = texture(TEXTURE, UV + duv);
	float t = TIME * pulse_speed + UV.x * 5.0 + UV.y * 2.0;
	float w = sin(t) * 0.5 + 0.5;
	float crackle = smoothstep(0.72, 1.0, sin(TIME * 16.0 + UV.x * 31.0 + n * 9.0) * 0.5 + 0.5);
	float crackle_mix = damage_crackle * crackle;
	float dissolve_n = hash12(floor((UV + vec2(TIME * 0.06, 0.0)) * vec2(36.0, 14.0)));
	float alive = 1.0 - step(1.0 - death_dissolve, dissolve_n);
	COLOR = tex;
	COLOR.rgb *= mix(0.94, 1.1, w + n * noise_strength);
	COLOR.rgb += vec3(0.42, 0.28, 0.05) * shimmer * (w + n * 0.2) * tex.a;
	COLOR.rgb = mix(COLOR.rgb, hit_flash_color.rgb, hit_flash * 0.65);
	COLOR.rgb += vec3(0.6, 0.45, 0.18) * crackle_mix * tex.a;
	COLOR.a *= alive;
}
