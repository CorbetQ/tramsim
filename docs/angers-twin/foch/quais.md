# Les quais du boulevard Foch

À Foch–Maison Bleue, les quatre couvertures utilisent les empreintes des chemins OpenStreetMap 955616988, 955616989, 1184653289 et 1184653290. À Foch–Haras, les deux couvertures suivent les chemins 320832166 et 320832168. Les quais viennent respectivement des chemins 190452611/612 et 190452800/801. Les points des toitures sont indépendants des points d'arrêt de la simulation. Les trois jeux de géométrie utilisés en mode libre et en mission A/C conservent leurs propres coordonnées, altitudes et longueurs. [Données de stations](../../../data/station_models/angers.json) · [OpenStreetMap, ODbL](https://www.openstreetmap.org/copyright)

Les photographies de mw014 du 19 avril 2026 et les deux orthophotos IGN ont servi à restituer les abris bas avec bandeau sombre, vitrage arrière ouvert vers le tram, coupe-vent latéral, marquage de vitrage et assise métallique. La face de service dépend des deux quais correspondants. Le garde-corps à trois lisses suit le bord côté circulation et s'interrompt aux accès. Les garde-corps centraux approximatifs sont remplacés. Les jardinières basses se situent sur le tiers central de chacun des quatre quais, entre les abris ou les accès. Cette longueur a été estimée en superposant les quais à l’orthophoto sur 170 m, puis en contrôlant leur face côté chaussée dans les panoramas. Les bandes podotactiles sombres suivent la pente et gardent leur largeur sur la longueur des quais. [Photographies créditées, métadonnées et orthophotos](references/README.md)

La largeur des quais ouverts est estimée dans les données source. L'épaisseur des bandeaux, la taille et la répartition des vitrages, des équipements et des sièges, ainsi que l'interruption des rambardes aux extrémités, sont des estimations visuelles. Les panneaux d'information représentent un caisson et sa vitre. Leur affichage n'est pas une reproduction des horaires.

Les cadres, vitrages et pièces de chaque abri forment deux maillages avec des seuils d'affichage distincts. Chaque quai dispose d'une seule bande de deux triangles avec un motif métrique filtré à distance. Le test vérifie les positions des maillages effectivement construits et l'orientation des vitrages sur les douze combinaisons quai/réseau. Il vérifie ensuite que l’édition France conserve ses deux anciens abris et la clôture du profil à Foch–Haras.

```sh
godot --headless --path . --script tests/test_foch_quays.gd
godot --headless --path . --script tests/test_station_identities.gd
```
