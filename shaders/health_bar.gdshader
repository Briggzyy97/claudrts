shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, depth_test_disabled, cull_disabled, shadows_disabled, fog_disabled;
// Billboarded health bar on a unit quad: dark backing + border, fill = UV.x < ratio.
// Width comes from the node's x scale; ratio / colour are per-instance.

instance uniform float ratio = 1.0;
instance uniform vec4 fill_color : source_color = vec4(0.3, 0.9, 0.3, 1.0);
uniform vec4 back_color : source_color = vec4(0.05, 0.05, 0.06, 0.85);
uniform float bar_height = 0.17;

void vertex() {
	float w = length(MODEL_MATRIX[0].xyz);
	vec3 local = vec3(VERTEX.x * w, VERTEX.y * bar_height, 0.0);
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
	VERTEX = local;
	MODELVIEW_NORMAL_MATRIX = mat3(MODELVIEW_MATRIX);
}

void fragment() {
	// Border: ~1/8 of the bar height on every side.
	vec2 d = min(UV, 1.0 - UV);
	float border_y = 0.18;
	float border_x = border_y * 0.14 / max(length(MODEL_MATRIX[0].xyz), 0.1);
	bool inner = d.x > border_x && d.y > border_y;
	float u = (UV.x - border_x) / max(1.0 - 2.0 * border_x, 0.001);
	vec4 c = back_color;
	if (inner && u <= ratio) {
		// Slight vertical sheen keeps it from looking flat.
		c = vec4(fill_color.rgb * mix(0.8, 1.15, UV.y < 0.5 ? 1.0 : 0.0), 1.0);
	}
	ALBEDO = c.rgb;
	ALPHA = c.a;
}
