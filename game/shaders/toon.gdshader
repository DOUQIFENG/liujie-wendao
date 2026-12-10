shader_type spatial;
// 三渲二国风卡通着色 v0.7 高清画质版：
// 三段温润赛璐璐色阶 + 暖阳/冷靛互补光影 + 程序化水墨宣纸微肌理 + 柔和边缘光 + 琉璃/金石高光。
// 严格禁止 instance uniform，保证 Android Vulkan/Mobile 与 OpenGL3 100% 兼容不黑屏。
render_mode ambient_light_disabled;

uniform vec4 albedo : source_color = vec4(1.0);
uniform bool use_vertex_color = false;
uniform vec4 shade_color : source_color = vec4(0.54, 0.60, 0.79, 1.0);
uniform float shade_threshold = 0.05;
uniform float shade_softness = 0.05;
uniform float shadow_receive = 1.0;
uniform float rim_strength = 0.36;
uniform float rim_width = 0.68;
uniform vec4 rim_color : source_color = vec4(1.0, 0.96, 0.88, 1.0);
uniform float emission_strength = 0.0;
uniform float spec_strength = 0.0;
uniform float spec_size = 0.90;
uniform float ink_grain = 0.055;

uniform float hit_flash = 0.0;
uniform vec4 tint_color : source_color = vec4(1.0, 1.0, 1.0, 1.0);

varying vec3 v_world_pos;
varying vec3 v_local_pos;
varying vec3 v_world_norm;

float _brush_grain(vec3 wp) {
	// 轻量化国风宣纸/水墨横笔微肌理（低 ALU，保证手机端 60fps 与三渲二温润质感）
	vec3 q = wp * vec3(1.55, 0.95, 1.55);
	float a = sin(q.x * 1.7 + sin(q.z * 1.3 + q.y * 0.9));
	float b = cos(q.z * 2.3 - sin(q.x * 1.9 - q.y * 1.1));
	return (a * 0.55 + b * 0.45);
}

void vertex() {
	v_local_pos = VERTEX;
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_world_norm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec3 base = albedo.rgb;
	if (use_vertex_color) {
		base *= COLOR.rgb;
	}
	base *= tint_color.rgb;
	// 细腻国风宣纸/石纹笔触变化 + 顶部受天光微微提亮、底部微接触暗角（更有立体体积感）
	if (ink_grain > 0.001 && emission_strength < 0.5) {
		float grain = _brush_grain(v_world_pos * 0.65) * ink_grain;
		float sky_grad = clamp(v_world_norm.y * 0.5 + 0.5, 0.0, 1.0);
		float height_ao = mix(0.91, 1.04, smoothstep(0.0, 2.2, v_local_pos.y));
		float shade_mod = (1.0 + grain) * mix(0.95, 1.04, sky_grad) * height_ao;
		base = clamp(base * shade_mod, vec3(0.0), vec3(1.0));
	}
	base = mix(base, vec3(1.0), clamp(hit_flash, 0.0, 1.0));
	ALBEDO = base;
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
	float rim = 1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	rim = smoothstep(rim_width, rim_width + 0.09, rim) * rim_strength;
	// 边缘光偏向天光受光面，更具动漫逆光通透感
	float sky_rim = mix(0.45, 1.0, clamp(v_world_norm.y * 0.5 + 0.5, 0.0, 1.0));
	EMISSION = base * emission_strength + rim_color.rgb * rim * 0.46 * sky_rim + vec3(hit_flash) * 0.65;
}

void light() {
	float ndl = dot(NORMAL, LIGHT);
	// 三段式国漫赛璐璐色带（冷靛暗部 / 柔暖灰过渡 / 暖阳受光面）
	float band_main = smoothstep(shade_threshold - shade_softness, shade_threshold + shade_softness, ndl);
	float band_mid = smoothstep(shade_threshold - 0.36, shade_threshold - 0.22, ndl);
	float shadow = 1.0;
	if (LIGHT_IS_DIRECTIONAL) {
		shadow = mix(1.0, smoothstep(0.30, 0.54, ATTENUATION), shadow_receive);
	} else {
		band_main *= ATTENUATION;
		band_mid *= ATTENUATION;
	}
	float lit_main = band_main * shadow;
	float lit_mid = band_mid * mix(0.55, 1.0, shadow);
	vec3 mid_tint = mix(shade_color.rgb, vec3(0.90, 0.87, 0.89), 0.48);
	vec3 col = mix(shade_color.rgb, mid_tint, lit_mid);
	col = mix(col, vec3(1.04, 1.01, 0.97), lit_main);
	if (!LIGHT_IS_DIRECTIONAL) {
		col *= ATTENUATION;
	}
	DIFFUSE_LIGHT += col * LIGHT_COLOR / PI;
	if (spec_strength > 0.0) {
		vec3 h = normalize(LIGHT + VIEW);
		float s = smoothstep(spec_size - 0.018, spec_size + 0.018, dot(NORMAL, h)) * lit_main;
		SPECULAR_LIGHT += s * spec_strength * LIGHT_COLOR / PI;
	}
}
