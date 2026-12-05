shader_type spatial;
// Back faces are drawn so the cut-open model looks solid (see FOG_REVEAL).
render_mode blend_mix, depth_draw_opaque, cull_disabled, diffuse_burley, specular_schlick_ggx;

#define FOG_REVEAL
#include "res://shaders/fogged_lit.gdshaderinc"
