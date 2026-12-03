# Validation et limites de cette livraison

Le code livré étend le jeu existant. Il s'agit d'une édition Angers autonome et
d'un premier secteur amélioré, pas d'une déclaration de jumeau intégral relevé.
Les fichiers sources des autres villes et les banques approuvées sont conservés.

## Qualification du 3 décembre 2026

Le build du commit `69ac1db` embarque le positionnement du voyageur sur les quais et la
réutilisation du classement des secteurs ferroviaires. Les 42 destinations passent le contrôle
géométrique. Avec l'ancien départ, 22 destinations se trouvaient en dehors du quai associé.
[Capture à Allonneau-Dunant](visual/captures/allonneau-dunant-aerien.jpg).

L'APK de la CI pèse 135 293 544 octets. Chaque PCK Windows pèse 273 101 688 octets.
Les contrôles ont vérifié 123 empreintes JSON/BIN dans chacun des trois paquets.
Les runners Windows x64 et ARM64 ont lancé la version portable, installé le MSI, démarré
l'application installée, réparé puis désinstallé le produit. Le moteur a conservé sa signature
Authenticode valide. Les MSI sont distribués sans signature de projet. La CI a utilisé une
clé de développement temporaire pour l'APK. Une mise à jour Android sur place exige la même
clé ; conserver une copie des sauvegardes avant toute désinstallation.

La suite historique s’est terminée avec succès en CI, avec 143 tests Python, 149 réseaux
validés et 5 879 tuiles contrôlées dans 28 villes. La préversion publique propose cinq
téléchargements. Le 3 décembre, une requête HTTP anonyme partielle sur chacun a renvoyé
206 avec la signature binaire attendue (ZIP/APK ou MSI).
[Télécharger la préversion Angers](https://github.com/CorbetQ/tramsim/releases/tag/angers-v0.13.2-build.47087506232).

Les suites de rendu locale et CI ont chacune validé 246 assertions sur 47 cadrages des 12 réseaux, avec Godot
4.6.3, Compatibility et llvmpipe à 1280 × 720. Sur les 40 cadrages au contenu Mobile, les
maximums sont 474 appels de dessin et 512 094 triangles. La qualification d'un téléphone ou
du GPU Snapdragon reste à effectuer. Le premier échec historique avait été tronqué ; les
journaux complets de chaque groupe de vues sont désormais conservés.
[Compilation et rapports natifs](https://github.com/CorbetQ/tramsim/actions/runs/47087506232).

## Mesures de l'instantané du 2 décembre

- 39 tests Python Angers, sans saut avec l'environnement géographique existant ;
  ils couvrent géodésie, staging, APK, routage CI et MNT réels.
- 12 tests Python du packaging Windows historique.
- 52 contrôles dédiés lecture/cache/annulation/éclairage des tuiles ; équivalence
  exacte de 535 blocs de scène et 130 blocs de terrain angevins.
- Régression graphique de préparation asynchrone : 19 contrôles, 133 callbacks
  processus et 132 callbacks de rendu, y compris téléportation et retrait de scène.
- Contrôles de l'édition/import, des vrais maillages de voie et de l'instrumentation.
- Contrôles passager : 34 tactiles, 27 d'intégration et 56 d'accueil/menu.
- Contrôles audio : 28 pour les auditeurs et voix, suites existantes, 80 variantes
  France et 2 variantes Angers. Dix captures du véritable mixeur ALSA, sans écrêtage.
- Quatre suites visuelles ciblées sans échec ; 28 captures de scène, avant/après,
  contenus PC et Mobile, caméra inchangée pour chaque paire.
- Export PC intermédiaire réellement rouvert depuis un dossier vide :
  273 088 480 octets, 122 empreintes géographiques vérifiées et vrai menu démarré.
- Actionlint officiel 1.7.12 sur les deux workflows : zéro erreur.

Les journaux, méthodes et limites des lots sont conservés dans les documents
[géographiques](GEODATA.md), [visuels](visual/VISUAL.md),
[audio](../audio-studio/angers-listeners.md) et [packaging](BUILD.md).

Une exécution locale de `tests/run_all.sh` a couvert notamment géométrie,
rails visibles sur 28 villes, matériels, physique, alimentation, audio et
migrations. Elle a été interrompue par la reprise de l'environnement pendant
`test_scene_data`, avant sa conclusion et avant les tests Python finaux. Elle
**n'est pas comptée comme une suite complète réussie**. Les tests GUI y étaient
explicitement sautés ; leurs essais dédiés sont séparés. Le premier passage de
`quality_profiles` avait révélé trois réglages explicites retirés par une
normalisation du projet ; ils ont été restaurés et la suite a été rejouée verte.

La CI finale doit repartir du HEAD livré, réexécuter les tests, reconstruire APK
et PCK puis vérifier les MSI sur Windows x64 et ARM64. Le PCK local et les
captures restent des preuves de leurs instantanés, pas un substitut aux builds
du HEAD final. Aucun succès CI futur n'est présumé dans ce document.

## Résultats mesurés et portée

| Mesure | Résultat | Ce que cela démontre |
|---|---|---|
| Ouverture scène Angers | environ 259 Ko sur 3,75 Mo lus | lecture partielle, pas résidence complète du conteneur |
| Ouverture terrain Angers | environ 592 Ko sur 2,26 Mo lus | préparation/calage existants avec accès indexé |
| Ralliement, contenu Mobile | 602 037 → 503 163 triangles ; 383 → 374 appels | réduction de contenu rendu dans cette vue logicielle |
| Motifs de joints | MSE corrigée 0, ancien mélange 0,0530 | suppression du dédoublement dans la mire contrôlée |
| Audio voix | 24 maximum Mobile, 26 sous plafond PC32 dans le stress | plafond global fonctionnel sur le scénario testé |
| Contrôleur audio Dummy p95 | 302 : 79→108 µs ; 305 : 74→108 µs | coût supplémentaire explicite du budget, pas un gain CPU revendiqué |
| Nouveaux MNT réels | deux rasters de 640 513 octets, pas50cm | provenance et comparaison possibles, pas terrain runtime remplacé |

Les compteurs FileAccess décrivent des octets demandés, pas les accès physiques
au disque. Les compteurs mémoire du moteur ne sont pas le RSS. Le rendu
Compatibility/llvmpipe et le contenu Mobile simulé ne prouvent aucun FPS
Android/Snapdragon. Les métriques sonores ne valent pas audition humaine.

## Ce qui reste effectivement ouvert

- Reconstruction individuelle de toutes les façades/stations et validation de
  leurs dimensions ; le lot présent corrige surtout matériaux et premier secteur.
- Recalage complet des six discontinuités des anciennes missions et levée des
  incertitudes exposées dans le registre. Le repère canonique est un outil de
  préparation ; aucune couche runtime n'a été déplacée isolément.
- Intégration des MNT50cm après traitement des masques d'ouvrages/bâtiments,
  raccords et propagation cohérente aux routes, bâtiments, quais et voies.
- Découpage fin de toutes les longues arêtes et création GPU entièrement
  principale. Les budgets d'activation sont souples et leurs dépassements mesurés.
- Cuisson et intégration LightmapGI validées sur GPU ; aucune cuisson nouvelle
  n'est revendiquée ici.
- Captations exactes redistribuables des deux séries angevines, acoustique salon
  calibrée et audition des candidats. Les sons approuvés restent en place.
- Échelle manuelle globale100–200%, validation physique des cibles tactiles,
  lecteurs d'écran et contrôles sur appareils ; le layout adaptatif existant et
  les nouveaux contrôles tactiles sont testés en fenêtres simulées.
- Mesures CPU/GPU/RSS/thermique et fonctionnement des pilotes sur les appareils
  Android et le PC Snapdragon réels.

L'accès à la liste des secrets GitHub a été refusé par l'intégration (HTTP403).
Le workflow réutilise les clés Android si elles sont configurées ; sinon son
mode de développement documenté utilise une clé temporaire. Leur présence n'a
pas été déduite de ce refus. Aucun secret n'a été lu, affiché ou commité.

## Retour arrière

Le produit Angers a une identité Android, un dossier utilisateur et des GUID MSI
distincts. Désinstaller cette édition ne doit pas viser TramSim France. Garder
les sauvegardes exportées/importées et revenir à une release Angers antérieure
compatible ; ne pas écraser une sauvegarde d'une version future. Les sources de
base restent accessibles dans l'historique Git au commit `a1478c2`.

## Revue indépendante

La revue a rejoué les tests de cache, édition, passager, voies et fermeture.
Deux risques statiques ont été corrigés avant publication : préchauffage de la
onzième essence (marronnier) avant travailleur et identité des tags par
`github.run_id`, commun à tous les workflows. Les probes avant/après confirment
les deux prototypes du marronnier prêts ; quatre tests valident le routage CI.
Aucun autre défaut bloquant qualifié n’a été trouvé. Cette relecture ne remplace
pas la qualification GPU et Android physique.
Un contrôle complémentaire d'import/reprise a reproduit quatre anciens profils
génériques hors catalogue. Leur résolution est maintenant limitée aux rames
locales embarquées, avec information à la reprise ; le 305 exact reste inchangé.
