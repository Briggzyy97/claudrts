// Body of the fogged lit materials (ground, water, rubble, ruins, entities).
// Albedo = albedo_color, optionally times the (sRGB) vertex / instance colour.
// With use_team_mask, vertex alpha selects how much the part takes team_color.
#include "res://shaders/fogged.gdshaderinc"

uniform vec4 albedo_color : source_color = vec4(1.0);
uniform vec4 team_color : source_color = vec4(1.0);
uniform bool use_vertex_color = false;
uniform bool use_team_mask = false;
uniform float roughness : hint_range(0.0, 1.0) = 0.8;
uniform float metallic : hint_range(0.0, 1.0) = 0.0;
uniform float specular : hint_range(0.0, 1.0) = 0.5;
uniform vec4 emission_color : source_color = vec4(0.0, 0.0, 0.0, 1.0);
uniform float emission_energy = 0.0;
#ifdef FOG_REVEAL
// Construction reveal: everything above reveal_height (model-space metres, set
// per instance) is cut away; a thin band below the cut and the exposed inside
// (back faces) show a light team tint, so the model reads as a solid being built.
instance uniform float reveal_height = 1000.0;
uniform float reveal_band = 0.0625;
uniform float reveal_lighten : hint_range(0.0, 1.0) = 0.45;
varying float v_model_y;
#endif

void vertex() {
#ifdef FOG_REVEAL
	v_model_y = VERTEX.y;
	// Lift the base 1 cm so the bottom faces (seen from inside the cut) don't
	// z-fight with the ground.
	if (VERTEX.y < 0.001) {
		VERTEX.y += 0.01;
	}
#endif
	if (use_vertex_color && !OUTPUT_IS_SRGB) {
		COLOR.rgb = mix(pow((COLOR.rgb + vec3(0.055)) * (1.0 / (1.0 + 0.055)), vec3(2.4)), COLOR.rgb * (1.0 / 12.92), lessThan(COLOR.rgb, vec3(0.04045)));
	}
}

void fragment() {
	vec3 base = albedo_color.rgb;
	if (use_vertex_color) {
		vec3 vc = COLOR.rgb;
		if (use_team_mask) {
			vc = mix(vc, vc * team_color.rgb, COLOR.a);
		}
		base *= vc;
	}
#ifdef FOG_REVEAL
	if (v_model_y > reveal_height) {
		discard;
	}
	vec3 tint = mix(team_color.rgb, vec3(1.0), reveal_lighten);
	if (!FRONT_FACING) {
		base = tint * 0.85;
		NORMAL = (VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz;
	} else if (v_model_y > reveal_height - reveal_band) {
		base = tint;
	}
#endif
	vec3 wp = fog_world_pos(INV_VIEW_MATRIX, VERTEX);
	float f = fog_at(wp.xz);
	ALBEDO = fog_apply(base, f);
	ROUGHNESS = roughness;
	METALLIC = metallic;
	SPECULAR = specular * fog_brightness(f);
	EMISSION = emission_color.rgb * emission_energy * fog_brightness(f) + fog_uncharted_emission(f, wp.xz);
	FOG = fog_haze(VERTEX, f);
}
