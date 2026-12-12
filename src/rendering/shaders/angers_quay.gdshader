shader_type spatial;
render_mode cull_disabled;
#include "res://src/rendering/shaders/pbr_common.gdshaderinc"
uniform sampler2D stone : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D stone_normal : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;
uniform bool precast_edge = false;
varying vec3 world_pos;
void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.)).xyz;
	POSITION = pbr_layer_clip(VERTEX, UV2.y, MODELVIEW_MATRIX, PROJECTION_MATRIX);
}
void fragment() {
	vec2 surface_uv = precast_edge ? UV / 1.65 : UV;
	vec3 base = texture(stone, surface_uv).rgb;
	vec3 normal_map = texture(stone_normal,surface_uv).xyz*2.0-1.0;
	vec3 up = normalize((VIEW_MATRIX * vec4(0.,1.,0.,0.)).xyz);
	vec3 dp_x = dFdx(VERTEX);
	vec3 dp_y = dFdy(VERTEX);
	vec3 surface_up = normalize(cross(dp_y, dp_x));
	// A plumb face has almost zero vertical component. Flipping its
	// derivative normal by that sign makes subpixel rounding visible.
	if (!precast_edge && dot(up,surface_up)<0.0) surface_up = -surface_up;
	vec2 du = dFdx(surface_uv);
	vec2 dv = dFdy(surface_uv);
	vec3 t = cross(dp_y,surface_up)*du.x+cross(surface_up,dp_x)*dv.x;
	vec3 b = cross(dp_y,surface_up)*du.y+cross(surface_up,dp_x)*dv.y;
	float inv = inversesqrt(max(max(dot(t,t),dot(b,b)),1e-14));
	NORMAL = normalize(surface_up + 0.33*(t*normal_map.x+b*normal_map.y)*inv);
	float seam;
	if (precast_edge) {
		// Metric joints continue over the bevel and down the front, with
		// a softer contact line where the precast stone meets its base.
		float block = UV.x / .86;
		float footprint = max(fwidth(UV.x), .001);
		float distance_to_joint = (.5 - abs(fract(block)-.5)) * .86;
		seam = (1.-smoothstep(.004 - min(footprint,.003),.005 + footprint,distance_to_joint)) *
			(1.-smoothstep(.045,.15,footprint));
		float block_tint = fract(sin(floor(block)*13.17)*3597.79) - .5;
		float milled_edge = smoothstep(0.0,.045,UV.y);
		base *= vec3(1.05,1.04,1.025) * (.93 + .07*milled_edge - .39*seam +
			.09*block_tint*(1.-smoothstep(.10,.24,footprint)));
	} else {
		// A 5 mm joint stays 5 mm wide at a grazing angle. Integrate its
		// coverage across the pixel before fading into the mean at distance.
		// Derivatives precede the half-course stagger; its discontinuity is
		// a change of row, not a change of texture resolution.
		vec2 metric = UV * 3.8;
		const vec2 size_m = vec2(.66,.44);
		vec2 foot = max(fwidth(metric),vec2(.0003));
		vec2 slab = metric / size_m;
		slab.x += .5 * mod(floor(slab.y),2.);
		vec2 distance_m = (.5 - abs(fract(slab)-.5)) * size_m;
		vec2 half_foot = foot*.5;
		vec2 area = clamp((min(distance_m + half_foot,vec2(.0025)) -
		                   max(distance_m - half_foot,vec2(-.0025))) / foot,vec2(0.),vec2(1.));
		vec2 visible = 1. - smoothstep(size_m*.23,size_m*.65,foot);
		area = mix(vec2(.005)/size_m,area,visible);
		seam = max(area.x,area.y);
		float tint = fract(sin(dot(floor(slab),vec2(13.13,77.32))) * 3597.79) - .5;
		base *= 1. + tint*.048*min(visible.x,visible.y) - seam*.24;

	}
	ROUGHNESS = .85 + seam*.09;
	SPECULAR = .33;
	if (wet + snow > .001) pbr_weather(base,ROUGHNESS,SPECULAR,NORMAL,dot(up,surface_up),.76,1.,world_pos.xz,up,TIME);
	ALBEDO = pbr_albedo(base,OUTPUT_IS_SRGB);
}
