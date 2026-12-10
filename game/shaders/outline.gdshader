shader_type spatial;
// 反向外壳描边（Inverted Hull）。宽度随相机距离略微补偿，远处不至于过粗或消失。
render_mode unshaded, cull_front, depth_draw_opaque;

uniform vec4 outline_color : source_color = vec4(0.12, 0.1, 0.12, 1.0);
uniform float outline_width = 0.012;
uniform float max_width = 0.06;

void vertex() {
	vec4 world = MODEL_MATRIX * vec4(VERTEX, 1.0);
	float dist = length(CAMERA_POSITION_WORLD - world.xyz);
	float w = min(outline_width * clamp(dist * 0.12, 1.0, 6.0), max_width);
	// 将世界空间宽度换算回模型空间，避免缩放物体描边失真
	float scale = length(MODEL_MATRIX[0].xyz);
	VERTEX += NORMAL * (w / max(scale, 0.001));
}

void fragment() {
	ALBEDO = outline_color.rgb;
}
