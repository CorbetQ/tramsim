shader_type spatial;
render_mode cull_disabled;
#include "res://src/rendering/shaders/pbr_common.gdshaderinc"
varying vec3 world_pos;
void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	POSITION = pbr_layer_clip(VERTEX, UV2.y, MODELVIEW_MATRIX, PROJECTION_MATRIX);
}
void fragment() {
	// Metre-based tactile studs set on staggered rows; blend to average
	// reflectance once the diameter drops below a pixel.
	vec2 cell = UV / 0.075;
	vec2 pos = fract(cell + vec2(0.5 * mod(floor(cell.y), 2.0), 0.0)) - 0.5;
	float footprint = max(fwidth(cell.x), fwidth(cell.y));
	float radius = length(pos);
	float stud = 1.0 - smoothstep(0.14 - min(footprint,0.12), 0.14 + max(footprint,0.001), radius);
	stud = mix(stud, 0.062, smoothstep(0.12,0.65,footprint));
	vec3 up = normalize((VIEW_MATRIX * vec4(0.,1.,0.,0.)).xyz);
	vec3 dx = dFdx(VERTEX), dy = dFdy(VERTEX);
	vec3 surface_normal = normalize(cross(dy,dx));
	if (dot(surface_normal,up)<0.) surface_normal = -surface_normal;
	// Reconstruct the slope of each dome in the platform's UV frame. The
	// board faces use either winding depending on the direction of the track.
	vec2 u = dFdx(UV), v = dFdy(UV);
	vec3 along = cross(dy,surface_normal)*u.x + cross(surface_normal,dx)*v.x;
	vec3 across = cross(dy,surface_normal)*u.y + cross(surface_normal,dx)*v.y;
	float slope = (1.-smoothstep(.035,.19,radius)) * (1.-smoothstep(.10,.34,footprint));
	NORMAL = normalize(surface_normal + (along*pos.x+across*pos.y) *
		inversesqrt(max(max(dot(along,along),dot(across,across)),1e-14)) * slope * 4.);
	float weathering = 0.92 + 0.16 * pbr_wn(world_pos.xz * 4.0);
	ALBEDO = mix(vec3(0.25,0.26,0.255), vec3(0.58,0.59,0.565), stud) * weathering;
	ROUGHNESS = mix(0.88,0.65,stud);
	SPECULAR = 0.32;
	if (wet + snow > 0.001) {
		pbr_weather(ALBEDO, ROUGHNESS, SPECULAR, NORMAL, 1.0, 0.74, 1.0, world_pos.xz, up, TIME);
	}
	ALBEDO = pbr_albedo(ALBEDO, OUTPUT_IS_SRGB);
}
