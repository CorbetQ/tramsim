shader_type spatial;
render_mode cull_disabled, specular_disabled;
uniform sampler2D resident_tiles : filter_nearest, repeat_disable;
uniform vec2 first_tile;
uniform sampler2D aerial : source_color, filter_linear_mipmap, repeat_disable;
uniform vec4 aerial_extent;
varying vec2 aerial_uv;
uniform float tile_size = 400.0;
uniform float near_m = 1150.0;
uniform float span_m = 380.0;
varying vec2 tile_position;
varying float horizon_distance;

void vertex() {
	aerial_uv = (VERTEX.xz - aerial_extent.xy) / aerial_extent.zw;
	tile_position = VERTEX.xz / tile_size - first_tile;
	vec3 world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 rel = world - CAMERA_POSITION_WORLD;
	float distance_xz = length(rel.xz);
	horizon_distance = distance_xz;
	if (distance_xz > near_m && PROJECTION_MATRIX[3][3] < 0.5) {
		float shortened = near_m + span_m * (1.0 - exp(-(distance_xz - near_m) / 2500.0));
		world = CAMERA_POSITION_WORLD + rel * (shortened / distance_xz);
		VERTEX = (inverse(MODEL_MATRIX) * vec4(world, 1.0)).xyz;
	}
}

void fragment() {
	ivec2 cell = ivec2(floor(tile_position));
	ivec2 size = textureSize(resident_tiles, 0);
	if (all(greaterThanEqual(cell, ivec2(0))) && all(lessThan(cell, size))) {
		if (texelFetch(resident_tiles, cell, 0).r > 0.5) { discard; }
	}
	ALBEDO = COLOR.rgb * 0.8;
	vec2 rim = min(aerial_uv, 1.0 - aerial_uv);
	// Retain broad IGN colour on the distant relief, beyond street detail.
	float distance_fade = smoothstep(340., 950., horizon_distance);
	float edge_fade = smoothstep(0.0, 0.025, min(rim.x, rim.y));
	ALBEDO = mix(ALBEDO, textureLod(aerial, aerial_uv, 5.).rgb * .78, .21 * edge_fade * distance_fade);
	ROUGHNESS = 1.0;
}
