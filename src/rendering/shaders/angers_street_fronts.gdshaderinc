// Eight CC0 Poly Haven panoramas, stored as 2 columns by 4 rows in interieurs.webp.
// Rows 0–1 are dwellings and studios, rows 2–3 are public rooms and shops.
// Box projection keeps a room behind its own opening as the observer passes it.
uniform sampler2D angers_interiors : filter_linear_mipmap, repeat_disable;

vec3 angers_room(vec2 aperture_uv, vec2 footprint, vec3 ray, vec3 metres, float variant, bool shop) {
	vec3 at = vec3(clamp(aperture_uv, vec2(0.001), vec2(0.999)) - 0.5, -0.5);
	vec3 dir = ray / metres;
	vec3 face = mix(vec3(-0.5), vec3(0.5), step(vec3(0.0), dir));
	vec3 travel = abs(face - at) / max(abs(dir), vec3(0.0001));
	vec3 hit = normalize(at + dir * min(travel.x, min(travel.y, travel.z)));
	float tile = floor(variant * 4.0) + (shop ? 4.0 : 0.0);
	float turn = fract(variant * 11.31) * 0.7;
	vec2 pano = vec2(fract(atan(hit.x, hit.z) / TAU + 0.5 + turn), 0.5 - asin(clamp(hit.y,-1.0,1.0)) / PI);
	// A derivative of fract longitude, or of random room IDs, would select the
	// coarsest atlas mip at a seam. Keep each footprint inside its own tile.
	float lod = clamp(log2(max(1.0, 330.0 * max(footprint.x, footprint.y))), 0.0, 6.0);
	vec2 pad = vec2(1.0/1024.0, 1.0/512.0) * exp2(lod);
	pano = clamp(pano, pad, vec2(1.0) - pad);
	vec2 offset = vec2(mod(tile, 2.0), floor(tile * 0.5));
	return textureLod(angers_interiors, (offset + pano) * vec2(0.5, 0.25), lod).rgb;
}

// The photo is seen through a dielectric pane. Oblique views increasingly pick
// up the sky, while unlit rooms lose the diffuse light received by day.
vec3 angers_glazing(vec3 room, vec3 ray, float room_on, float hour_night) {
	float fresnel = 0.045 + 0.83 * pow(1.0 - clamp(ray.z,0.0,1.0), 5.0);
	vec3 diffuse = room * mix(0.67, 0.085 + 0.28 * room_on, hour_night);
	vec3 reflected = mix(vec3(0.35,0.44,0.48), vec3(0.065,0.083,0.13), hour_night);
	return mix(diffuse * vec3(0.92,0.98,1.0), reflected, fresnel);
}
