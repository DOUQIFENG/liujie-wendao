shader_type spatial;
// 云海：顶点噪声起伏 + 卡通两段明暗，远处融入天色（配合环境雾实现“水墨留白”）。
render_mode cull_disabled, specular_disabled, ambient_light_disabled;

uniform vec4 cloud_light : source_color = vec4(0.98, 0.98, 1.0, 1.0);
uniform vec4 cloud_shade : source_color = vec4(0.68, 0.76, 0.92, 1.0);
uniform vec4 cloud_deep : source_color = vec4(0.56, 0.66, 0.86, 1.0);
uniform float height = 14.0;
uniform float scale = 0.012;
uniform float speed = 0.02;

varying float h;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float noise(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), u.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), u.x), u.y);
}
float fbm(vec2 p) {
	float v = 0.0; float a = 0.5;
	for (int i = 0; i < 5; i++) { v += a * noise(p); p *= 2.03; a *= 0.5; }
	return v;
}
float cloud_h(vec2 xz) {
	float f = fbm(xz * scale + vec2(TIME * speed, TIME * speed * 0.6));
	return pow(smoothstep(0.25, 0.85, f), 1.4);
}

void vertex() {
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float c = cloud_h(w.xz);
	float e = 2.0;
	float cx = cloud_h(w.xz + vec2(e, 0.0));
	float cz = cloud_h(w.xz + vec2(0.0, e));
	VERTEX.y += c * height;
	NORMAL = normalize(vec3((c - cx) * height / e, 1.0, (c - cz) * height / e));
	h = c;
}

void fragment() {
	float crest = smoothstep(0.45, 0.88, h);
	vec3 base = mix(cloud_deep.rgb, cloud_light.rgb, smoothstep(0.0, 0.56, h));
	vec3 gold_rim = vec3(1.0, 0.96, 0.86);
	ALBEDO = mix(base, gold_rim, crest * 0.24);
	ROUGHNESS = 1.0;
	EMISSION = gold_rim * crest * 0.16;
}

void light() {
	float ndl = dot(NORMAL, LIGHT);
	float band_main = smoothstep(0.18, 0.34, ndl);
	float band_mid = smoothstep(-0.22, 0.04, ndl);
	vec3 mid_c = mix(cloud_shade.rgb, vec3(0.94, 0.96, 1.0), 0.5);
	vec3 col = mix(cloud_shade.rgb, mid_c, band_mid);
	col = mix(col, vec3(1.02, 1.0, 0.96), band_main);
	DIFFUSE_LIGHT += col * LIGHT_COLOR / PI;
}
