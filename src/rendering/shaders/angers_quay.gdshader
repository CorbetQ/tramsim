shader_type spatial;
render_mode cull_disabled;
#include "res://src/rendering/shaders/pbr_common.gdshaderinc"
uniform sampler2D stone : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D stone_normal : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;
varying vec3 world_pos;
void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.)).xyz;
	POSITION = pbr_layer_clip(VERTEX, UV2.y, MODELVIEW_MATRIX, PROJECTION_MATRIX);
}
void fragment() {
	vec3 base = texture(stone, UV).rgb;
	vec3 normal_map = texture(stone_normal,UV).xyz*2.0-1.0;
	vec3 up = normalize((VIEW_MATRIX * vec4(0.,1.,0.,0.)).xyz);
	vec3 dp_x = dFdx(VERTEX);
	vec3 dp_y = dFdy(VERTEX);
	vec3 surface_up = normalize(cross(dp_y, dp_x));
	if (dot(up,surface_up)<0.0) surface_up = -surface_up;
	vec2 du = dFdx(UV);
	vec2 dv = dFdy(UV);
	vec3 t = cross(dp_y,surface_up)*du.x+cross(surface_up,dp_x)*dv.x;
	vec3 b = cross(dp_y,surface_up)*du.y+cross(surface_up,dp_x)*dv.y;
	float inv = inversesqrt(max(max(dot(t,t),dot(b,b)),1e-14));
	NORMAL = normalize(surface_up + 0.33*(t*normal_map.x+b*normal_map.y)*inv);
	ROUGHNESS = .87; SPECULAR = .36;
	if (wet + snow > .001) pbr_weather(base,ROUGHNESS,SPECULAR,NORMAL,1.,.76,1.,world_pos.xz,up,TIME);
	ALBEDO = pbr_albedo(base,OUTPUT_IS_SRGB);
}
