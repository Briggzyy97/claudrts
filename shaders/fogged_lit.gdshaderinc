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
#ifdef FOG_SCAFFOLD
uniform float scaffold_alpha : hint_range(0.0, 1.0) = 0.5;
uniform float scaffold_lighten : hint_range(0.0, 1.0) = 0.45;
#endif

void vertex() {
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
#ifdef FOG_SCAFFOLD
	// Blueprint look: every part in a light team tint, keeping a little of the
	// parts' own shading so the silhouette still reads.
	float shade = 0.8 + 0.2 * dot(base, vec3(0.299, 0.587, 0.114));
	base = mix(team_color.rgb, vec3(1.0), scaffold_lighten) * shade;
#endif
	vec3 wp = fog_world_pos(INV_VIEW_MATRIX, VERTEX);
	float f = fog_at(wp.xz);
	ALBEDO = fog_apply(base, f);
	ROUGHNESS = roughness;
	METALLIC = metallic;
	SPECULAR = specular * fog_brightness(f);
	EMISSION = emission_color.rgb * emission_energy * fog_brightness(f);
	FOG = fog_haze(VERTEX, f);
#ifdef FOG_SCAFFOLD
	// "Under construction" bands: alternating denser / airier stripes every 0.2 m.
	float band = step(0.5, fract(wp.y * 5.0));
	ALPHA = scaffold_alpha * mix(0.55, 1.15, band);
#endif
}
