shader_type spatial;
// 三渲二国风卡通着色 v0.6：三段温润赛璐璐色阶 + 程序化微水墨笔触肌理 + 柔和边缘光 + 可选自发光。
// 严格禁止 instance uniform，保证 Android Vulkan/Mobile 与 OpenGL3 100% 兼容不黑屏。
render_mode ambient_light_disabled;

uniform vec4 albedo : source_color = vec4(1.0);
uniform bool use_vertex_color = false;
uniform vec4 shade_color : source_color = vec4(0.58, 0.63, 0.80, 1.0);
uniform float shade_threshold = 0.06;
uniform float shade_softness = 0.04;
uniform float shadow_receive = 1.0;
uniform float rim_strength = 0.34;
uniform float rim_width = 0.70;
uniform vec4 rim_color : source_color = vec4(1.0, 0.96, 0.88, 1.0);
uniform float emission_strength = 0.0;
uniform float spec_strength = 0.0;
uniform float spec_size = 0.91;
uniform float ink_grain = 0.045;

uniform float hit_flash = 0.0;
uniform vec4 tint_color : source_color = vec4(1.0, 1.0, 1.0, 1.0);

varying vec3 v_world_pos;

float _brush_grain(vec3 wp) {
	// 轻量化国风宣纸/水墨横笔微肌理（低 ALU，保证手机端 60fps 与三渲二温润质感）
	vec3 q = wp * vec3(1.45, 0.85, 1.45);
	float a = sin(q.x * 1.7 + sin(q.z * 1.3 + q.y * 0.9));
	float b = cos(q.z * 2.3 - sin(q.x * 1.9 - q.y * 1.1));
	return (a * 0.55 + b * 0.45);
}

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec3 base = albedo.rgb;
	if (use_vertex_color) {
		base *= COLOR.rgb;
	}
	base *= tint_color.rgb;
	// 细腻国风宣纸/石纹笔触变化（对自发光和极暗材质弱化）
	if (ink_grain > 0.001 && emission_strength < 0.5) {
		float grain = _brush_grain(v_world_pos * 0.6) * ink_grain;
		base = clamp(base * (1.0 + grain), vec3(0.0), vec3(1.0));
	}
	base = mix(base, vec3(1.0), clamp(hit_flash, 0.0, 1.0));
	ALBEDO = base;
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
	float rim = 1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	rim = smoothstep(rim_width, rim_width + 0.08, rim) * rim_strength;
	EMISSION = base * emission_strength + rim_color.rgb * rim * 0.40 + vec3(hit_flash) * 0.65;
}

void light() {
	float ndl = dot(NORMAL, LIGHT);
	// 三段式赛璐璐色带（暗部 / 过渡暖灰 / 亮部），画面更有国漫层次感
	float band_main = smoothstep(shade_threshold - shade_softness, shade_threshold + shade_softness, ndl);
	float band_mid = smoothstep(shade_threshold - 0.34, shade_threshold - 0.24, ndl);
	float shadow = 1.0;
	if (LIGHT_IS_DIRECTIONAL) {
		shadow = mix(1.0, smoothstep(0.32, 0.54, ATTENUATION), shadow_receive);
	} else {
		band_main *= ATTENUATION;
		band_mid *= ATTENUATION;
	}
	float lit_main = band_main * shadow;
	float lit_mid = band_mid * mix(0.55, 1.0, shadow);
	vec3 mid_tint = mix(shade_color.rgb, vec3(0.88, 0.87, 0.90), 0.45);
	vec3 col = mix(shade_color.rgb, mid_tint, lit_mid);
	col = mix(col, vec3(1.0), lit_main);
	if (!LIGHT_IS_DIRECTIONAL) {
		col *= ATTENUATION;
	}
	DIFFUSE_LIGHT += col * LIGHT_COLOR / PI;
	if (spec_strength > 0.0) {
		vec3 h = normalize(LIGHT + VIEW);
		float s = smoothstep(spec_size - 0.015, spec_size + 0.015, dot(NORMAL, h)) * lit_main;
		SPECULAR_LIGHT += s * spec_strength * LIGHT_COLOR / PI;
	}
}
