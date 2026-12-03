# TramSim Angers — édition autonome

Branche : `codex/angers-digital-twin`. Base auditée :
`a1478c25bd62deedea30134f57667f9e0fb98b4b`, qui comprend déjà les correctifs
Windows x64/ARM64 et la refonte PBR. Cette édition conserve les systèmes du jeu
et les sources générales. Elle ne prétend pas avoir relevé toute la ville.

[Télécharger les préversions Angers pour Android, Windows ARM64 et x64](https://github.com/CorbetQ/tramsim/releases?q=angers-v&expanded=true).

## Utiliser et produire

- [Installation, staging, exports et CI](BUILD.md).
- [Validation exécutée et travail restant](VALIDATION.md).
- [Géodésie, données et lacunes mesurées](GEODATA.md).
- [Deux extraits réels MNT LiDAR HD et comparaison au terrain actuel](LIDAR-PILOT.md).
- [Boulevard Foch en jeu, comparaisons avant/après et photographies géolocalisées](foch/README.md).
- [Comparaisons visuelles et photos réelles](visual/VISUAL.md).
- [Auditeurs et démonstrations du vrai mixage Godot](../audio-studio/angers-listeners.md).

En développement, lancer Godot depuis la racine : l'édition par défaut propose
Angers uniquement. `TRAMSIM_EDITION=france` conserve l'accès aux sources
multi-villes pour leurs régressions. Ce réglage n'ajoute pas les ressources
absentes d'un export Angers.

Le catalogue expose les Citadis 302/X02 et 305/X05 réels. Les kits restent
modulaires ; leurs faces, portes, intérieurs, animations et l'éditeur de livrée
sont conservés. Les compositions fictives et les autres réseaux ne figurent pas
dans les installations Angers.

Le menu propose **Conduire**, **Voyager** et **Explorer**. Mission et libre restent
accessibles dans la préparation du départ ; les voies de dépôt sont conservées.
Le catalogue est accessible en second niveau. Les sauvegardes sont stockées dans
le dossier distinct `TramSimAngers`. L'import depuis Réglages copie et migre le
JSON sans modifier son original, conserve l'historique et sauvegarde l'ancien
fichier de destination. Les reprises d'autres villes restent indisponibles.
Une ancienne rame absente de l'édition est remplacée par une rame locale lors
de la reprise, avec un message ; son historique et le fichier d'origine restent
conservés. Aucun profil générique non embarqué ne doit contourner le catalogue.

## Streaming local

La lecture TSC4/TGR utilise les tables d'offsets et `FileAccess.seek`, sans garder
les conteneurs complets. Les caches des blocs, tuiles terrain et corridors sont
bornés en octets. L'éviction du décor est indépendante des voies logiques et de
la simulation. Les métriques distinguent octets demandés à FileAccess et I/O
physique du système, qui n'est pas mesuré ici.

Tous les modes activent le chargement asynchrone. Les demandes obsolètes sont
écartées après changement de génération, téléportation ou fermeture. Les halos
ne sont publiés que sur le thread principal ; leurs positions sont retirées
quand les tuiles disparaissent.

Les rails/LAC de l'édition Angers sont construits dans des groupes de rendu
jetables au voisinage du joueur. Les quais, signaux, états des aiguilles,
alimentation et graphes conservent leur identité. Les maillages éloignés sont
libérés puis reconstruits au retour, au lieu d'être simplement masqués.

Une seule passe classe les emprises des voies par distance. Le jeu conserve la
file de construction entre les images. Il recalcule ce classement dès que le
déplacement peut faire franchir un seuil de visibilité, de préchargement ou
d’éviction, ainsi qu’au changement d’arête prioritaire ou de distance de vue.

Le microbenchmark suivant isole ce calcul CPU sur les 326 emprises angevines.
Les conteneurs vides excluent le temps de construction des maillages. Sur Linux
headless avec Godot 4.6.3, 1 800 appels immobiles au Ralliement ont demandé un
seul classement et 1 800 déplacements successifs de 22 cm en ont demandé 212.
Le temps par appel au 95e percentile est passé de 507 à 1 µs à l’arrêt et de
505 à 224 µs en mouvement lors de la comparaison locale. Le cumul des secteurs
visibles est resté identique dans les deux parcours (63 000 et 45 327).

```sh
godot --headless --path . -s tests/audit/angers_sector_probe.gd
```

Les budgets d'activation sont **souples** : une ancienne arête ou tuile
indivisible peut les dépasser. Les coûts sont enregistrés, pas masqués. La
subdivision intégrale des longues arêtes à 100–200 m et le passage de toute
création GPU sur le thread principal ne sont pas déclarés terminés.

Ne jamais joindre un worker graphique inachevé depuis une préparation synchrone.
Pour une capture ou un contrôle exigeant tout le voisinage :

```gdscript
var ready := await CityScene.prepare_region(city, center)
if not ready:
    # Annulation, changement de destination, retrait ou expiration : pas de faux prêt.
    return
view.warm_track_sectors(center) # préparation explicite de diagnostic
```

Le gameplay utilise les mises à jour budgétées, sans cette dernière préparation
synchrone de diagnostic. Les téléportations de l'exploration et du passager ne
bloquent plus sur `warm()`.

## Contrôles

```sh
TRAMSIM_EDITION=france GODOT=godot tests/run_all.sh
python -m unittest discover -s tests -p 'test_angers_*.py' -v
python tools/qa/angers_twin.py --check --output build/angers-geodata.json
```

Les tests ajoutés couvrent l'édition et les imports de sauvegarde, l'équivalence
des blocs géographiques, les budgets LRU, les générations et annulations, les
halos après revisites, les maillages de voie, l'audio, le tactile et les matériaux.
Les tests GUI restent distincts des tests headless ; les captures audio refusent
Dummy. Les benchmarks ne doivent jamais écrire dans une sauvegarde de joueur.

## Objectifs matériels restant à qualifier

| Profil | Cible | Plafond de rendu | RAM processus |
|---|---|---|---|
| PC dédié | 60 images/s | 3 000 appels / 8 M triangles | 6 Go |
| Windows ARM64 | 45 images/s, seuil 30 | 2 000 appels / 3 M triangles | 4 Go |
| Android | 30 images/s, seuil 25 | 600 appels / 800 k triangles | 2 Go |

Ce sont des objectifs du cahier des charges, pas des performances mesurées sur
ces appareils. Relever modèle, OS, pilote, résolution, qualité et conditions
thermiques avant une comparaison. Sur mémoire unifiée, ne pas additionner RAM
et mémoire GPU partagée comme des réserves indépendantes.

Pour un appareil Android autorisé, l'outil existant accepte l'identifiant de
cette édition :

```sh
python tools/perf/android_benchmark.py devices
python tools/perf/android_benchmark.py capture --help
# Utiliser --package fr.tramsim.game.angers et un serial vérifié.
# Une capture physique nécessite explicitement --restart après la partie.
```

## Limites de fidélité et poursuite

Le lot géographique fournit un repère canonique et des mesures reproductibles ;
il ne déplace pas isolément les couches existantes. Des discontinuités de mission,
largeurs de quai estimées et références anciennes restent exposées dans l'audit.
Le travail visuel présent corrige des défauts de matériaux et un premier secteur
documenté ; toutes les façades et stations ne sont pas des relevés individuels.

Les banques approuvées sont préservées : le 302 comprend une captation apparentée,
le 305 reste modélisé. Le nouveau salon possède un routage spatial distinct mais
pas une calibration acoustique angevine mesurée. Aucune signature exacte ou
audition humaine n'est revendiquée sans preuve.

Les sources ouvertes servent la préparation hors ligne. Les données privées du
jumeau ALM, les plans d'exploitation et les enregistrements à droits inconnus ne
sont pas distribués. Aucun service payant ni inférence pendant une partie.
