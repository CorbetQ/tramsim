shader_type spatial;
render_mode cull_back;
#include "res://src/rendering/shaders/pbr_common.gdshaderinc"

uniform sampler2D finish_texture : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D court_plan : repeat_disable, filter_linear_mipmap;
uniform bool use_court_plan = false;
uniform vec2 tile_metres = vec2(3.0);
uniform float relief : hint_range(0.0, 0.12) = 0.018;

varying vec3 world_position;
varying float upward;

void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	upward = (MODEL_NORMAL_MATRIX * NORMAL).y;
}

void fragment() {
	vec2 tiled = UV / tile_metres;
	vec3 sediment = texture(finish_texture, tiled).rgb;
	vec3 color = sediment;
	if (use_court_plan && upward > 0.9) {
		// Metric UVs are the projected city coordinates of the original survey.
		vec2 site_uv = (UV - vec2(-600.0, -3030.0)) / vec2(300.0, 270.0);
		color = texture(court_plan, site_uv).rgb * (0.72 + dot(sediment, vec3(0.16,0.64,0.20)) * 0.47);
	}
	float grain = dot(sediment,vec3(0.25,0.55,0.20));
	vec3 normal_v = NORMAL;
	// Screen derivatives preserve the mortar relief on polygon walls and revolved towers.
	vec3 dx = dFdx(VERTEX), dy = dFdy(VERTEX);
	vec3 across = cross(dy, normal_v), along = cross(normal_v, dx);
	float area = dot(dx, across);
	normal_v = normalize(abs(area) * normal_v - sign(area) * relief * (dFdx(grain) * across + dFdy(grain) * along) + normal_v*1e-8);
	float rough = mix(0.97, 0.80, grain);
	float spec = 0.22;
	pbr_weather(color, rough, spec, normal_v, upward, 0.88, 0.0, world_position.xz, mat3(VIEW_MATRIX) * vec3(0.0,1.0,0.0), TIME);
	ALBEDO = pbr_albedo(color, OUTPUT_IS_SRGB);
	ROUGHNESS = rough;
	SPECULAR = spec;
	NORMAL = normal_v;
}
