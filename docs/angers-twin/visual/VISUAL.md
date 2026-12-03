# Secteur pilote et netteté des surfaces — Angers

Base d'audit : `a1478c25bd62deedea30134f57667f9e0fb98b4b`. Les corrections sont ciblées ; cette livraison ne
constitue pas une reconstruction complète ni un relevé géométrique de toutes les rues angevines.

## Défauts corrigés

- **Joints brouillés sur PC.** L'anti-répétition superposait une seconde texture tournée et redimensionnée aux
  dalles, pavés, briques et ardoises. Les appareils structurés conservent maintenant leur texture unique ; la
  terre, l'enrobé, le gazon et le ballast gardent leur mélange anti-répétition. Aucun nouvel atlas n'est ajouté.
- **Ralliement : calepinage.** Le modèle dédié couvrait la place de petits pavés irréguliers. La référence réelle
  montre de grandes dalles rectangulaires. La variante du modèle emploie la pierre CC0 déjà présente avec des
  proportions rectangulaires et une orientation locale, également appliquée aux quais pour garder la continuité.
- **Ralliement : ardoises.** Les toits du modèle dédié utilisaient le gris-beige de la fiche générique. Leur variante
  devient bleu-gris sombre. Les silhouettes, emprises et hauteurs ne sont pas modifiées dans ce lot.
- **Anticrénelage de repli.** Compatibility ne supporte pas le FXAA demandé auparavant. Le profil utilise désormais
  le MSAA 2× réellement disponible, sans activer d'effet Forward+ sur ce renderer.
- **Monuments sur Android en repli.** Le choix du LOD de contenu inclut maintenant le profil Mobile et Android,
  y compris lorsque le pilote s'est replié sur OpenGL. Le LOD0 PC n'est plus instancié dans ce cas.

Les variantes sont décrites dans le manifeste et dans `build_ralliement.py`, puis appliquées par `LandmarkModels`.
Le shader de surface partage les mêmes règles métriques et normales après rotation/étirement du motif.
Les matériaux communs des autres monuments ne sont pas recolorés.
Capacités des renderers : [documentation officielle Godot 4.6](https://docs.godotengine.org/en/4.6/tutorials/rendering/renderers.html).

[Comparaison du secteur au sol, avec référence réelle](captures/ralliement-comparison.jpg) ·
[Avant/après en vue aérienne orthographique](captures/ralliement-aerial-comparison.jpg).
La photographie fournit un contexte architectural ; son angle et sa météo diffèrent des poses du jeu.
[Vues de contrôle Foch–Maison Bleue et Les Gares](captures/foch-gares-comparison.jpg).
[Avant/après au contenu Mobile](captures/ralliement-mobile-comparison.jpg).

## Descendre à Allonneau-Dunant

La vue aérienne montre le déplacement du départ passager sur le quai associé à la voie OSM 892442745.
L’ancien décalage vers l’est plaçait le voyageur à 5,82 m en dehors de ce quai. Le point d’arrivée se situe
dans un triangle du quai rendu. La caméra se trouve à hauteur des yeux et regarde vers la voie.
Les largeurs de quai de cette carte sont estimées à partir des lignes OSM.

[Vue aérienne annotée](captures/allonneau-dunant-aerien.jpg) · [Vue passager au même départ](captures/allonneau-dunant-passager.jpg) · [Orthophoto IGN du secteur](../../angers-stations/ign/02-allonneau-dunant.webp).

Captures Godot 4.6.3, Compatibility, 1280 × 720, à 13 h 30. Les deux repères de la vue aérienne sont ajoutés
par le script de contrôle. Pour reproduire ces images avec un affichage OpenGL disponible :

```sh
godot --path . --rendering-method gl_compatibility --audio-driver Dummy \
  -s tests/audit/angers_passenger_shots.gd -- build/angers-shots Allonneau-Dunant
```

## Référence et attribution

[Grand théâtre et tramway d'Angers, place du Ralliement](https://commons.wikimedia.org/wiki/File:Grand_th%C3%A9%C3%A2tre_et_tramway_d%27Angers,_place_du_Ralliement.jpg),
**Florent Pecassou**, 30 juillet 2025, [CC BY-SA 4.0](https://creativecommons.org/licenses/by-sa/4.0/).
La [copie de référence](captures/ralliement-reference.jpg) est la miniature 1280 px fournie par Commons, sans
autre modification. Provenance et SHA-256 : [visual-reference.json](visual-reference.json).

Les proportions des dalles et teintes sont **interprétées visuellement**, et non mesurées sur place. La photo
n'est pas projetée sur les façades ou les sols. Les textures d'origine restent les ressources Poly Haven CC0
déjà créditées dans le projet ; « Granite Tile » sert de matière approchante, pas de captation du sol angevin.

## Vérification reproductible

```sh
godot --path . --rendering-method gl_compatibility --audio-driver Dummy \
  -s tests/test_surface_readability.gd -- build/angers-visual/readability
godot --headless --path . --audio-driver Dummy -s tests/test_angers_visual_materials.gd
godot --headless --path . --audio-driver Dummy -s tests/test_quality_profiles.gd
godot --path . --rendering-method gl_compatibility --audio-driver Dummy \
  -s tests/audit/angers_twin_shots.gd -- build/angers-visual/pc
godot --path . --rendering-method gl_compatibility --audio-driver Dummy \
  -s tests/audit/angers_twin_shots.gd -- build/angers-visual/mobile mobile
```

Le test de netteté exerce le véritable échantillonneur de texture de production sur un motif de joints témoin.
Il vérifie la conservation du motif et possède un contrôle négatif qui reproduit l'ancien mélange tourné.
Le test de secteur inspecte les matériaux réellement attachés aux GLB livrés, leurs variantes et le LOD Mobile.

Mesures exécutées : [measurements.json](measurements.json). La différence quadratique moyenne au témoin est
**0** pour les joints conservés, contre **0,05301546** avec l'ancien mélange tourné. C'est une mesure de conservation
du motif, pas un score de réalisme. [Témoin](captures/reference_single_sample.png),
[corrigé](captures/structured_corrected.png), [ancien mélange](captures/legacy_rotated_blend.png).

Les suites `test_surface_readability`, `test_angers_visual_materials`, `test_quality_profiles` et
`test_pbr_materials` ont terminé à zéro échec. La première exécution de `test_quality_profiles` a détecté trois
clés explicites absentes après sauvegarde de la configuration par l'éditeur ; elles ont été rétablies et la suite
a été rejouée avec succès. Les tests de secteur inspectent les vrais matériaux et LOD chargés.

Les captures proviennent de scènes complètes TramSim, à positions fixes, avec les deux types de contenu.
Le renderer logiciel Compatibility ne reproduit pas les effets exclusifs Forward+ et **ne mesure ni les FPS
Android ni ceux d'un PC Snapdragon**. Les compteurs de triangles et d'appels de rendu restent des mesures de
ces scènes, distinctes d'un benchmark sur appareil physique.

Les 14 paires de captures ont les mêmes positions de caméra avant/après. Sur le cadrage Ralliement au contenu
Mobile, le passage au bon LOD de monuments réduit les triangles visibles de **602 037 à 503 163** et les appels
de **383 à 374**. Ce sont des comptes de rendu dans cette scène, pas des gains de FPS mesurés sur téléphone.

Les planches enregistrées conservent le même état initial de pantographe avant/après la téléportation de debug.
Le script a ensuite été corrigé pour initialiser l'alimentation de chaque section, afin que les futures captures
APS présentent le pantographe baissé. Les planches servent à comparer les graphismes ; elles ne valident pas
une procédure d'exploitation APS.

## Limites

- Les façades restent des reconstructions interprétées : cette correction ne les certifie pas bâtiment par bâtiment.
- Aucun bake GPU de LightmapGI n'est revendiqué.
- Les autres stations et matériaux locaux doivent encore être comparés à leurs références avant modification.
- Le streaming peut changer le nombre de secteurs résidents entre baseline et candidat ; les comptes de rendu
  ne constituent donc pas une mesure isolée du coût des seuls shaders.
