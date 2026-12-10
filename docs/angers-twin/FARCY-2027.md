# Les quais angevins et les rames à Farcy

Les 42 stations et le dépôt Raymond-Perron sont livrés en scènes Godot compilées. Le jeu charge les stations proches du train ou du voyageur et libère les stations éloignées. Les coordonnées de la ligne B sont ramenées dans le repère du réseau complet pour que le même abri reste sur son quai dans les modes mission et libre. [Inventaire géographique](GEODATA.md) · [Carte embarquée](CARTE-2027.md)

## Quais, mobilier et lumière

Le modèle Blender de l’abri modulaire comprend une ossature en acier laqué, des vitrages feuilletés avec marquages, un banc à lattes et accoudoirs, un diffuseur sous toiture et un panneau imprimé. Le diagramme de ce panneau est dessiné à partir des stations et des couleurs de ligne des fichiers A, B et C. Les sources lumineuses précalculées des abris rejoignent le groupe de lampes de proximité à la tombée de la nuit.

Les emprises des quais et des abris proviennent des polygones OpenStreetMap rapprochés des orthophotographies IGN. Le maillage suit la pente du quai, avec ressauts de bordure, joints, caniveaux et bande d’éveil côté voie. La texture et la normale de béton proviennent des matériaux CC0 repris de l’atelier Farcy. Les plates-bandes de vivaces occupent les emprises inventoriées. La géométrie des abris, les finitions et la température des éclairages sont des reconstitutions visuelles. Les largeurs et hauteurs des quais restent estimées dans les données sources. [Registre des stations](../../data/station_models/angers.json) · [Charte du mobilier angevin](https://cpu.angers.fr/product/abri-tramway) · [Béton granulaire](https://polyhaven.com/a/granular_concrete) · [Béton à gravillons](https://polyhaven.com/a/gravel_concrete_04)

| Station | Emprise des quais OpenStreetMap | Particularités reprises |
|---|---|---|
| Élysée | 928615618 | Quai en rue entre maisons de faubourg et immeubles récents |
| Farcy | 892269015 et 1082328909 | Deux abris sur la courbe, longue banquette et massif planté |
| Le Quai | 890151134 et 890151135 | Deux abris au départ de la courbe vers le pont des Arts-et-Métiers |

Le cache final contient 67 instances du nouvel abri, 134 points de lumière sous ces toitures, 67 bandes podotactiles et 14 massifs de vivaces. La toiture du modèle source mesure 8,30 × 2,70 m. Chaque placement reprend les dimensions en plan de son emprise. Le niveau proche garde les assises rainurées et les profilés, le modèle éloigné prend le relais à 75 m. Au-delà de 295 m, le mobilier modulaire cède la place au décor urbain. Les modèles particuliers du Ralliement, de Foch et des stations vitrées conservent leur architecture.

Les rails de la carte embarquée utilisent les profils Ri60 du maillage précalculé. Le champignon présente une bande de roulement polie, des rives oxydées et une rugosité distincte du fond de gorge et du joint élastique. Le béton désactivé reçoit les cartes de couleur et de rugosité du scan CC0 *Gravel Concrete 04* repris depuis la scène Blender de Farcy. Les stries dans le sens de roulement et le grain du mastic proviennent du générateur du projet. Les traces latérales diffèrent entre voies en enrobé, en pavés, sur longrines gazonnées et en dalle coulée. Les mipmaps atténuent les petits détails avec la distance. [Scan Poly Haven](https://polyhaven.com/a/gravel_concrete_04) · [Générateur de grain](../../tools/materials/build_angers_track_grain.py)

## Onze cadrages comparés

Les scènes du fichier `Citadis_Farcy_proportions.blend` fournissent les positions, directions de visée, focales, décentrements et formats de onze caméras. Dans Godot, la pose passe dans le repère de la caisse effectivement articulée sur la voie. Les caméras physiques utilisent un capteur horizontal de 36 mm. Les images du quai mesurent 1 440 × 1 120 px. Les images intérieures mesurent 1 440 × 941 px. Les planches ci-dessous conservent ce rapport d’image pour les deux colonnes.

- [Citadis 302, numéro 1007](farcy-2027/comparaison-302.webp)
- [Citadis 305, numéro 2002](farcy-2027/comparaison-305.webp)
- [Citadis 405, étude fictive de rame longue](farcy-2027/comparaison-405.webp)

Les captures suivent une rame du réseau physique à l’arrêt à Farcy. L’essai utilise le renderer Godot Compatibility sur Mesa llvmpipe et le profil de textures Haut. La vue de nuit à 22 h suit une averse simulée. La source Blender de jour comporte une seconde rame sur l’autre voie et une lumière diffuse. Les captures Godot utilisent la voie voisine libre et le ciel dynamique du jeu.

La hauteur du nez, la jonction du toit et la découpe des vitres occupent des positions comparables dans les cadrages des deux moteurs. Dans le salon, les sièges verts, les montants de portes, les barres d’appui et les passages d’intercirculation suivent la perspective du modèle Blender. Les ombres de contact, les réflexions de la chaussée mouillée, les reflets des vitrages et l’éclairage indirect présentent encore des écarts visibles avec Cycles. La comparaison repose sur les silhouettes et les objets visibles dans des prises de vue correspondantes. Elle ne constitue pas un relevé métrologique du matériel réel.

## Reproduire les vérifications

Depuis la racine du dépôt, ces commandes régénèrent le mobilier, l’affiche et le cache des stations. Les entrées cartographiques, les deux GLB, les textures et le cache sont fournis.

```bash
blender -b -P tools/models/build_angers_shelter.py
python tools/models/build_angers_network_poster.py
godot --headless --editor --path . --import
godot --path . --rendering-method gl_compatibility -s tools/edition/bake_angers_stations.gd
godot --headless --path . -s tests/test_angers_quays_2027.gd
godot --headless --path . -s tests/test_night_light_streaming.gd
```

Sous un affichage graphique, les commandes suivantes écrivent les PNG du simulateur, les paramètres de prise de vue, les comparaisons et les empreintes des fichiers. Le premier argument du script Python désigne le dossier `rendus` du projet Blender d’origine. Une feuille de comparaison échoue si une image manque ou si une résolution diffère.

```bash
for variante in 302 305 405 quais
do
  godot --path . --rendering-method gl_compatibility \
    -s tests/audit/angers_farcy_comparison.gd -- "$PWD/build/farcy" "$variante"
done
python tools/qa/angers_farcy_comparison.py /chemin/vers/Farcy/rendus build/farcy build/comparaisons
```

Le contrôle des quais ouvre chacune des 43 scènes et vérifie leur géométrie. Pour Élysée, Farcy et Le Quai, il vérifie aussi la position du mobilier dans ses emprises, les sources lumineuses, le panneau de réseau, le raccord des niveaux de détail et le déchargement après éloignement. Les poses et les empreintes sont conservées dans le [registre des comparaisons](farcy-2027/comparaisons.json).

### Carrefour sud

Les retours de bordure, quatre traversées piétonnes et les séparations de voies ont été tracés sur l’orthophoto IGN (Licence Ouverte 2.0) dans une fenêtre de 180 × 120 m orientée au nord. Le tracé restitue les emprises visibles à la date de la prise de vue. Pour le modifier, éditer les points dans `tools/import/farcy_junction.py`, exécuter ce script avec NumPy, Brotli et Shapely 2.1, puis recuire la tuile de ville (−5, −9). Le script découpe les triangles du terrain à l’altitude existante. Les chaussées et leur peinture sont livrées dans la scène précalculée.
