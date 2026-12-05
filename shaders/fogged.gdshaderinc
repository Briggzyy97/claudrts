// Fog-of-war helpers shared by every world material.
// fog_texture: R8, one texel per tile (255 visible, 128 explored, 0 unexplored),
// set by FogView. fog_map_size: map size in tiles (world metres).
global uniform sampler2D fog_texture : filter_linear, repeat_disable;
global uniform float fog_map_size;
// Distance haze (mirrors the WorldEnvironment depth fog, set by FogView). Fogged
// materials write FOG themselves so the haze is dimmed with the fog of war too;
// otherwise unexplored ground would glow with haze instead of staying dark.
global uniform vec4 fog_haze_color;
global uniform float fog_haze_density;

const float FOG_UNEXPLORED_MUL = 0.08;
const float FOG_EXPLORED_MUL = 0.45;
const float FOG_EXPLORED_SAT = 0.6;

// Soft fog value (0 unexplored .. ~0.5 explored .. 1 visible) at world XZ.
// Five bilinear taps blur the tile grid over ~2.5 tiles so edges read as soft gradients.
float fog_at(vec2 xz) {
	float size = max(fog_map_size, 1.0);
	vec2 uv = xz / size;
	float px = 1.0 / size;
	float f = texture(fog_texture, uv).r * 0.36;
	f += texture(fog_texture, uv + vec2(px, px) * 0.85).r * 0.16;
	f += texture(fog_texture, uv + vec2(-px, px) * 0.85).r * 0.16;
	f += texture(fog_texture, uv + vec2(px, -px) * 0.85).r * 0.16;
	f += texture(fog_texture, uv + vec2(-px, -px) * 0.85).r * 0.16;
	// Everything off the map is unexplored; fade over half a tile at the border.
	vec2 edge = min(xz, vec2(size) - xz);
	f *= smoothstep(-0.5, 0.5, min(edge.x, edge.y));
	return f;
}

// Brightness multiplier: unexplored x0.08, explored x0.45, visible x1, smooth in
// between. The factors are perceptual (as seen on screen), so they are converted
// to linear light here; a linear x0.45 would only look ~30% darker.
float fog_brightness(float f) {
	float lo = mix(FOG_UNEXPLORED_MUL, FOG_EXPLORED_MUL, smoothstep(0.0, 0.5, f));
	return pow(mix(lo, 1.0, smoothstep(0.5, 1.0, f)), 2.2);
}

// Saturation: explored ground is slightly desaturated.
float fog_saturation(float f) {
	return mix(FOG_EXPLORED_SAT, 1.0, smoothstep(0.5, 1.0, f));
}

vec3 fog_apply(vec3 albedo, float f) {
	float lum = dot(albedo, vec3(0.299, 0.587, 0.114));
	return mix(vec3(lum), albedo, fog_saturation(f)) * fog_brightness(f);
}

vec3 fog_world_pos(mat4 inv_view, vec3 view_vertex) {
	return (inv_view * vec4(view_vertex, 1.0)).xyz;
}

// Depth haze for a view-space vertex, dimmed by the fog-of-war value f.
vec4 fog_haze(vec3 view_vertex, float f) {
	float amount = 1.0 - exp(-fog_haze_density * length(view_vertex));
	return vec4(fog_haze_color.rgb * fog_brightness(f), amount);
}
