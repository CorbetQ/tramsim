// Surface PBR d'un matériau de la bibliothèque (refonte P1) pour les maillages dédiés (stations, trémies, monuments,
// mobilier : scènes de l'agent modélisateur) : PbrMaterials.surface(id). Textures réelles par couche
// (pbr_textures.gdshaderinc), projection métrique par facette en espace monde (aucune UV1 requise : l'UV2 reste
// libre pour les lightmaps LightmapGI), teinte = albedo_tint (fiche) × couleur de sommet (option) × rapport de texture.
// Repli (pas de texture, pbr_tex_quality = 0) : teinte unie + scalaires de la fiche.
shader_type spatial;
render_mode cull_back;

#include "res://src/rendering/shaders/pbr_common.gdshaderinc"
#include "res://src/rendering/shaders/pbr_textures.gdshaderinc"

uniform vec3 albedo_tint = vec3(0.6);        // teinte d'affichage (sRGB), convertie une seule fois en fin de fragment
uniform bool use_vertex_color = false;
uniform int layer = -1;
uniform float surface_roughness : hint_range(0.0, 1.0) = 0.8;
uniform float surface_metallic : hint_range(0.0, 1.0) = 0.0;
uniform float surface_specular : hint_range(0.0, 1.0) = 0.5;
uniform float uv_scale_mul = 1.0;            // > 1 : motif agrandi
uniform vec2 uv_scale_axes = vec2(1.0);      // dimensions métriques indépendantes (ex. grandes dalles rectangulaires)
uniform float uv_rotation_rad = 0.0;        // orientation documentée du calepinage dans le repère monde/local
uniform bool local_space = false;            // objets mobiles : projection dans le repère de l'objet
uniform float macro_variation = 0.08;        // variation de teinte basse fréquence (anti-répétition, ≈ 9 m)

varying vec3 v_pos;
varying vec3 v_nrm;

void vertex() {
	v_pos = local_space ? VERTEX : (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_nrm = local_space ? NORMAL : normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec3 wn = normalize(v_nrm);
	vec3 T, B;
	vec2 projected = pbr_planar(v_pos, wn, T, B);
	float ca = cos(uv_rotation_rad), sa = sin(uv_rotation_rad);
	mat2 rotation = mat2(vec2(ca, sa), vec2(-sa, ca));
	vec2 uvm = (rotation * projected) / (max(uv_scale_mul, 0.05) * max(uv_scale_axes, vec2(0.05)));
	// La normale suit le même changement de repère que le motif, y compris sur les façades et pentes.
	vec3 old_T = T;
	T = ca * old_T + sa * B;
	B = -sa * old_T + ca * B;
	vec2 gx = dFdx(uvm), gy = dFdy(uvm);
	vec3 base = albedo_tint * (use_vertex_color ? COLOR.rgb : vec3(1.0));
	float macro = (pbr_tnoise(v_pos.xz * 0.11 + v_pos.y * 0.07) - 0.5) * 2.0 * macro_variation;
	ROUGHNESS = surface_roughness;
	METALLIC = surface_metallic;
	SPECULAR = surface_specular;
	vec3 ratio = vec3(1.0);
	if (pbr_tex_quality > 0 && layer >= 0) {
		vec3 nts, orm;
		pbr_tex_sample(layer, uvm, gx, gy, ratio, nts, orm);
		vec4 li = pbr_layer_info[layer];
		ROUGHNESS = clamp(surface_roughness + (orm.g - li.y), 0.04, 1.0);
		AO = clamp(orm.r / max(li.z, 0.05), 0.0, 1.0);
		vec3 n = pbr_tex_normal(nts, T, B, wn, VIEW_MATRIX);
		NORMAL = local_space ? normalize((VIEW_MATRIX * MODEL_MATRIX * vec4(T * nts.x + B * nts.y + wn * nts.z, 0.0)).xyz) : n;
	}
	vec3 alb = base * ratio * (1.0 + macro);
	// météo (P4) : sols et dalles des modèles dédiés (quais, trémies) ; les flaques suivent la rugosité de la fiche
	if (wet + snow > 0.001) {
		vec3 wpos = local_space ? (MODEL_MATRIX * vec4(v_pos, 1.0)).xyz : v_pos;
		vec3 wup = local_space ? normalize((MODEL_MATRIX * vec4(wn, 0.0)).xyz) : wn;
		float porous = surface_metallic > 0.5 ? 0.0 : clamp(surface_roughness, 0.2, 1.0);
		pbr_weather(alb, ROUGHNESS, SPECULAR, NORMAL, wup.y, porous, step(0.6, surface_roughness) * (1.0 - surface_metallic), wpos.xz,
			normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz), TIME);
	}
	ALBEDO = pbr_albedo(alb, OUTPUT_IS_SRGB);
}
