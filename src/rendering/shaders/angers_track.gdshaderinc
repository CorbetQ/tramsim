// Per-sector tramway finishes. Legacy packed sectors and TrackView both submit
// ribbons as two non-indexed triangles (A B C, A C D). Recover their metric frame
// without per-vertex CPU work at stream time or a second draw of the track.
uniform bool angers_track = false;
uniform sampler2D track_concrete : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D track_grain : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D farcy_crossing : repeat_disable, filter_linear_mipmap_anisotropic;
varying vec2 track_quad;

vec2 track_corner(int vertex_id) {
	int corner = vertex_id % 6;
	return vec2((corner == 1 || corner == 2 || corner == 4) ? 1.0 : 0.0,
	            (corner == 2 || corner == 4 || corner == 5) ? 1.0 : 0.0);
}

vec4 coverage_on_track(vec2 city_xz) {
	// Farcy has a separately surveyed surface and road marking raster.
	vec2 farcy = (city_xz - vec2(-1782.430542, -3263.471924)) / vec2(96., 51.2);
	if (all(greaterThan(farcy, vec2(0.))) && all(lessThan(farcy, vec2(1.))) &&
	    texture(farcy_crossing, farcy).r > .02) {
		return vec4(0.);
	}
	return angers_street_coverage(city_xz);
}

void track_surface(float id, vec3 world, vec3 dx, vec3 dy, vec2 uv, vec2 uv_dx, vec2 uv_dy,
		float metres_per_pixel, vec3 flat_normal, mat4 view_matrix, inout vec3 albedo, inout float rough,
		inout float metal, inout float spec, inout float ao, inout vec3 normal) {
	float det = uv_dx.x*uv_dy.y - uv_dx.y*uv_dy.x;
	float inverse = sign(det) / max(abs(det),1e-14);
	vec3 u_axis = (dx*uv_dy.y-dy*uv_dx.y)*inverse;
	vec3 v_axis = (dy*uv_dx.x-dx*uv_dy.x)*inverse;
	float u_width = length(u_axis), v_width = length(v_axis);
	float width = min(u_width,v_width);
	bool cross_u = u_width < v_width;
	vec3 across = (cross_u ? u_axis : v_axis)/max(width,.0001);
	float x = (cross_u ? uv.x : uv.y);
	// Segment-local distance keeps striations stable on curved tracks far from the city origin.
	float s = (cross_u ? uv.y : uv.x)*max(u_width,v_width);
	float near_detail = 1.0-smoothstep(.018,.11,metres_per_pixel);
	bool head = id==9.0;
	bool fitting = id==8.0 && width<.205 && u_width+v_width>.2;
	bool sleeper = id==10.0 && abs(u_width-.30)<.04;
	bool bed = (id==2.0 || id==4.0 || id==10.0 || id==12.0) && abs(u_width-3.5)<.44;
	if (head || fitting) {
		// x is in [0,1] across the face. The fine channel has no aliasing once
		// the projected running band is subpixel because its mipmaps average it.
		vec3 grain = texture(track_grain,vec2(x*width/.105, s/1.26)).rgb-.5;
		float mottling = pbr_tnoise(world.xz*.78);
		if (head) {
			float edges = abs(x-.5)*2.;
			float flank = width<.009 ? 1.0 : smoothstep(.60,.98,edges);
			float tone = mix(.70,.40,flank) + .064*(mottling-.5) + .10*grain.r*near_detail;
			albedo = vec3(tone)*mix(vec3(.92,.98,1.),vec3(1.,.79,.65),flank*.64);
			rough = mix(.23,.48,flank)+grain.r*.16*near_detail;
			metal = mix(.88,.68,flank);
			spec = .53;
			ao = 1.;
			vec3 lateral = (view_matrix*vec4(across,0.)).xyz;
			float crown = width>.035 ? (x-.5)*.24*near_detail : 0.;
			normal = normalize(flat_normal+lateral*crown);
		} else if (width<.075) {
			// Bottom and flanks hold iron oxide and dark grease. The shadow is
			// strongest at the base, where little light reaches under the lip.
			float edge = smoothstep(.5,.96,abs(x-.5)*2.);
			albedo = mix(vec3(.103,.091,.077),vec3(.205,.154,.115),edge*.6+.22*mottling);
			albedo *= 1.+grain.b*.31*near_detail;
			rough = .70+.14*grain.b;
			metal = .21;
			spec = .31;
			ao = .67+.22*edge;
			normal = flat_normal;
		} else {
			// Resilient poured seal directly abuts the road or the cast slab.
			float seam = smoothstep(.75,.99,abs(x-.5)*2.);
			albedo = vec3(.204,.191,.167)*(1.+grain.b*.33*near_detail+.15*(mottling-.5)-.24*seam);
			rough = .81+grain.b*.12;
			metal = 0.;
			spec = .28;
			ao = .92-.12*seam;
			normal = flat_normal;
		}
	} else if (bed || sleeper) {
		// Wheel-to-rail contact, washed mineral shoulders and the narrow strip
		// of soil beside each concrete longrine use real metric distances.
		float rail_gap = abs(abs((uv.x-.5)*u_width)-.7175);
		float edge = bed ? (1.-smoothstep(.082,.20+.065*pbr_tnoise(world.xz*2.7),rail_gap)) : smoothstep(.18,.50,abs(uv.x-.5));
		float stains = pbr_tnoise(world.xz*.44) + .37*pbr_tnoise(world.xz*1.52)-.685;
		vec3 grain = texture(track_grain,world.xz/vec2(.58,1.16)).rgb-.50;
		if (id==10.0) {
			// Concrete pavement in the common library includes rectangular
			// pavers. Cast tram slabs instead show stone chips and transverse cuts.
			vec4 stone = texture(track_concrete,world.xz/1.76);
			vec3 mineral = clamp(stone.rgb/vec3(.4794,.4412,.3704),vec3(.50),vec3(1.70));
			vec3 cement = sleeper ? vec3(.49,.48,.445) : vec3(.53,.509,.474);
			albedo = cement*mix(vec3(1.),mineral,.93)*(1.+stains*.17+grain.g*.14*near_detail);
			albedo = mix(albedo,albedo*vec3(.70,.65,.56),edge*(.50+.32*stains));
			normal = normalize(mix(flat_normal,normal,.15));
			rough = clamp(stone.a+grain.g*.08,.76,.98);
			ao = .96-edge*.045;
		} else if (id==4.0) {
			albedo = mix(albedo,vec3(.235,.216,.145)*(1.+grain.g*.22),edge*(.71+.20*stains));
			rough = mix(rough,.94,edge);
		} else {
			float shoulder = id==12.0 ? .19 : .26;
			albedo = albedo*(1.+.10*stains+grain.g*.11*near_detail);
			albedo = mix(albedo,albedo*vec3(.64,.59,.53),edge*(shoulder+.18*stains));
		}
	}
	// Road paint and asphalt continue through the embedded track at Farcy.
	// Keep the running head, groove and flexible seal exposed.
	vec2 crossing_uv = (angers_city_xz(world.xz) - vec2(-1782.430542, -3263.471924)) / vec2(96., 51.2);
	if (!head && !fitting && all(greaterThan(crossing_uv, vec2(0.))) && all(lessThan(crossing_uv, vec2(1.)))) {
		vec2 coverage = texture(farcy_crossing,crossing_uv).rg;
		float grain = texture(track_grain,world.xz/.63).g-.5;
		vec3 asphalt = vec3(.34,.35,.36)*(1.+grain*.28*near_detail);
		albedo = mix(albedo,asphalt,coverage.r);
		albedo = mix(albedo,vec3(.85,.84,.80)*(1.+grain*.10),coverage.g);
		rough = mix(rough,.88,coverage.r);
	}

}
