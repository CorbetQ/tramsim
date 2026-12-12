// Both the street and the highest face of the tramway read these metric,
// offline-drawn footprints. The index is nearest-filtered, the mask is linear.
uniform bool angers_city = false;
uniform sampler2D street_asphalt : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D rail_detail_atlas : repeat_disable, filter_linear_mipmap_anisotropic;
uniform sampler2D paint_groups : repeat_disable, filter_nearest, hint_default_black;
uniform sampler2D road_axes : repeat_disable, filter_linear, hint_default_white;
uniform vec4 road_axis_grid; // city origin in metres, metres per texel, signed component range
uniform sampler2D street_index : repeat_disable, filter_nearest, hint_default_black;
uniform sampler2D street_coverage : repeat_disable, filter_linear, hint_default_black;
uniform vec2 street_first_cell;
uniform vec4 street_grid; // cell m, padding m, slot px, px/m
uniform vec3 angers_to_city = vec3(0.0, 0.0, 1.0);

vec2 angers_city_xz(vec2 world_xz) {
	return (world_xz - angers_to_city.xy) / vec2(angers_to_city.z, 1.0);
}

// A filtered coverage mask locates the edge. Reconstruct the white edge at
// screen resolution so its metric width agrees with the adjacent road decal.
float angers_paint_coverage(float raster, float metres_per_pixel) {
	float half_pixel = clamp(metres_per_pixel*2.,.026,.49);
	return smoothstep(.5-half_pixel,.5+half_pixel,raster);
}

// Source rectangles use the same local centres, angle, pitch and dimensions
// as RoadView's adjoining road mesh. Read them only for a nearby painted
// pixel. The raster fallback also covers individually surveyed bespoke paint.
float angers_vector_paint(ivec2 slot, vec2 local, float raster, float px) {
	float fallback = angers_paint_coverage(raster,px);
	if (raster < .001 || px >= .20) return fallback;
	const int records = 12;
	bool source = false;
	float total = 0.;
	for (int i=0; i<records; i++) {
		ivec2 address = ivec2((slot.x*records+i)*2,slot.y);
		vec4 centre = round(texelFetch(paint_groups,address,0)*255.);
		if (dot(centre,vec4(1.)) < .5) break;
		vec4 dim = round(texelFetch(paint_groups,address+ivec2(1,0),0)*255.);
		vec2 spot = vec2(mod(centre.r,128.)*256.+centre.g,centre.b*256.+centre.a)*.01-64.;
		float a = (dim.r*256.+dim.g)*(6.28318530718/65535.);
		vec2 axis = vec2(cos(a),sin(a));
		vec2 d = local-spot;
		float x = dot(d,axis), y = dot(d,vec2(-axis.y,axis.x));
		float half_w = dim.b*.05, half_l = dim.a*.05;
		if (abs(x) > half_l+.65 || abs(y) > half_w+.65) continue;
		source = true;
		float edge = min(half_l-abs(x),half_w-abs(y));
		if (centre.r < 128.) {
			float row = y+half_w-.25;
			float last = max(0.,floor(dim.b*.10-.4999));
			float closest = clamp(round(row),0.,last);
			edge = min(half_l-abs(x),.25-abs(row-closest));
		}
		float aa = max(.003,px*.52);
		total = max(total,smoothstep(-aa,aa,edge));
	}
	return source ? mix(total,fallback,smoothstep(.12,.20,px)) : fallback;
}

vec4 angers_street_coverage(vec2 point, float px) {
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
	// Raster pixel i averages the interval [i,i+1]. Godot's filtered
	// centre is already i+.5; adding a second half texel shifts a zebra
	// bar on the rail bed 12.5 cm away from its exact adjoining mesh.
	vec4 result = texture(street_coverage, pixel / vec2(textureSize(street_coverage, 0)));
	result.a = angers_vector_paint(ivec2(round(slot.rg*255.)), point-cell*street_grid.x,result.a,px);
	return result;
}

float angers_paint_finish(vec2 xz, float px) {
	float chips = smoothstep(.63,.78,pbr_tnoise(xz*41.))*(1.-smoothstep(.02,.07,px));
	float wear = pbr_tnoise(xz*.68);
	return 1. - chips*(.10+.26*wear) - .095*pbr_tnoise(xz*2.7);
}

// Paint and geometry keep their surveyed footprints. The RG displacement is
// interpolated before taking its length so wheel paths follow even oblique
// centrelines between texels. Missing roads encode (1,1), outside the verge.
vec2 angers_traffic_finish(vec2 xz, float px) {
	if (px >= .34) return vec2(0.);
	vec2 uv = (angers_city_xz(xz) - road_axis_grid.xy) /
	        (road_axis_grid.z * vec2(textureSize(road_axes, 0)));
	vec2 displacement = (texture(road_axes, uv).ra * 2. - 1.) * road_axis_grid.w;
	float shoulder = length(displacement);
	float lanes = abs(abs(shoulder - .50) - .24);
	float polished = (1. - smoothstep(.035,.19,lanes)) * (1.-smoothstep(.88,1.08,shoulder));
	float verge = smoothstep(.80,1.08,shoulder) * (1.-smoothstep(1.13,1.42,shoulder));
	float wear = (1. - smoothstep(.09,.34,px)) * (.68 + .32*pbr_tnoise(xz*.21));
	return vec2(polished,verge) * wear;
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
	// Offset the seamless aggregate gradually over several metres. One normal,
	// luminance and roughness sample still suffices for the main course.
	vec2 warp = vec2(pbr_tnoise(uv*.12),pbr_tnoise(uv*.12 + 19.8)) - .5;
	vec4 scan = textureGrad(street_asphalt, uv / 2.2 + warp*.57, dx / 2.2, dy / 2.2);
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
