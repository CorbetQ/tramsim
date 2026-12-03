# Angers : repères, sources figées et audit du corridor

Ce lot apporte un repère de préparation Lambert-93, un adaptateur réversible du
repère livré et un audit reproductible des données existantes. Il ne remplace ni
les rails, ni les bâtiments, ni les textures, ni les sauvegardes. Le jeu conserve
ses coordonnées actuelles. L’audit initial a consulté 3 922 octets de métadonnées IGN.
Deux extraits ultérieurs de terrain à 50 cm ont été comparés aux hauteurs du jeu
au Ralliement et à Foch. Le terrain embarqué conserve ses données initiales.
[Mesures et provenance des extraits](LIDAR-PILOT.md).

Le [registre](../../data/geography/angers_twin.json) fixe 21 fichiers par SHA256,
taille, provenance, licence et limites. Le [rapport JSON](geodata-audit.json)
contient les résultats calculés, les identifiants de nœuds/arêtes problématiques,
les 42 stations, le dépôt et les sections d'ouvrage. Les sources livrées sont
référencées au commit `a1478c25bd62deedea30134f57667f9e0fb98b4b`.

## Exécution

L'audit et ses tests utilisent uniquement la bibliothèque standard Python :

```sh
python tests/test_angers_geoframe.py
python tools/qa/angers_twin.py --check --output build/angers-geodata-audit.json
python tools/qa/angers_twin.py --check --check-report docs/angers-twin/geodata-audit.json --output build/angers-geodata-recheck.json
```

`--check` retourne 1 si un fichier figé a changé/disparu ou si la structure du
graphe est invalide. Les lacunes documentées restent présentes dans le rapport :
un code 0 ne certifie pas la fidélité réelle du réseau. `--check-report` exige
aussi l'égalité du rapport calculé avec la référence. La référence et la sortie
doivent être deux fichiers différents ; une sortie ne peut pas écraser une
source verrouillée ou le registre.

Après une mise à jour des sources **revue et documentée**, actualiser le registre
et le rapport explicitement :

```sh
python tools/qa/angers_twin.py --freeze-inputs --check --output docs/angers-twin/geodata-audit.json
```

Cette commande modifie les hashes du registre et le rapport, jamais les couches
cartographiques. Ne pas l'utiliser pour faire disparaître une divergence sans
en comprendre la cause. Les dates, licences et limites du registre demandent
toujours une revue ; elles ne sont pas inventées par le calcul d'un hash.

L’inventaire relie les stations du jeu aux quais par l’identifiant numérique de leur voie OSM.
Cette jointure retrouve les deux quais d’Avrillé-Ardenne, de Hauts de St-Aubin, de St-Gilles et
de St-Serge Université malgré leurs variantes de nom. Elle contrôle l’affectation des 79 quais aux
42 stations et signale les identifiants absents, inconnus ou affectés plusieurs fois.

## Contrat de coordonnées

[`geoframe.py`](../../tools/import/geoframe.py) prépare les données en
**RGF93/Lambert-93 EPSG:2154**, avec hauteur normale **IGN69 EPSG:5720**.
Le calcul direct/inverse Lambert conforme conique est contrôlé sur dix points
indépendants produits par PROJ 9.8.1 / pyproj 3.8.0, d'Angers à Brest, Lille,
Paris, Marseille et la Corse. PROJ a servi à la validation, sans devenir une
dépendance du jeu ou de l'audit.

L'entrée géographique de la projection est RGF93 (EPSG:4171). Les nombres
géographiques des archives étiquetées WGS84 sont interprétés comme RGF93 pour la
préparation : **aucune transformation de réalisation/époque géodésique n'est
appliquée**. Le calcul ne donne donc pas une précision centimétrique aux sources.
Il n'effectue aucune conversion d'altitude ellipsoïdale GNSS vers IGN69.

Le repère livré reste la projection sphérique locale de rayon `6371008.8 m`,
`+x` vers l'est, `+z` vers le sud et `y = H - alt0`. L'adaptateur explicite prend
`(x,z,y)` et retourne `(E,N,H)` ; l'ordre figure dans le registre calculé. Le
test parcourt les **14 091 sommets physiques** et vérifie l'aller-retour sans
modifier les données. Il contrôle une erreur numérique, pas une erreur terrain.

La ligne B utilise volontairement une origine différente. Le contrat
`LegacyFrame.affine_to()` reproduit la translation et le facteur
`cos(latitude cible) / cos(latitude source)` déjà utilisés par
`CityScene.align_to_origin()`. Une simple translation serait insuffisante.
Le rapport inventorie chaque repère et son adaptation vers le réseau physique.

Toute migration moteur future doit traiter ensemble rails, missions, quais,
scènes, terrain, mobilier, caches spatiaux et ancres de sauvegarde. Ce lot
**n'active pas** cette migration et ne convertit pas une seule couche isolément.

## Ce que l'audit mesure aujourd'hui

| Mesure | Résultat des fichiers figés |
|---|---:|
| Réseau physique | 326 arêtes, 290 nœuds, une composante connexe non orientée |
| Voies de service | 64 arêtes |
| Stations | 42 noms, 84 positions directionnelles, 79 quais |
| Largeurs et hauteurs de quai estimées | 79 sur 79 pour chaque dimension |
| Signalisation réelle enregistrée | 0 signal |
| Jointure maximale physique | 0,583 mm horizontal, 0 mm vertical |
| Déplacement maximal des extrémités par rapport aux nœuds OSM archivés | 0,641 m |
| Références de rue | 133 entrées, dont une référence Commons à licence non explicitée |
| Objets ferrés IGN archivés | 42, tous avec attributs de précision 2,5 m XY et 1,5 m Z |

### Où le voyageur arrive sur le quai

Dans le réseau physique angevin, le mode passager triangule les emprises des
quais et interpole l’altitude de leurs sommets. La maquette spécifique du
Ralliement ajuste aussi ses bordures au gabarit ferroviaire. Le choix de station et l’arrivée à pied
utilisent en priorité le quai directionnel associé à `stop_area.osm_way`. Pour
St-Gilles, Hauts de St-Aubin et St-Serge Université, les profils de station
rattachent explicitement les noms GTFS aux quais OSM. Le jeu y choisit la
plateforme dont le point d’arrivée est le plus proche du repère d’arrêt.
La caméra regarde vers la voie desservie au moment de l’arrivée. Le voyageur
reprend ensuite librement son orientation.

Avec l’ancien placement à trois mètres vers l’est, 22 des 42 destinations
tombaient hors du quai associé, dont Allonneau-Dunant à 5,82 m de son bord.
Le test Godot `tests/test_passenger_mode.gd` vérifie maintenant les 42 points
dans leur propre emprise et à l’altitude du quai. Les deux quais **Les Gares**
portent les tags OSM `bridge=yes` et `layer=1` (ways 197501765 et 835015304).
Une personne située plusieurs mètres sous le quai conserve son niveau de marche.

Les 79 plateformes du relevé embarqué proviennent de chemins OSM ouverts sans
largeur renseignée. Les 3 m de largeur et les 30 cm de hauteur restent des
hypothèses de modélisation. Source ODbL et date du relevé dans le
[manifeste géographique](../../data/geography/angers_twin.json).

Le déplacement par rapport aux nœuds OSM mesure principalement le traitement du
tracé livré ; il ne valide pas la position absolue sur le terrain. Les attributs
IGN sont conservés sans les remplacer par une précision supposée meilleure.

| Distance des sommets de mission à la polyligne physique la plus proche | P95 | Maximum |
|---|---:|---:|
| A | 2,382 m | 6,441 m |
| B | 3,954 m | 6,925 m |
| C | 3,109 m | 4,319 m |

Cette comparaison transforme chaque ligne depuis son propre repère. Elle est
pondérée par les sommets uniques, et non par la longueur ; elle mesure une
divergence entre deux représentations livrées. Elle ne reconnaît pas encore la
bonne voie dans une paire parallèle et ne constitue pas un recalage automatique.
Le rapport localise six nœuds de missions présentant des discontinuités de plus
de 1 cm : les rebroussements simplifiés comportent des écarts proches de 60 m.
Une correction exige la vérification des itinéraires et de la reprise des
missions/sauvegardes ; ces écarts restent visibles ici.

Le corridor de **200 m de part et d'autre** des polylignes physiques projetées
représente environ **8,739 km²**. Son estimation sur grille de 25 m est encadrée
par **8,013–9,465 km²** : les bornes ajoutent/retirent la demi-diagonale d'une
cellule au seuil de distance. Cette grille sert à l'estimation de surface,
jamais de résolution du terrain. Les intersections exactes segment/capsule avec
les carrés de 400 m donnent **114 tuiles de préparation** ; leurs indices sont
en Lambert-93 et ne doivent pas être utilisés comme indices des tuiles moteur.
Le corridor existant du décor est de 220 m ; l'inventaire de 200 m ne le réduit
pas et n'en prouve pas une nouvelle couverture.

Six sections physiques portent un attribut pont ; aucun tunnel n'est enregistré.
Une section ne correspond pas nécessairement à un ouvrage distinct. Les Gares,
les deux franchissements de la Maine et le dépôt demandent une validation
séparée du sol, du tablier, de la plateforme et des quais.

## Sources disponibles et prochaine préparation

- [LiDAR HD IGN](https://www.data.gouv.fr/datasets/nuages-de-points-lidar-hd) :
  [réponse de catalogue conservée](lidar-metadata-sample.json) pour les dalles
  `0432-6714` et `0432-6715`, acquisition le 14 janvier 2025, édition le 13 juin
  2025, mission `24LHDFH2`, classement `IGN_AUTO_V5`. Les liens COPC et
  MNT/MNS/MNH à 50 cm sont présents ; les rasters du pilote proviennent de requêtes WMS séparées et documentées.
  L'original de réponse est gardé dans `build/cache/angers-twin/`, ignoré par Git,
  et son SHA256 est inscrit dans la preuve. La consultation de deux dalles ne
  certifie pas la couverture complète ni la densité locale.
- [BD ORTHO](https://www.data.gouv.fr/datasets/bd-ortho-r) : produit national
  annoncé à 20 cm sous LO 2.0 ; figer le millésime local par le graphe de
  mosaïquage avant extraction. Une date de consultation WMS n'est pas la date du
  cliché. Les façades ne peuvent pas être restituées avec les seules images de
  toiture.
- [BD TOPO](https://www.data.gouv.fr/datasets/bd-topo-r) : bâtis, voirie, eau et
  ouvrages ; garder les attributs de précision par objet.
  [RGE ALTI](https://www.data.gouv.fr/datasets/rge-alti-r), dont la mise à jour est
  arrêtée en 2024, reste un repli explicite avec masque de provenance/nodata.
- [Irigo](https://transport.data.gouv.fr/datasets/angers-loire-metropole-reseau-irigo-gtfs-gtfs-rt-siri)
  et [OSM](https://www.openstreetmap.org/copyright) : conserver séparément service
  commercial et graphe des voies ; vérifier l'affectation de chaque mission au
  graphe physique avant remplacement des axes GTFS.
- [Panoramax](https://docs.panoramax.fr/how-to-contribute/use-panoramax/) :
  compléter le registre existant par des amers mesurés et vues récentes ; les
  métadonnées GPS de deux références contrôlées annoncent 4–5 m, insuffisants
  pour servir seules de points de contrôle. Les licences varient par image.
- [Jumeau ALM existant](https://www.angersloiremetropole.fr/medias/66059-anticiper-les-crues-grace-au-jumeau-numerique/index.html) :
  l'existence des photographies obliques et du jumeau est confirmée ; accès,
  export et droits de redistribution dans le jeu restent à confirmer.

La prochaine collecte peut découper MNT/MNS/MNH au corridor et réserver les
lectures COPC aux stations/ouvrages. Elle devra enregistrer l'acquisition,
l'édition, la requête, le checksum, la licence, le repère et le masque de qualité,
puis compiler des packs hors ligne. Les données brutes ne doivent pas devenir
une dépendance réseau du jeu. L’édition vise le réseau actuel. Pour vérifier des cibles submétriques, il reste à
dater chaque couche et à obtenir des contrôles indépendants. Pas raster,
réversibilité numérique, cohérence visuelle et exactitude terrain sont quatre
mesures distinctes.
