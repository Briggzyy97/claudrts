shader_type spatial;
render_mode blend_mix, depth_draw_always, cull_back, diffuse_burley, specular_schlick_ggx;

#define FOG_SCAFFOLD
#include "res://shaders/fogged_lit.gdshaderinc"
