# TramSim Angers 2027

Simulateur de conduite du réseau Irigo pour PC Windows 11, en x86-64 et ARM64. Les lignes A, B et C, les stations, les rames et les annonces sont embarquées dans le jeu.

![Citadis 305 en station à Farcy dans le moteur Godot](docs/angers-twin/visual/2027/305_jour.webp)

## Installer sur Windows 11

Télécharger `TramSimAngers2027-x64.msi` pour Intel ou AMD, ou `TramSimAngers2027-arm64.msi` pour Snapdragon. Ouvrir le fichier, cocher **Lancer TramSim Angers 2027** en fin d’installation, puis cliquer sur **Terminer**. Le menu Démarrer propose ensuite un raccourci **TramSim Angers 2027** avec l’architecture installée. Les cartes, les rames, les textures et les sons sont inclus. [Préversions GitHub](https://github.com/CorbetQ/tramsim/releases?q=TramSim+Angers+2027) · [Guide d’installation](docs/angers-twin/WINDOWS.md)

## Prendre les commandes

Depuis l’accueil, choisir **Jour** ou **Nuit** sous **Belle-Beille Campus → Le Quai**. Ce service de la ligne B démarre directement en cabine du Citadis 305 et dessert sept stations.

L’entrée **Dépôt Raymond-Perron** ouvre un service complet en Citadis 305. Levez le pantographe sur la voie de remisage, rejoignez la ligne A et desservez Avrillé-Ardenne. Faites descendre les voyageurs, changez de cabine au repère de retournement, puis rentrez à vide et abaissez le pantographe une fois la rame immobilisée sur sa voie.

Dans **Carrière**, la formation commence à Élysée en Citadis 305. Elle mène à Farcy puis au Quai. Six scénarios couvrent la prise de service, la pointe, la pluie, une dernière desserte, une porte retenue et un service partiel. Les services commerciaux desservent les lignes A, B et C dans les deux sens. Le mode libre donne accès au réseau physique et au dépôt Raymond-Perron.

Les flèches haut et bas commandent le manipulateur, **X** sélectionne le neutre, **Espace** le freinage d’urgence et **O** les portes. **P** commande l’alimentation, **H** les phares, **J** l’éclairage voyageurs, **E** l’essuie-glace, **C** la caméra et **M** le plan. Le menu permet de réaffecter le clavier, les boutons d’une manette et un axe de manipulateur USB.

Les Citadis 302 et 305 reprennent les modèles de Farcy, avec caisses articulées, intérieurs, ouvrants et quatre niveaux de détail. Le Citadis 405 est une étude fictive à sept caisses accessible en exploration sur les départs compatibles.

[Salon du 305](docs/angers-twin/visual/2027/305_salon.webp) · [Pupitre](docs/angers-twin/visual/2027/305_cab.webp) · [Station Élysée](docs/angers-twin/visual/2027/quai_elysee.webp) · [Modèles et conversion](tools/models/farcy_2027/README.md)

## Carte embarquée

Le terrain, les bâtiments et les voies sont livrés sous forme de scènes 3D préparées avant l’export. Le moteur charge les secteurs autour du joueur. Les 535 tuiles urbaines de 400 m couvrent une emprise cumulée de 85,6 km² le long du réseau, avec une densité moindre en périphérie. Un relief à pas de 100 m prolonge l’horizon. Les stations et le dépôt disposent de leurs propres scènes. Les sources comprennent la BD TOPO, les hauteurs dérivées du LiDAR, le RGE ALTI, les voies OpenStreetMap et les services GTFS Irigo. Les façades ordinaires sont reconstituées à partir de volumes et de matériaux types.

[Fabrication de la carte](docs/angers-twin/CARTE-2027.md) · [Inventaire des ressources](data/angers_map_3d/index.json) · [Géodésie et précisions des sources](docs/angers-twin/GEODATA.md)

## Construire depuis les sources

Ouvrir le projet avec **Godot 4.6.3**, importer les ressources puis utiliser **F5**. Le profil de sauvegarde 2027 est distinct de celui des précédentes éditions.

[Compilation, installateurs et mesures de performances](docs/angers-twin/BUILD-2027.md) · [Historique du projet France](https://github.com/CorbetQ/tramsim/blob/cfefebc786/README.md) · [Crédits des données](CREDITS.md)
