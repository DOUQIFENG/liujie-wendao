shader_type spatial;
// 风格化水面：深浅渐变 + 岸边泡沫 + 卡通高光条纹。
render_mode blend_mix, depth_draw_opaque, cull_back, specular_disabled;

uniform vec4 shallow_color : source_color = vec4(0.45, 0.82, 0.82, 0.75);
uniform vec4 deep_color : source_color = vec4(0.12, 0.36, 0.52, 0.92);
uniform vec4 foam_color : source_color = vec4(0.95, 0.98, 1.0, 1.0);
uniform float depth_range = 3.0;
uniform float foam_width = 0.45;
uniform sampler2D depth_tex : hint_depth_texture, filter_linear_mipmap;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float noise(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), u.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), u.x), u.y);
}

void vertex() {
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	VERTEX.y += sin(w.x * 0.35 + TIME * 1.2) * 0.05 + cos(w.z * 0.3 + TIME) * 0.05;
}

void fragment() {
	float depth = textureLod(depth_tex, SCREEN_UV, 0.0).r;
	vec4 ndc = vec4(SCREEN_UV * 2.0 - 1.0, depth, 1.0);
	vec4 view = INV_PROJECTION_MATRIX * ndc;
	view.xyz /= view.w;
	float scene_depth = -view.z;
	float water_depth = scene_depth - (-VERTEX.z);
	float t = clamp(water_depth / depth_range, 0.0, 1.0);
	vec4 col = mix(shallow_color, deep_color, t);
	vec3 w = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float n = noise(w.xz * 0.6 + vec2(TIME * 0.25, TIME * 0.1));
	float foam = step(water_depth, foam_width + n * 0.35);
	float streak = step(0.82, noise(w.xz * vec2(0.25, 1.4) + vec2(TIME * 0.15, 0.0)));
	vec3 c = mix(col.rgb, foam_color.rgb, max(foam, streak * 0.55));
	ALBEDO = c;
	ALPHA = max(col.a, foam);
	ROUGHNESS = 1.0;
	EMISSION = c * 0.12;
}
