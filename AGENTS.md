# TramSim

## Édition Angers

Cette branche utilise `data/editions/angers.json` et `GameEdition` comme contrat
de catalogue. Les services proposent les deux variantes angevines réelles, Citadis 302 et 305. Le 405 fictif est livré pour le mode libre.
Conserver les sources France et exécuter leurs régressions avec
`TRAMSIM_EDITION=france`. Les tests spécifiques Angers choisissent leur édition.

Production : `python tools/edition/build.py stage --platform pc --output build/angers/pc`
pour Windows, puis `validate --stage …`. Lire `docs/angers-twin/BUILD-2027.md`.
Ne jamais lancer `tools/packs/packs.py stock` sur le staging autonome : cela
réexclurait les données embarquées. Ne pas supprimer les autres villes du dépôt
pour gagner de la place dans le paquet ; le staging calcule les dépendances.

Géographie : `python tools/qa/angers_twin.py --check --output build/angers-geodata.json`.
Lire `docs/angers-twin/GEODATA.md` ; aucune modification d'un seul repère/couche
sans migration de l'ensemble et des checkpoints. Les lacunes restent signalées.

Streaming : ne jamais attendre activement un worker graphique depuis le thread
principal. Les préparations complètes passent par
`await CityScene.prepare_region(city, center, cancellation, timeout_msec)` ;
le gameplay utilise l'ordonnanceur asynchrone, avec cache et métriques bornés.

Livraison : commits de sauvegarde `[skip ci]`, commit final + workflow `angers-2027.yml`.
Aucune PR ni fusion automatique. Les captures logicielles et bancs Dummy ne
prouvent pas des FPS Android/ARM64 ni une validation perceptive des sons.

Pour les modifications audio, lire [tools/audio/AGENTS.md](tools/audio/AGENTS.md)
et [docs/audio-studio/README.md](docs/audio-studio/README.md).
La commande de production est `python tools/audio/studio.py`.
Préserver les profils approuvés et les originaux ; les banques candidates ne doivent
pas remplacer une captation existante sans écoute et validation humaine.

Pour le rendu PBR et les rames HD, lire [docs/CDC_REFONTE_VISUELLE.md](docs/CDC_REFONTE_VISUELLE.md),
[le contrat de modèles](docs/refonte-visuelle/stock_manifest.md) et
[le rapport P2](docs/refonte-visuelle/p2/README.md).
Audit hors ligne : `python tools/models/stock/audit_stock.py` ; tests : `tests/test_stock_hd.gd`
et `tests/test_render_budgets.gd` dans Godot 4.6.3 avec affichage OpenGL.
Conserver le profil Mobile dès la construction, le repli complet et les animations.
Les atlas de livrée contiennent des UV constants : conserver leur filtrage trilinéaire pour éviter
les pointillés en GLES ; contrôler les captures PC et Mobile avant livraison.

Catalogue et peinture : lire `docs/catalogue-liveries/README.md`. Tests Godot :
`tests/test_livery_catalogue.gd`, `tests/test_livery_ui.gd`, `tests/test_family_fronts.gd`.
Faces HD : `data/rolling_stock/front_profiles.json` et `tools/models/stock/specs.py`.
Ne pas remplacer une face spécifique par le plan donneur d'un type court/long.
Conserver les concepts signalés comme fictifs, la compatibilité d'alimentation et les originaux.
Après génération HD, lancer `python tools/models/stock/export_livery_layouts.py`.
Pièces : `python tools/models/stock/build_kits.py`, puis Godot `tools/models/export_native_parts.gd`,
puis `python tools/models/stock/bake_native_liveries.py`. Attendre chaque génération avant l’import.
Un kit par design (angers_x05, angers_x02, nantes_x05), jamais par longueur ; 205/305/405 sont
des paramètres d’assemblage. Ne pas copier les modèles lors d’un changement de type ou de peinture.
Audit : `python tools/models/stock/audit_parts.py` ; test : `tests/test_tram_parts.gd`.
Irigo : portes par face 1–2–0–2–1 (302 : simples aux extrémités, 305 : doubles).
Ne pas appliquer cette règle à Nantes : le 405 a 2–0–2–0–2–0–2 portes par face.
Jonction toit/face : `tests/test_roof_junction.gd` inspecte les sommets des GLB livrés
et les dépassements de cabine dans les deux sens, tous les LOD PC/Mobile.
Génération HD seule : `python tools/models/stock/build_kits.py --hd-only` préserve les kits natifs.
Les carénages hauts reposent sur le pavillon de caisse, jamais en avant de sa jonction avec le nez.
