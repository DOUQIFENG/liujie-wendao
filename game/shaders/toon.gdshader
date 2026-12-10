shader_type spatial;
// 三渲二卡通着色：两段色阶 + 冷色阴影 + 边缘光 + 可选自发光。
// 外描边由 outline.gdshader 作为 next_pass 提供。
render_mode ambient_light_disabled;

uniform vec4 albedo : source_color = vec4(1.0);
uniform bool use_vertex_color = false;
uniform vec4 shade_color : source_color = vec4(0.62, 0.66, 0.82, 1.0);
uniform float shade_threshold = 0.05;
uniform float shade_softness = 0.035;
uniform float shadow_receive = 1.0;
uniform float rim_strength = 0.3;
uniform float rim_width = 0.72;
uniform vec4 rim_color : source_color = vec4(1.0, 0.98, 0.92, 1.0);
uniform float emission_strength = 0.0;
uniform float spec_strength = 0.0;
uniform float spec_size = 0.92;

instance uniform float hit_flash = 0.0;
instance uniform vec4 tint_color : source_color = vec4(1.0, 1.0, 1.0, 1.0);

void fragment() {
	vec3 base = albedo.rgb;
	if (use_vertex_color) {
		base *= COLOR.rgb;
	}
	base *= tint_color.rgb;
	base = mix(base, vec3(1.0), clamp(hit_flash, 0.0, 1.0));
	ALBEDO = base;
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
	float rim = 1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	rim = smoothstep(rim_width, rim_width + 0.06, rim) * rim_strength;
	EMISSION = base * emission_strength + rim_color.rgb * rim * 0.35 + vec3(hit_flash) * 0.6;
}

void light() {
	float ndl = dot(NORMAL, LIGHT);
	float band = smoothstep(shade_threshold - shade_softness, shade_threshold + shade_softness, ndl);
	float shadow = 1.0;
	if (LIGHT_IS_DIRECTIONAL) {
		shadow = mix(1.0, smoothstep(0.35, 0.55, ATTENUATION), shadow_receive);
	} else {
		band *= ATTENUATION;
	}
	float lit = band * shadow;
	vec3 col = mix(shade_color.rgb, vec3(1.0), lit);
	if (!LIGHT_IS_DIRECTIONAL) {
		col *= ATTENUATION;
	}
	DIFFUSE_LIGHT += col * LIGHT_COLOR / PI;
	if (spec_strength > 0.0) {
		vec3 h = normalize(LIGHT + VIEW);
		float s = step(spec_size, dot(NORMAL, h)) * lit;
		SPECULAR_LIGHT += s * spec_strength * LIGHT_COLOR / PI;
	}
}
