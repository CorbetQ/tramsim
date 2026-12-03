# Revêtements du boulevard Foch

À proximité de Foch–Haras et de Foch–Maison Bleue, le sol utilise les axes unidirectionnels publiés par Angers Loire Métropole. L’extrait contient sept tronçons de la voie 548. Le modèle garde uniquement les portions dans un rayon de 64 m autour des deux stations, documentées par les vues de rue. Les axes et le sens des aménagements proviennent du jeu de données. Leur largeur, le rythme du marquage et la teinte de l’enrobé ont été estimés visuellement. Les surfaces mobilisées dans le jeu mesurent 98 m² de bandes cyclables, 504 m² de couloirs bus-vélo et 11 m² de séparateurs blancs. [Extrait ALM sous ODbL 1.0](../../../data/scenes/angers_foch_surfaces.json) · [Catalogue public ALM](https://data.angers.fr/explore/dataset/voies-cyclables-angers-loire-metropole/) · [Vues Panoramax de mw014, 19 avril 2026](references/origine.json).

La surface piétonne de Maison Bleue reprend le contour tracé sur la BD ORTHO et le projette sur 368 m² de sol ou trottoir du maillage existant. Le rail, le gazon de la plateforme et les carrefours conservent leurs matériaux. Les contours et les triangles sont accessibles dans le dépôt. [Données et liens WMS IGN](../../../data/station_models/angers.json) · [BD ORTHO, Licence Ouverte 2.0](https://geoservices.ign.fr/bdortho).

## Reconstruction

Depuis la racine du dépôt, utiliser Python 3.12 avec les versions de NumPy et Shapely utilisées pour le contrôle binaire. Les roues officielles Shapely 2.2.0 incluent GEOS 3.14.1. Le fichier de contraintes s’applique uniquement à la préparation des finitions.

```bash
python -m pip install -r tools/import/requirements.txt -c tools/import/foch_constraints.txt
python tools/import/foch_ground.py
python tools/import/foch_ground.py --check
godot --headless --path . --script res://tests/test_foch_ground.gd
```

Le préparateur découpe 90 faces appartenant à deux tuiles. Les nouveaux sommets sont enregistrés en coordonnées barycentriques de la face source. En jeu ils reçoivent sa pente, sa normale, son altitude et ses UV métriques. Les indices d’origine permettent à la vue de reprendre une face ordinaire si sa topologie a changé. Les bordures sont produites par le moteur de voirie. On conserve une surface de rendu par tuile. Le fichier FSF1 occupe 24 700 octets. Il comprend une table de tuiles, puis un index de face, ses trois indices de sommet, son matériau et la liste des triangles de remplacement avec leur finition.

La commande de contrôle reconstruit le binaire hors ligne à partir de l’extrait ALM et du maillage d’Angers. Le test Godot vérifie les mètres carrés, l’absence de perte ou double couverture, l’accord des normales avec le sens des faces émises et la concordance altimétrique (tolérance de 1 mm).
