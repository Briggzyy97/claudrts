// Unshaded effect material (bolts, particles, capture rings) with fog of war:
// colour = COLOR * tint, dimmed by fog_brightness and faded out where the tile
// is not currently visible (explored ground ~0.5, unexplored 0).
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never;

#include "res://shaders/fogged.gdshaderinc"

uniform vec4 tint : source_color = vec4(1.0);
uniform float energy = 1.0;  // > 1 lets bright sparks catch the glow
uniform float pulse = 0.0;  // > 0: alpha pulses at this angular speed (rad/s)

void fragment() {
	vec3 wp = fog_world_pos(INV_VIEW_MATRIX, VERTEX);
	float f = fog_at(wp.xz);
	vec4 c = COLOR * tint;
	float a = c.a * smoothstep(0.6, 0.85, f);
	if (pulse > 0.0) {
		a *= 0.55 + 0.45 * sin(TIME * pulse);
	}
	ALBEDO = c.rgb * energy * fog_brightness(f);
	ALPHA = a;
	FOG = fog_haze(VERTEX, f);
}
