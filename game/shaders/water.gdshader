shader_type spatial;
// 风格化水面（兼容 Vulkan / Mobile / OpenGL3 / WebGL）：深浅渐变 + 卡通波纹高光 + 岸边泡沫。
render_mode blend_mix, depth_draw_opaque, cull_back, specular_disabled, ambient_light_disabled;

uniform vec4 shallow_color : source_color = vec4(0.32, 0.76, 0.78, 0.82);
uniform vec4 deep_color : source_color = vec4(0.1, 0.34, 0.52, 0.94);
uniform vec4 foam_color : source_color = vec4(0.92, 0.97, 1.0, 1.0);

varying vec2 local_uv;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float noise(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), u.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), u.x), u.y);
}

void vertex() {
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	VERTEX.y += sin(w.x * 0.35 + TIME * 1.3) * 0.06 + cos(w.z * 0.3 + TIME * 1.1) * 0.06;
	local_uv = UV;
}

void fragment() {
	float edge = length((local_uv - vec2(0.5)) * 2.0);
	vec3 w = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float n1 = noise(w.xz * 0.32 + vec2(TIME * 0.22, TIME * 0.14));
	float n2 = noise(w.xz * 0.16 - vec2(TIME * 0.12, TIME * 0.18));
	float shallow_t = smoothstep(0.28, 0.85, edge + (n1 - 0.5) * 0.25);
	vec4 col = mix(deep_color, shallow_color, shallow_t);
	float streak = step(0.76, noise(w.xz * vec2(0.22, 0.95) + vec2(TIME * 0.18, n2 * 1.2)));
	float rim_foam = smoothstep(0.72, 0.92, edge + n1 * 0.14) * 0.45;
	vec3 c = mix(col.rgb, foam_color.rgb, clamp(max(streak * 0.5, rim_foam), 0.0, 0.75));
	ALBEDO = c;
	ALPHA = col.a;
	ROUGHNESS = 1.0;
	EMISSION = c * 0.14;
}

void light() {
	DIFFUSE_LIGHT += LIGHT_COLOR / PI;
}
