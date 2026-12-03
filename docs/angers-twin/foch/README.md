# Le boulevard Foch dans TramSim Angers

Depuis le carrefour de la rue d’Alsace, on reconnaît le pan coupé de la Maison Bleue et ses balcons dorés. En suivant la ligne C vers Foch–Haras, on longe la galerie commerçante face au quai puis la petite maison aux trois lucarnes. Les neuf vues ci-dessous proviennent de la mission jouable avec le Citadis 305 Irigo dans Godot 4.6.3.

[![La Maison Bleue depuis le boulevard, rendu Vulkan](profils/vulkan/maison-bleue.jpg)](profils/vulkan/maison-bleue.jpg)

La préversion publiée contient ces aménagements sur Android et Windows. Son audit a produit deux prises supplémentaires en 1280 × 720 avec le moteur Forward+ et Vulkan. [Maison Bleue](profils/vulkan/maison-bleue.jpg) · [Perspective du boulevard](profils/vulkan/boulevard.jpg) · [Téléchargements et originaux Vulkan](https://github.com/CorbetQ/tramsim/releases/tag/angers-v0.13.2-build.47105716151) · [Exécution de la CI](https://github.com/CorbetQ/tramsim/actions/runs/47105716151)

## Dans le jeu et dans la rue

| Point de vue | Jeu | Avant | Référence réelle |
| --- | --- | --- | --- |
| Angle Foch / rue d’Alsace | [Maison Bleue](rendus/maison-bleue.jpg) | [Avant](avant/maison-bleue.jpg) | [Photo de Sébastien Chopin, 2025](references/README.md) |
| Corniche et mosaïques en contre-plongée | [Étages supérieurs](rendus/mosaique.jpg) | [Avant](avant/mosaique.jpg) | [Détails photographiques de Fab5669, 2024](../../../tools/models/references/maison_bleue/README.md) |
| Perspective du boulevard et de la ligne C | [Vue en hauteur](rendus/boulevard.jpg) | [Avant](avant/boulevard.jpg) | [Orthophoto IGN](../../angers-stations/ign/20-foch-maison-bleue.webp) |
| Immeuble face au quai Foch–Maison Bleue | [Balcons filants](rendus/facade-foch.jpg) | [Avant](avant/facade-foch.jpg) | [Vue depuis le boulevard](arcades.md) |
| Rez-de-chaussée depuis le trottoir | [Galerie](rendus/arcades.jpg) | [Avant](avant/arcades.jpg) | [Vue rapprochée de mw014](references/galerie-foch-mw014.jpg) |
| Maison à trois travées de Foch–Haras | [Face au quai](rendus/haras.jpg) | [Avant](avant/haras.jpg) | [Photo de la même position](haras-frontage.md) |
| Foch–Haras dans l’axe des voies | [Quai et rame](rendus/haras-quai.jpg) | [Avant](avant/haras-quai.jpg) | [Vue du mobilier](references/README.md) |
| Angle Foch / rue d’Alsace à 20 h 30 | [Crépuscule en jeu](rendus/heure-bleue.jpg) | [Avant](avant/heure-bleue.jpg) | [Même angle en journée](rendus/maison-bleue.jpg) |
| Emprise de la station et des îlots | [Vue aérienne oblique](rendus/foch-aerien.jpg) | [Avant](avant/foch-aerien.jpg) | [Orthophoto IGN](../../angers-stations/ign/20-foch-maison-bleue.webp) |

[Comparaison simultanée de trois façades](comparaison.jpg) · [Crédits et liens des photographies](references/README.md)

## Ce qui a changé en conduite

La Maison Bleue suit l’emprise BD TOPO. Les prélèvements photographiques de mosaïque habillent le pan coupé, les trumeaux et les parapets des trois niveaux en retrait. La galerie vis-à-vis du quai reprend le rez-de-chaussée en retrait et les saillies observées sur deux panoramas. À Haras, les vitrages en retrait, les persiennes et les lucarnes se lisent depuis l’autre côté du boulevard. La façade arrière, les commerces et une partie des immeubles mitoyens restent simplifiés. La profondeur des balcons et les petites dimensions du mobilier sont estimées d’après les photographies. [Maison Bleue](../../../tools/models/references/maison_bleue/README.md) · [Galerie](arcades.md) · [Maison de Foch–Haras](haras-frontage.md)

Les quatre quais et les six abris suivent leurs empreintes OpenStreetMap. Les vitrages s’ouvrent du côté de l’embarquement. Les bandes tactiles accompagnent la pente et les garde-corps et jardinières bordent la chaussée. Les bandes et couloirs cyclables utilisent les axes d’Angers Loire Métropole. Les 90 triangles de terrain concernés sont découpés sur leur propre plan pour conserver bordures et altitude. [Quais et relevés](quais.md) · [Revêtements et surfaces mesurées](sol.md)

## Reproduire les prises de vue

Comparer au commit `cd807f0bb44be8407416e9619532bb157705c05b` en utilisant le même script de capture pour les deux révisions. Les caméras sont fixées en latitude et longitude, avec une hauteur au-dessus du terrain local. La simulation est en pause et la circulation dynamique est désactivée pour conserver le cadrage. Le logiciel charge les tuiles urbaines et les secteurs de voie avant de lire l’image du viewport.

```sh
TRAMSIM_EDITION=angers godot --headless --path . --import
TRAMSIM_EDITION=angers godot --path . --rendering-method gl_compatibility \
  --audio-driver Dummy --resolution 1600x900 -s tests/audit/foch_shots.gd -- "$PWD/build/foch"
```

Utiliser `FOCH_POSES=maison-bleue,boulevard` pour limiter les prises. L’argument supplémentaire `mobile` sélectionne le contenu et le profil visuel mobile. Les images du tableau ont été capturées en 1600 × 900 avec le pilote logiciel Mesa llvmpipe, le moteur Compatibility et les textures PC. Chaque paire conserve la même caméra, la même heure et la même résolution. Les compteurs du moteur figurent dans le relevé pour chaque prise. Ils décrivent le travail de rendu de la scène, sans mesurer les FPS d’un téléphone ou d’un PC équipé d’une carte graphique. [Caméras de capture](../../../tests/audit/foch_shots.gd) · [Mesures et SHA-256 des images](mesures.json)

## Regarder la façade depuis le même trottoir

La photo de mw014 et la capture montrent les trois lucarnes depuis la même position. On peut comparer l’alignement des baies, la hauteur du bâtiment mitoyen et les détails que le simulateur simplifie au rez-de-chaussée. [Photo et jeu côte à côte](haras-photo-jeu.jpg) · [Panorama, attribution et projection](haras-frontage.md)

Sur le profil de contenu mobile, la Maison Bleue emploie le niveau de détail intermédiaire dès le premier plan. La vue du carrefour représente 174 appels de dessin. Dans l’axe des voies à Foch–Haras, la scène en compte 246. Les deux captures sont rendues en 1280 × 720 sur Mesa logiciel. [Carrefour en profil mobile](profils/mobile/maison-bleue.jpg) · [Quai de Haras](profils/mobile/haras-quai.jpg) · [Relevé Godot](profils/mobile/measurements.json)
