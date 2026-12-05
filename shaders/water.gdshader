shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back;
// Animated water surface: one merged mesh, vertex colour R = shore distance
// (0 at a land edge .. 1 at >= 2 tiles from land). No screen/depth textures.
#include "res://shaders/fogged.gdshaderinc"

uniform vec3 shallow_color : source_color = vec3(0.20, 0.42, 0.43);
uniform vec3 deep_color : source_color = vec3(0.07, 0.20, 0.26);
const float AMP = 0.02;

varying float v_shore;
varying vec3 v_world;

// Two summed travelling sine waves; returns height in .x and the gradient in .yz.
vec3 wave(vec2 p, float t) {
	vec2 k1 = vec2(1.7, 0.9);
	vec2 k2 = vec2(-1.1, 2.3);
	float a1 = dot(p, k1) + t * 1.3;
	float a2 = dot(p, k2) + t * 1.9;
	float h = AMP * (sin(a1) + sin(a2)) * 0.5;
	vec2 g = AMP * 0.5 * (cos(a1) * k1 + cos(a2) * k2);
	return vec3(h, g);
}

void vertex() {
	v_shore = COLOR.r;
	vec3 w = wave(VERTEX.xz, TIME);
	VERTEX.y += w.x;
	NORMAL = normalize(vec3(-w.y, 1.0, -w.z));
	v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float shore = clamp(v_shore, 0.0, 1.0);
	vec3 base = mix(shallow_color, deep_color, smoothstep(0.0, 0.6, shore));
	// Foam: a solid rim plus stripes that drift toward the bank.
	float stripe = step(0.6, fract(shore * 9.0 - TIME * 0.35 + fog_value_noise(v_world.xz * 1.5) * 0.6));
	float band = 1.0 - smoothstep(0.08, 0.12, shore);
	float foam = clamp(band * stripe + (1.0 - smoothstep(0.03, 0.04, shore)), 0.0, 1.0);
	float fres = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 4.0);
	base = mix(base, vec3(0.55, 0.65, 0.65), foam * 0.6);
	base = mix(base, vec3(0.2, 0.32, 0.38), fres * 0.2);
	float f = fog_at(v_world.xz);
	ALBEDO = fog_apply(base, f);
	ROUGHNESS = 0.15;
	METALLIC = 0.0;
	SPECULAR = 0.35 * fog_brightness(f);
	EMISSION = fog_uncharted_emission(f, v_world.xz);
	ALPHA = mix(0.88, 1.0, max(shore, foam));
	FOG = fog_haze(VERTEX, f);
}
