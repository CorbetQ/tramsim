# Réexporter le matériel roulant d’Angers

Les trois GLB de référence du configurateur Farcy fournissent la géométrie corrigée et ses matériaux. Les fichiers Blender V3 fournissent les repères des essuie-glaces, des sièges et des commandes. Le jeu utilise les GLB dérivés versionnés dans `assets/models/rolling_stock/farcy_2027/`. Il charge leurs textures partagées depuis le sous-dossier `textures/` de chaque variante.

Les caisses utilisent le mètre. Leur axe avant est −Z, la droite du conducteur est +X et le haut est +Y. Chaque caisse pivote sur la voie. Les positions des vantaux et des sièges se rapportent aux modules d’origine. La caméra et les commandes auxiliaires du pupitre sont des adaptations pour le jeu. Le Citadis 405 représente une étude fictive à sept caisses.

| Rame | Longueur × largeur du modèle | Caisses | Portes par côté | Sièges positionnés | Triangles LOD0 / LOD1 / LOD2 / LOD3 |
| --- | --- | ---: | ---: | ---: | --- |
| 302 | 32,40 × 2,40 m | 5 | 6 | 48 | 179 926 / 41 625 / 9 077 / 226 |
| 305 | 33,00 × 2,40 m | 5 | 6 | 54 | 234 213 / 56 821 / 9 161 / 226 |
| 405 | 44,00 × 2,65 m | 7 | 7 | 84 | 211 220 / 46 667 / 9 905 / 310 |

Le test géométrique isole le vitrage orienté vers l’avant de la première caisse dans les maillages importés par Godot. Il vérifie une hauteur de 1,832 m pour le 302, 1,847 m pour le 305 et 1,903 m pour le 405, avec une tolérance de 2 cm. Ces mesures décrivent les modèles de référence.

## Reconstruction

Récupérer les trois fichiers `Citadis_{302,305,405}_Irigo_V3.blend` et les trois `{302,305,405}.glb` du site Farcy. [Modèles sources](https://drive.google.com/drive/folders/1AkwEQn4ldKPIuk2x9hYxyoX0Ne1uCxWv) · [Archive du configurateur](https://drive.google.com/open?id=1pOfnen9i__xnuofr67jtXYLghxzA5Iua)

Depuis la racine du dépôt, remplacer les chemins `/chemin/…` par les dossiers contenant les fichiers sources. Blender, Node.js et npm servent uniquement à la reconstruction.

```sh
blender -b -t 1 -P tools/models/farcy_2027/extract_anchors.py -- /chemin/blend /tmp/farcy-anchors.json
npm ci --prefix tools/models/farcy_2027
node tools/models/farcy_2027/build.mjs /chemin/glb /tmp/farcy-anchors.json assets/models/rolling_stock/farcy_2027
godot --headless --editor --import
godot --headless -s tests/test_farcy_2027_stock.gd
```

Le test instancie chaque variante depuis le catalogue de l’édition Angers et contrôle les matériaux de la caisse, les quatre distances de détail, les ouvertures côté quai, la montée du pantographe, les girouettes, les feux, les essuie-glaces, les commandes de cabine et les points d’assise.
