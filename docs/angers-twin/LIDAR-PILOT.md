# Pilote de terrain réel : Ralliement et Foch–Maison Bleue

Deux extraits **réellement téléchargés** de MNT LiDAR HD IGN sont conservés dans
`data/geography/angers_lidar_pilot/`. Chaque GeoTIFF float32 couvre 200 × 200 m
avec des pixels de 50 cm (400 × 400), soit **640 513 octets**. Le total des deux
originaux est **1 281 026 octets** ; aucun nuage de points complet n'a été chargé.

![Deux extraits MNT réellement acquis](lidar-pilot-preview.webp)

Cette figure représente des données altimétriques de préparation. **Ce n'est pas
une capture de TramSim**, une carte de bâtiments ni une validation de précision.

## Provenance et géoréférencement

- Producteur : **IGN**, MNT LiDAR HD sous [Licence Ouverte 2.0](https://www.etalab.gouv.fr/licence-ouverte-open-licence/).
- Service officiel WMS `data.geopf.fr/wms-r`, couche
  `IGNF_LIDAR-HD_MNT_ELEVATION.ELEVATIONGRIDCOVERAGE.LAMB93`.
- Grille : Lambert-93, **EPSG:2154** ; altitudes normales **IGN69**, d'après les
  métadonnées IGN. Aucune conversion de hauteur GNSS n'a été inventée.
- La dalle `0432-6714` annoncée par le catalogue porte une acquisition au
  **14 janvier 2025** et une édition au **13 juin 2025**. Le WMS vivant n'est pas
  épinglé à cette édition : les empreintes des réponses acquises le
  **2 décembre 2026** fixent les octets réellement étudiés, pas une promesse sur
  les réponses futures du serveur.
- Les URLs exactes, dates UTC de récupération, tailles et SHA-256 sont dans
  `data/geography/angers_lidar_pilot/sources.json`. Le rapport dérivé est
  `data/geography/angers_lidar_pilot.json`.

Le lecteur contrôle le type float32, les tags GeoTIFF, le repère, le pas et
l'emprise demandés. Il refuse les images RGB d'altitude, données sans valeur,
réponses trop volumineuses et redirections vers un autre hôte. Les fichiers
existants non catalogués ou modifiés ne sont jamais écrasés.

## Comparaison au terrain livré

Le contrôle échantillonne chaque emprise tous les 5 m (1 600 points/site) et lit
seulement les blocs nécessaires du fichier `angers_ground.bin`. Les altitudes
du TIN stocké sont interpolées barycentriquement puis augmentées de `alt0`.
Le calcul précède les nivellements de voies appliqués à l'exécution.

| Sous-ensemble hors voies/eau | Ralliement | Foch–Maison Bleue |
|---|---:|---:|
| Points comparés | 1 260 | 1 150 |
| Différence médiane MNT − TIN | +0,027 m | +0,030 m |
| P95 de la différence absolue | 0,454 m | 0,436 m |
| Différence absolue maximale | 1,705 m | 1,611 m |
| RMSE de désaccord | 0,222 m | 0,206 m |

Il s'agit de **désaccords entre produits dérivés**, pas d'une mesure d'erreur
absolue. Le sous-ensemble exclut 16 m autour des axes de voies ainsi que les
matériaux eau, plateforme et ballast. Il ne remplace pas un masque complet des
ouvrages et des bâtiments : le MNT peut interpoler sous les bâtiments et les
différences locales doivent être examinées sur les sources.

## Intégration et conservation de l'existant

**Aucun fichier de réseau, TIN ou profil de voie n'a été modifié.** Les deux
extraits sont des sources préparatoires contrôlées, exclues des exports comme
les autres données brutes géographiques.

Un remplacement direct des hauteurs est volontairement absent : il risquerait
de déplacer les quais, d'enterrer les rails et de créer une couture de 200 m.
Pour intégrer un secteur, il reste à remailler les surfaces depuis ce MNT en
conservant les bordures contraintes, masques d'ouvrages, raccords communs et
contrôles de gabarit. Les différences maximales d'environ 1,7 m ne constituent
pas une autorisation de modifier les rails.

## Reproduction

Les outils utilisent les dépendances déjà déclarées dans
`tools/import/requirements.txt` : NumPy, Pillow et Brotli. Aucune inférence IA,
API payante ni connexion en session de conduite n'est nécessaire.

```sh
# Réexamine les originaux versionnés sans réseau.
python tools/import/angers_lidar_pilot.py report \
  --output build/angers-lidar-pilot-recheck.json

# Collecte explicite dans un nouveau dossier ; ≤ 2 Mio/réponse, deux requêtes.
python tools/import/angers_lidar_pilot.py fetch \
  --output build/cache/angers-lidar-new
python tools/import/angers_lidar_pilot.py report \
  --originals build/cache/angers-lidar-new \
  --output build/angers-lidar-new-report.json

python -m unittest discover -s tests -p test_angers_lidar_pilot.py -v
```

Une nouvelle réponse WMS peut différer : conserver son rapport et ses originaux
séparément, comparer puis revoir les changements. Ne pas remplacer silencieusement
le catalogue ni régénérer les données de conduite.
