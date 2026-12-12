# Carte embarquée d’Angers

Les tuiles urbaines, les voies, les quais et l’horizon sont compilés à la production et versionnés avec le projet. À l’exécution, le jeu lit ces scènes sur le disque par secteur. Les graphes et les données altimétriques servent aux fonctions de simulation, dont le suivi de voie, la signalisation et la hauteur au sol.

| Couche | Contenu livré |
|---|---|
| Ville | 535 tuiles de 400 × 400 m, dont 262 tuiles périphériques allégées |
| Relief | Terrain préparé à partir du MNT, avec 568 306 triangles dans la couche détaillée source et un horizon à pas de 100 m |
| Bâti | 56 412 bâtiments répertoriés dans l’extrait BD TOPO, hauteurs et teintes de couverture selon disponibilité |
| Voie | 326 secteurs sur le graphe physique et 124 sur les trois graphes commerciaux |
| Stations | 42 stations et dépôt Raymond-Perron, avec mobilier spécifique à Élysée, Farcy et Le Quai |

L’extrait urbain et le terrain portent la date du 19 novembre 2026. La métadonnée de terrain indique une couverture MNT LiDAR de 99,7 % des échantillons concernés. Les abords détaillés suivent le corridor de transport. Les textures types, les vitrines et les feuillages interprètent la géométrie disponible. Les deux extraits MNT à 50 cm contrôlés indépendamment au centre-ville sont documentés dans [le rapport LiDAR](LIDAR-PILOT.md).

Le graphe physique inclut le quai d’arrivée 3BBCA de Belle-Beille Campus, issu du nœud OpenStreetMap 8635234620. Cette correction d’arrêt conserve la géométrie des 326 secteurs et actualise l’empreinte du graphe dans le registre géographique.

## Revêtements du corridor

La voirie et les voies partagent les mêmes revêtements aux traversées. La carte de raccords croise les axes BD TOPO avec les matériaux du maillage de terrain. Elle prolonge la chaussée et les marquages disponibles à travers la réservation ferroviaire, sans recouvrir les rails. Les bordures de la plateforme gazonnée s’abaissent aux traversées et les semis d’herbe y sont retirés lors de la cuisson. Avenue Notre-Dame-du-Lac, la traversée piétonne à l’est de Belle-Beille Campus suit une emprise mesurée sur la BD ORTHO® IGN. Le relevé détaillé du carrefour sud de Farcy reste prioritaire.

Les emprises publiques de stationnement de plus de 500 m² proches des voies proviennent de la Géoplateforme IGN. Elles donnent leur forme aux aires stationnées, dont le sol reste éclairé dans le jeu. Les orthophotos servent au relevé des contours, du couvert végétal et de la teinte des toits. Seul l’horizon conserve une contribution photographique diffuse. Le dossier des 49 orthophotos détaillées reste disponible pour la production et les comparaisons.

Les scènes des quais ont été recompilées avec un soubassement raccordé à l’altitude du terrain, des dalles avec joints et une finition spécifique des emprises piétonnes relevées. Les quais et abris spécifiques restent issus de leurs relevés. Les rampes, l’ameublement secondaire et les revêtements exacts varient selon les données disponibles.

Les bordures préfabriquées du tronçon Belle-Beille Campus – Le Quai ont un nez chanfreiné, une face texturée et des joints continus sur la tranche. Le modèle suit les emprises des quais et place les bandes podotactiles en retrait du côté des voies. Les mêmes bordures équipent les autres quais compatibles avec ce mobilier, y compris sur les lignes A et C.

## Dépôt Raymond-Perron

L’atelier reprend les emprises BD TOPO et les ouvertures desservies par les voies OSM. Les baies turquoise, le bardage métallique, les poteaux verts et la verrière à oculus ouvert s’appuient sur les [photographies du CAUE de Maine-et-Loire](https://www.caue-observatoire.fr/ouvrage/centre-technique-des-transports/). Le contour de l’esplanade de service est tracé sur la BD ORTHO® IGN. Les implantations de l’éclairage et du repère de remisage sont interprétées pour le jeu. Le repère est aligné sur l’arrêt de la mission.

## Textures des voies et des aiguillages

Sur les sections à double voie, les lits de voie se rejoignent en fonction de l’entraxe et du dévers. Les bordures décoratives et le ruban gris sous les liaisons d’aiguillage ont été retirés. Les empreintes de chaussée atteignant réellement les voies sont calculées avec une couverture sous-pixel pour suivre les rives du revêtement. À Monplaisir, deux cellules de matériau ont été corrigées à partir de l’orthophoto IGN pour restituer la plateforme gazonnée au croisement.

Les huit textures de détail proviennent de deux planches générées par ImageGen. Les variations de luminance et les micro-normales du béton à gravillons, de l’enrobé, du mastic, du gazon, de l’acier poli, de l’oxydation, de la graisse et de l’acier moulé sont empaquetées avec une carte de rugosité par matière. Les valeurs de relief et de rugosité sont reconstituées à partir de la planche. La texture s’ajoute à la finition des matériaux près de la caméra et conserve le même repère métrique sur les surfaces adjacentes.

L’outil `tools/materials/build_angers_track_detail.py` produit l’atlas à partir de `Planche-ImageGen.png` et de `Metaux-ImageGen.png`, archivées avec les sources de la livraison. Les bords de chaque échantillon sont traités pour que le motif puisse se répéter. Une marge et des mipmaps limitent le scintillement à distance.

## Recompiler la carte avec Godot 4.6.3

Depuis la racine du dépôt, après import du projet, exécuter dans un environnement graphique (OpenGL suffit). L’éditeur utilise le rendu pour relire les textures de sol assemblées.

```bash
python tools/import/angers_corridor_surfaces.py
godot --path . --rendering-method gl_compatibility -s tools/edition/bake_angers_map.gd -- all
godot --path . --rendering-method gl_compatibility -s tools/edition/bake_angers_stations.gd
python tools/edition/map_inventory.py
godot --headless --path . -s tests/test_angers_baked_map.gd
```

Le catalogue enregistre les empreintes des couches sources, des secteurs et des ressources partagées. Le contrôle charge chaque scène de ville et de voie avec le moteur, puis vérifie la correspondance avec les clés de tuiles de la couche géographique. Les stations ont leur propre [catalogue](../../data/station_models/angers_2027/baked/angers_stations.json).
