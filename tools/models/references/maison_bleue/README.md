# Maison Bleue, angle du boulevard Foch et de la rue d’Alsace

Le modèle suit les neuf sommets de l’empreinte et la hauteur de 26,4 m de l’entité `0,-8:467` du relevé IGN distribué avec le jeu. Les trois côtés sur rue comprennent le pan coupé. Les photographies montrent les sept niveaux d’habitation au-dessus du rez-de-chaussée vitré, les trois bandeaux de la couronne et les changements de couleur de la mosaïque. Les profondeurs successives, la répartition des travées, les ferronneries, la toiture et les vitrines sont des estimations. Les vues de rue datées sont conservées dans le [dossier documentaire de Foch](../../../../docs/angers-twin/foch/references/README.md). [Notice Mérimée PA49000016](https://pop.culture.gouv.fr/notice/merimee/PA49000016).

Les sept JPEG du dossier sont des détails sources sous CC0, issus de deux fichiers originaux de Fab5669. Chaque entrée du registre donne l’empreinte SHA-256 de l’original, le quadrilatère extrait et l’empreinte du détail. Les coordonnées suivent les angles haut gauche, bas gauche, bas droit et haut droit, mesurés sur une image ramenée à 1 040 pixels de large. Pour reproduire un détail, multiplier les huit coordonnées par le rapport largeur originale / 1 040, appliquer la transformation QUAD de Pillow avec interpolation bicubique à la taille indiquée et enregistrer en JPEG avec qualité 95, sous-échantillonnage 0 et optimisation. [Photo 03](https://commons.wikimedia.org/wiki/File:Angers_-_maison_bleue_03.jpg) · [Photo 04](https://commons.wikimedia.org/wiki/File:Angers_-_maison_bleue_04.jpg) · [Licence](https://creativecommons.org/publicdomain/zero/1.0/) · [Registre](crops.json).

Depuis la racine du dépôt, régénérer les trois modèles et l’atlas partagé avec `python tools/models/build_maison_bleue.py`. Le générateur utilise NumPy, Pillow et mapbox-earcut. Les fichiers livrés ont été générés avec NumPy 2.5.4, Pillow 13.0.0 et mapbox-earcut 2.1.0. Les détails photographiques sont enregistrés pour permettre la reconstruction hors ligne.

| Distance au bâtiment | Profil détaillé | Profil mobile |
| --- | ---: | ---: |
| 0 à 68 m | 21 732 triangles | 12 504 triangles |
| 68 à 185 m | 12 504 triangles | 12 504 triangles |
| 185 à 520 m | 3 060 triangles | 3 060 triangles |

Le paquet mobile écarte entièrement le premier GLB et son fichier d’import, soit 1 632 288 octets de modèle source économisés. Le deuxième niveau couvre les premiers 185 m, y compris si le joueur active les options graphiques élevées. Chaque niveau comporte trois surfaces opaques. L’atlas commun de 1 024 × 2 048 px est importé avec mipmaps et compression GPU. Le test `godot --headless -s tests/test_angers_maison_bleue.gd` vérifie les surfaces, la texture réellement importée, les distances, le nombre de triangles et l’ancrage des deux profils.
