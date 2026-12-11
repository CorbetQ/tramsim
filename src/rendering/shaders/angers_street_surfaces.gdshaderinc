// Both the street and the highest face of the tramway read these metric,
// offline-drawn footprints. The index is nearest-filtered, the mask is linear.
uniform bool angers_city = false;
uniform sampler2D street_asphalt : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D rail_detail_atlas : repeat_disable, filter_linear_mipmap_anisotropic;
uniform sampler2D street_index : repeat_disable, filter_nearest, hint_default_black;
uniform sampler2D street_coverage : repeat_disable, filter_linear, hint_default_black;
uniform vec2 street_first_cell;
uniform vec4 street_grid; // cell m, padding m, slot px, px/m
uniform vec3 angers_to_city = vec3(0.0, 0.0, 1.0);

vec2 angers_city_xz(vec2 world_xz) {
	return (world_xz - angers_to_city.xy) / vec2(angers_to_city.z, 1.0);
}

vec4 angers_street_coverage(vec2 point) {
	vec2 cell = floor(point / street_grid.x);
	ivec2 address = ivec2(cell - street_first_cell);
	ivec2 size = textureSize(street_index, 0);
	if (any(lessThan(address, ivec2(0))) || any(greaterThanEqual(address, size))) {
		return vec4(0.0);
	}
	vec3 slot = texelFetch(street_index, address, 0).rgb;
	if (slot.b < .25) {
		return vec4(0.);
	}
	vec2 pixel = round(slot.rg * 255.) * (street_grid.z * .5);
	float pixels_m = slot.b > .75 ? street_grid.w * .5 : street_grid.w;
	pixel += (point - cell * street_grid.x + street_grid.y) * pixels_m;
	return texture(street_coverage, (pixel + vec2(.5)) / vec2(textureSize(street_coverage, 0)));
}

vec3 angers_drive_surface(vec3 base, vec2 xz, float px) {
	float mottling = (pbr_tnoise(xz*.37) - .5) * .14;
	float repaired = smoothstep(.60, .75, pbr_tnoise(xz*.13) + .18*pbr_tnoise(xz*.81));
	float aggregate = (pbr_tnoise(xz*32.) - .5) * (1.-smoothstep(.012,.065,px));
	return base * (1. + mottling - .11*repaired + aggregate*.16);
}

// Eight seamless swatches, each with a 32-texel guard for mip filtering.
// R/G store fine slope, B stores relative luminance and A stores roughness.
vec4 angers_rail_detail(vec2 uv, vec2 dx, vec2 dy, vec2 tile, float period) {
	const vec2 atlas_px = vec2(1152.,2304.);
	vec2 address = (tile * 576. + 32. + fract(uv / period) * 512.) / atlas_px;
	vec2 per_metre = (512. / period) / atlas_px;
	return textureGrad(rail_detail_atlas, address, dx * per_metre, dy * per_metre);
}

vec4 angers_asphalt_scan(vec2 uv, vec2 dx, vec2 dy, float px) {
	vec4 scan = textureGrad(street_asphalt, uv / 2.2, dx / 2.2, dy / 2.2);
	float detail = 1. - smoothstep(.015,.083,px);
	if (detail > .0) {
		vec4 grain = angers_rail_detail(uv,dx,dy,vec2(1.,0.),.87);
		scan.rg = clamp(scan.rg + (grain.rg-.5)*.62*detail, vec2(0.), vec2(1.));
		scan.b *= 1. + (grain.b*2.-1.)*.73*detail;
		scan.a = mix(scan.a,grain.a,.34*detail);
	}
	return scan;
}

vec3 angers_asphalt_normal(vec4 scan) {
	vec2 xy = (scan.rg * 2. - 1.) * .57;
	return vec3(xy, sqrt(max(1. - dot(xy, xy), .1)));
}
