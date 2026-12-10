// Eau PBR : ondulations animées, teinte vert-brun (rivières françaises vues sur orthophoto), reflet du ciel borné
// (Fresnel) en appoint du reflet PBR du moteur (rugosité faible, sondes/ciel), reflets chauds des lumières la nuit.
// Teintes d'affichage, conversion unique en fin de fragment() (pbr_common).
shader_type spatial;
render_mode cull_disabled;

#include "res://src/rendering/shaders/pbr_common.gdshaderinc"

uniform vec3 deep = vec3(0.20, 0.27, 0.25);
uniform vec3 shallow = vec3(0.30, 0.37, 0.32);
uniform vec3 sky_day = vec3(0.55, 0.66, 0.76);
uniform vec3 sky_night = vec3(0.07, 0.09, 0.16);

varying vec3 v_world;
varying vec3 v_n;

void vertex() {
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float t = TIME;
	VERTEX.y += 0.05 * sin(w.x * 0.15 + t * 0.9) + 0.04 * cos(w.z * 0.13 + t * 0.7);
	// normale analytique des ondulations (lisse), plus une houle courte
	vec3 n = vec3(-0.0075 * cos(w.x * 0.15 + t * 0.9), 1.0, 0.0052 * sin(w.z * 0.13 + t * 0.7));
	v_n = normalize(n);
	v_world = w;
	POSITION = pbr_layer_clip(VERTEX, 9.0, MODELVIEW_MATRIX, PROJECTION_MATRIX);
}

float h2(vec2 p) { return fract(sin(dot(p, vec2(12.9, 78.2))) * 43758.5); }
float n2(vec2 p) { vec2 i = floor(p), f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h2(i), h2(i + vec2(1, 0)), f.x), mix(h2(i + vec2(0, 1)), h2(i + vec2(1)), f.x), f.y); }

// Average subpixel wave trains before they introduce temporal aliasing.
float ripple(vec2 p, vec2 k, float rate, float footprint) {
	return cos(dot(p, k) + TIME * rate) * (1.0 - smoothstep(0.7, 2.8, footprint * length(k)));
}

void fragment() {
	float px = max(length(dFdx(v_world)), length(dFdy(v_world)));
	// rides fines (fondues au loin pour éviter le scintillement)
	vec2 q = v_world.xz * 0.9 + vec2(TIME * 0.35, TIME * 0.2);
	float fade = 1.0 - smoothstep(0.3, 0.8, px * 0.9);
	vec3 nw = normalize(v_n + vec3(n2(q) - 0.5, 0.0, n2(q + 31.0) - 0.5) * 0.12 * fade);
	vec2 wind = v_world.xz + vec2(n2(v_world.xz * 0.12) * 0.6);
	nw.xz += vec2(0.032, 0.061) * ripple(wind, vec2(3.1, 5.8), 2.1, px)
		+ vec2(-0.027, 0.023) * ripple(wind, vec2(-7.3, 5.7), 3.2, px)
		+ vec2(0.012, 0.022) * ripple(wind, vec2(12.1, 17.6), 4.7, px);
	NORMAL = normalize((VIEW_MATRIX * vec4(nw, 0.0)).xyz);
	// teinte : variation douce par taches (bruit métrique ~40 m), sans bandes (rayons en éventail en perspective)
	float t = n2(v_world.xz * 0.025 + vec2(TIME * 0.01, 0.0));
	vec3 water = mix(deep, shallow, t * 0.35);
	// vue plongeante (aérienne) : ni reflet du ciel ni tache spéculaire sur toute la surface
	float v_top = smoothstep(0.85, 0.97, abs(dot(VIEW, (VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz)));
	float fres = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 4.0);
	vec3 sky = mix(sky_day, sky_night, night);
	// reflet d'appoint continu, borné : l'eau garde sa teinte même en vue rasante
	float refl = 0.03 + 0.14 * fres;
	ALBEDO = mix(water * mix(1.0, 0.5, night), sky, refl);
	// Direct lights and the active environment supply the actual highlights.
	ROUGHNESS = mix(0.27, 0.44, v_top);
	METALLIC = 0.0;
	SPECULAR = 0.24;
	ALBEDO = pbr_albedo(ALBEDO, OUTPUT_IS_SRGB);
}
