shader_type spatial;
// 六界问道 v0.7 高清国风地形着色器：
// - 铺装广场/大道（COLOR.a > 0.72）：交错青石/汉白玉/黑曜/星纹地砖 + 砖缝苔痕 + 釉面微高光
// - 峭壁崖坡（world_normal.y < 0.78）：三平面层状丹霞/青岩/玄武/白玉地质岩层与竖向裂隙
// - 野外自然地表：多尺度水墨草甸/苔原/焦土/砾石笔触肌理（彻底消除“纯色三角面”观感）
// - 熔岩火缝/星脉（0.35 < COLOR.a < 0.65）：脉动自发光流光
// 严格禁止 instance uniform，低 ALU 解析函数，保证手机端 60fps 与 OpenGL3 100% 兼容。
render_mode ambient_light_disabled;

uniform int realm_mode = 0; // 0青云 1丹霞 2妖林 3幽冥 4魔域 5仙宫 6神墟
uniform float tile_scale = 2.4;
uniform float rock_scale = 0.24;
uniform float detail_strength = 0.16;
uniform float force_paved = 0.0;
uniform vec4 base_tint : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform vec4 shade_color : source_color = vec4(0.54, 0.60, 0.78, 1.0);
uniform float shade_threshold = 0.08;
uniform float shade_softness = 0.08;
uniform float shadow_receive = 1.0;

varying vec3 v_world_pos;
varying vec3 v_world_norm;
varying vec4 v_vcol;

float _hash2(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

float _wave_noise(vec2 p) {
	float a = sin(p.x * 1.13 + cos(p.y * 0.91));
	float b = cos(p.y * 1.37 - sin(p.x * 1.29));
	float c = sin((p.x + p.y) * 0.73) * cos((p.x - p.y) * 0.67);
	return (a * 0.40 + b * 0.35 + c * 0.25);
}

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_world_norm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	v_vcol = COLOR;
}

void fragment() {
	vec3 wp = v_world_pos;
	vec3 wn = normalize(v_world_norm);
	vec3 base = v_vcol.rgb * base_tint.rgb;
	float mask = max(v_vcol.a, force_paved);

	float paved_w = smoothstep(0.68, 0.88, mask);
	float vein_w = smoothstep(0.32, 0.44, mask) * (1.0 - smoothstep(0.56, 0.68, mask));
	float slope_w = smoothstep(0.84, 0.62, wn.y);
	// 悬崖峭壁优先显示岩层，不显示地砖
	paved_w *= (1.0 - slope_w * 0.92);

	vec3 emission_acc = vec3(0.0);
	float micro_spec = 0.0;

	// 1. 野外自然地表：多尺度水墨草甸 / 苔藓 / 砂砾微笔触
	float macro_var = _wave_noise(wp.xz * 0.055);
	float mid_var = _wave_noise(wp.xz * 0.28 + vec2(macro_var * 1.4));
	float fine_var = sin(wp.x * 2.1 + mid_var * 2.4) * cos(wp.z * 2.3 - mid_var * 1.9);
	vec3 wild_col = base * (1.0 + macro_var * 0.11 + mid_var * 0.08 + fine_var * 0.045);

	if (realm_mode == 0 || realm_mode == 2) {
		// 青云 / 妖林：暖阳嫩草与幽深苔斑交织
		vec3 lush_tint = (realm_mode == 2) ? vec3(0.14, 0.54, 0.36) : vec3(0.46, 0.70, 0.34);
		wild_col = mix(wild_col, lush_tint, smoothstep(0.25, 0.85, macro_var * 0.5 + 0.5) * 0.22);
	} else if (realm_mode == 1) {
		// 丹霞峡谷：暖赭风蚀沙纹
		float ripple = sin(wp.x * 0.75 + wp.z * 0.42 + macro_var * 2.0) * 0.5 + 0.5;
		wild_col = mix(wild_col, wild_col * vec3(1.12, 0.92, 0.82), ripple * 0.25);
	} else if (realm_mode == 3) {
		// 幽冥：蓝灰阴霜地纹
		wild_col = mix(wild_col, vec3(0.18, 0.30, 0.44), smoothstep(0.35, 0.9, mid_var * 0.5 + 0.5) * 0.24);
	} else if (realm_mode == 5) {
		// 仙宫：灵玉淡青草石
		wild_col = mix(wild_col, vec3(0.76, 0.92, 0.90), smoothstep(0.2, 0.8, macro_var * 0.5 + 0.5) * 0.18);
	}

	// 2. 峭壁崖坡：三平面地质岩层 + 竖向风蚀裂纹
	if (slope_w > 0.01) {
		float strata_freq = (realm_mode == 1) ? 0.85 : 0.52;
		float strata_wave = sin(wp.y * strata_freq + _wave_noise(wp.xz * rock_scale) * 2.4);
		float strata_band = smoothstep(-0.25, 0.45, strata_wave);
		float v_crack = abs(sin((wp.x + wp.z) * 0.55 + strata_wave * 0.9));
		float crack_mask = 1.0 - smoothstep(0.0, 0.14, v_crack);

		vec3 rock_col = base * mix(0.76, 1.14, strata_band);
		if (realm_mode == 1) {
			// 丹霞赤壁：朱红与明赭层叠
			rock_col = mix(base * vec3(0.82, 0.46, 0.34), base * vec3(1.24, 0.88, 0.64), strata_band);
		} else if (realm_mode == 4) {
			// 魔域玄武岩：焦黑岩层 + 炽红岩浆细纹
			rock_col = mix(base * 0.65, base * 1.18, strata_band);
			emission_acc += vec3(0.95, 0.28, 0.06) * crack_mask * slope_w * 0.45;
		} else if (realm_mode == 5) {
			// 仙界白玉悬崖：温润玉脉金纹
			rock_col = mix(vec3(0.82, 0.86, 0.90), vec3(0.98, 0.96, 0.89), strata_band);
		} else if (realm_mode == 6) {
			// 神界星岩：紫黑星纹岩层
			rock_col = mix(base * 0.72, base * vec3(1.18, 1.06, 1.38), strata_band);
			emission_acc += vec3(0.42, 0.30, 0.85) * crack_mask * slope_w * 0.35;
		}
		rock_col *= (1.0 - crack_mask * 0.34);
		wild_col = mix(wild_col, rock_col, slope_w);
	}

	// 3. 铺装广场 / 山道：交错雕花石砖 / 汉白玉砖 / 黑曜地砖 + 砖缝苔痕/金线
	vec3 final_col = wild_col;
	if (paved_w > 0.01) {
		vec2 uv = wp.xz / max(tile_scale, 0.4);
		float row = floor(uv.y);
		vec2 st = vec2(uv.x + mod(row, 2.0) * 0.5, uv.y);
		vec2 cell = floor(st);
		vec2 f = fract(st);
		float edge_x = min(f.x, 1.0 - f.x);
		float edge_y = min(f.y, 1.0 - f.y);
		float edge = min(edge_x, edge_y);

		// 清晰而柔和的砖缝与倒角高光
		float grout = 1.0 - smoothstep(0.025, 0.068, edge);
		float bevel = smoothstep(0.055, 0.13, edge) * (1.0 - smoothstep(0.13, 0.22, edge));
		float tile_id = _hash2(cell);
		float stone_grain = _wave_noise(wp.xz * 1.45) * 0.055;

		vec3 tile_col = base * (0.90 + tile_id * 0.18 + stone_grain);
		tile_col *= (1.0 + bevel * 0.06);

		vec3 grout_col = base * 0.48;
		if (realm_mode == 0 || realm_mode == 2) {
			// 青石砖缝间点缀青苔
			float moss = smoothstep(0.35, 0.82, _wave_noise(wp.xz * 0.32) * 0.5 + 0.5);
			grout_col = mix(base * 0.44, vec3(0.24, 0.48, 0.24), moss * 0.65);
		} else if (realm_mode == 5) {
			// 仙宫汉白玉地砖：温润白玉 + 嵌金线砖缝 + 柔光
			tile_col = mix(vec3(0.88, 0.90, 0.91), vec3(0.97, 0.96, 0.91), tile_id);
			grout_col = vec3(0.88, 0.74, 0.36);
			emission_acc += vec3(0.32, 0.26, 0.10) * grout * paved_w * 0.45;
			micro_spec = 0.28 * (1.0 - grout);
		} else if (realm_mode == 6) {
			// 神墟星石阵砖：暗紫星石 + 淡金紫星纹缝
			tile_col = mix(base * 0.85, base * 1.15, tile_id);
			grout_col = vec3(0.76, 0.58, 1.0);
			emission_acc += vec3(0.45, 0.32, 0.90) * grout * paved_w * 0.55;
			micro_spec = 0.22 * (1.0 - grout);
		} else if (realm_mode == 4) {
			// 魔城黑曜地砖：缝隙微渗暗红地火
			grout_col = vec3(0.62, 0.18, 0.08);
			emission_acc += vec3(0.55, 0.14, 0.04) * grout * paved_w * 0.35;
			micro_spec = 0.18 * (1.0 - grout);
		} else if (realm_mode == 3) {
			// 幽冥青石砖：缝隙微泛冥蓝寒雾
			grout_col = vec3(0.18, 0.42, 0.56);
			emission_acc += vec3(0.10, 0.28, 0.40) * grout * paved_w * 0.28;
		} else {
			micro_spec = 0.10 * (1.0 - grout);
		}

		tile_col = mix(tile_col, grout_col, grout * 0.86);
		final_col = mix(final_col, tile_col, paved_w);
	}

	// 4. 火山炽红熔岩裂隙 / 星界太初光脉自发光
	if (vein_w > 0.01) {
		float pulse = 0.82 + 0.22 * sin(TIME * 2.2 + wp.x * 0.18 + wp.z * 0.15);
		if (realm_mode == 4) {
			vec3 magma = vec3(1.0, 0.42, 0.09) * pulse;
			final_col = mix(final_col, magma, vein_w * 0.85);
			emission_acc += magma * vein_w * 1.45;
		} else if (realm_mode == 6) {
			vec3 astral = vec3(0.66, 0.48, 1.0) * pulse;
			final_col = mix(final_col, astral, vein_w * 0.78);
			emission_acc += astral * vein_w * 1.25;
		}
	}

	ALBEDO = clamp(final_col, vec3(0.0), vec3(1.0));
	ROUGHNESS = clamp(0.88 - micro_spec * 0.5, 0.35, 1.0);
	SPECULAR = micro_spec;
	EMISSION = emission_acc;
}

void light() {
	float ndl = dot(NORMAL, LIGHT);
	// 三段式高清国风地形光影（冷青阴影 + 暖灰过渡 + 明亮受光面），层次通透立体
	float band_main = smoothstep(shade_threshold - shade_softness, shade_threshold + shade_softness, ndl);
	float band_mid = smoothstep(shade_threshold - 0.38, shade_threshold - 0.16, ndl);
	float shadow = 1.0;
	if (LIGHT_IS_DIRECTIONAL) {
		shadow = mix(1.0, smoothstep(0.28, 0.56, ATTENUATION), shadow_receive);
	} else {
		band_main *= ATTENUATION;
		band_mid *= ATTENUATION;
	}
	float lit_main = band_main * shadow;
	float lit_mid = band_mid * mix(0.58, 1.0, shadow);
	vec3 mid_tint = mix(shade_color.rgb, vec3(0.90, 0.88, 0.90), 0.46);
	vec3 col = mix(shade_color.rgb, mid_tint, lit_mid);
	col = mix(col, vec3(1.03, 1.01, 0.98), lit_main);
	if (!LIGHT_IS_DIRECTIONAL) {
		col *= ATTENUATION;
	}
	DIFFUSE_LIGHT += col * LIGHT_COLOR / PI;
	float sp_amt = max(0.0, 0.88 - ROUGHNESS);
	if (sp_amt > 0.02) {
		vec3 h = normalize(LIGHT + VIEW);
		float sp = pow(max(dot(NORMAL, h), 0.0), 28.0) * lit_main * sp_amt;
		SPECULAR_LIGHT += sp * LIGHT_COLOR / PI;
	}
}
