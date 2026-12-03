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
	float stud = 1.0 - smoothstep(0.14 - min(footprint,0.12), 0.14 + max(footprint,0.001), length(pos));
	stud = mix(stud, 0.062, smoothstep(0.12,0.65,footprint));
	ALBEDO = mix(vec3(0.19,0.20,0.195), vec3(0.35,0.36,0.34), stud);
	ROUGHNESS = mix(0.88,0.65,stud);
	SPECULAR = 0.32;
	if (wet + snow > 0.001) {
		pbr_weather(ALBEDO, ROUGHNESS, SPECULAR, NORMAL, 1.0, 0.74, 1.0, world_pos.xz, normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz), TIME);
	}
	ALBEDO = pbr_albedo(ALBEDO, OUTPUT_IS_SRGB);
}
