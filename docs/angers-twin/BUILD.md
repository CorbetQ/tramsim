# Édition Angers : production et vérification

Cette édition contient les lignes A/B/C, le réseau libre et le dépôt, les données
de décor angevines et les seuls Citadis 302/X02 et 305/X05 Irigo. Elle utilise les
deux kits de caisses existants ; les variantes fictives et les autres villes ne
sont pas livrées. Le code général et les sources multi-villes restent dans le dépôt.

## Préparer une installation autonome

Depuis la racine, Python 3.12 et Godot 4.6.3 :

```sh
python tools/edition/build.py stage --platform pc --output build/angers/pc
python tools/edition/build.py stage --platform mobile --output build/angers/mobile
python tools/edition/build.py validate --stage build/angers/pc
python tools/edition/build.py validate --stage build/angers/mobile
godot --headless --editor --path build/angers/pc --import
godot --headless --editor --path build/angers/mobile --import
```

Le dossier de sortie doit être neuf. L'outil refuse un dossier existant et ne
supprime jamais un ancien build. Pour recommencer, choisir un autre dossier ou
supprimer uniquement le staging généré que l'on a identifié.

Les sources lourdes immuables sont liées matériellement lorsque le système de
fichiers le permet ; les petits textes et fichiers `.import` sont copiés.
Toutes les réécritures du staging remplacent le fichier, ce qui casse le lien
éventuel avant écriture. Ne pas modifier directement un binaire source dans le
staging : les transformations doivent se faire en amont et le staging être régénéré.

L'outil suit les références des kits, livrées et scènes, ainsi que les images et
buffers externes des GLB. Il conserve les deux modèles HD complets de repli,
les portes/pantographes et leurs textures, sans importer les kits étrangers.
Les métadonnées sont filtrées dans le staging, jamais dans les originaux.

Les textures PBR 2K sont conservées sur PC et retirées du staging Android,
qui utilise leurs dérivés 1K. Le choix du profil Mobile avant construction reste
de la responsabilité du moteur existant.

Le manifeste `data/editions/embedded.json` contient la liste exacte des sources,
leur taille et SHA-256, la plateforme, les kits et variantes autorisés. Sa taille
en octets mesure les sources préparées ; elle n'est ni le poids d'un APK/PCK
exporté, ni la mémoire vive consommée.

Qualification locale d'un instantané intermédiaire pendant l'implémentation :
142 011 012 octets de sources, puis **273 088 480 octets de PCK PC** après
import et export Godot (environ 260,4 Mio). Ce PCK a été rouvert depuis un dossier
vide, 122 SHA-256 JSON/BIN ont été vérifiés et le vrai menu a démarré. Ces valeurs
ne décrivent ni le futur APK, ni une mesure de RAM, ni le build final de la branche.
Le rapport `packaging-local.json` conserve les empreintes exactes et les limites.

Les presets du staging incluent le décor au lieu de l'exclure pour téléchargement.
L'application Android porte l'identifiant `fr.tramsim.game.angers` et le nom
`TramSim Angers`. Godot utilise le dossier utilisateur distinct `TramSimAngers`.
La conduite ne dépend d'aucun serveur de packs.

## Exporter et rouvrir le vrai paquet

Employer des chemins de sortie absolus pour éviter leur résolution depuis le staging :

```sh
mkdir -p build/win-x64 build/win-arm64
godot --headless --path build/angers/pc --export-pack Windows "$PWD/build/win-x64/TramSimAngers.pck"
godot --headless --path build/angers/pc --export-pack "Windows ARM64" "$PWD/build/win-arm64/TramSimAngers.pck"
godot --headless --path build/angers/mobile --export-debug Android "$PWD/build/TramSimAngers.apk"
```

Android nécessite les modèles d'export, le SDK et les réglages de signature. Le
workflow dédié les prépare. Les APK de développement ne sont pas signés par un
certificat commercial. Configurer les secrets `ANDROID_KEYSTORE_BASE64`,
`ANDROID_KEYSTORE_PASSWORD` et `ANDROID_KEYSTORE_ALIAS` pour réutiliser une même
clé autorisée entre les builds ; sans ces valeurs, la CI génère une clé temporaire
et signale que les builds signés par des clés différentes ne se mettent pas à jour.

Les blobs `assets/data/scenes/angers*.bin` doivent être `ZIP_STORED` dans l'APK
afin de permettre la lecture indexée locale. La CI le vérifie. Si Godot les a
compressés, `tools/edition/apk_storage.py` produit une copie non signée en flux,
conserve les autres entrées et vérifie l'identité SHA-256/CRC des blocs. La CI
effectue ensuite `zipalign -P 16`, signe avec la même clé autorisée que l'export
Godot et vérifie l'APK final avec `apksigner`. L'archive d'origine est conservée.
Si les blobs étaient déjà stockés sans compression, aucun changement n'est fait.

```sh
python tools/edition/apk_storage.py --input build/TramSimAngers.apk --check
```

Le contrôle suivant doit partir d'un dossier vide, sans les données du checkout :

```sh
# Remplacer ces deux chemins par des chemins absolus vers le checkout et le PCK.
godot --headless --path /chemin/dossier-vide \
  --main-pack /chemin/TramSimAngers.pck \
  -s /chemin/checkout/tools/edition/verify_export.gd
```

`verify_export.gd` vérifie les lignes A/B/C, les deux variantes non fictives,
l'absence de Nantes et de plans de téléchargement et les SHA-256 des JSON et
blocs géographiques réellement présents dans le PCK. Ce contrôle n'ouvre pas
une scène 3D et ne mesure aucune performance GPU. Le test de démarrage Windows
complète ce contrôle en chargeant le véritable menu depuis le PCK adjacent.

## Windows : préserver les signatures et isoler les MSI

```sh
python tools/edition/build.py windows-support --output build/windows-support
```

Cette commande dérive une copie des outils Windows audités, en changeant les
noms de produit et un espace UUID réservé à Angers. Les UpgradeCode, GUID de
composants, chemins d'installation et clés HKCU sont distincts de TramSim France.
Les outils originaux restent inchangés.

Les moteurs officiels sont contrôlés par SHA-512 de l'archive et architecture PE,
puis par Authenticode sur chaque runner Windows natif. Seul leur nom de fichier
change : ni les octets signés ni les ressources PE ne sont modifiés. Le PCK reste
un fichier adjacent. WiX 5.0.2 produit les MSI x64 et ARM64, testés nativement avec
installation, démarrage, réparation, intégrité des fichiers et désinstallation.
La signature du MSI reste optionnelle avec les secrets de certificat déjà prévus
par le projet ; l'absence de certificat est inscrite dans le rapport.

## Tests et CI

```sh
python -m unittest discover -s tests -p test_angers_edition_build.py -v
python -m unittest discover -s tests -p test_windows_packaging.py -v
```

Le workflow **TramSim Angers** (`angers.yml`) exécute l'audit à chaque push de la
branche dédiée. Le lancement manuel construit les APK/PCK et installe/teste les
MSI sur Windows x64 et ARM64. L'option `full_legacy_tests` active aussi la suite
historique multi-villes avec `TRAMSIM_EDITION=france`. Deux jobs de rendu se
partagent les sites par indice pair ou impair. Angers conserve ses deux passes PC
et Mobile. Les exports et les essais Windows peuvent commencer pendant les tests.
La publication attend le succès des exports, des essais natifs et de tous les
contrôles demandés. Chaque job de rendu conserve son journal complet.

Une route est aussi prévue dans le workflow historique `release.yml`, déjà connu
de GitHub même lorsque `angers.yml` n'existe pas encore sur la branche par défaut :

```sh
gh workflow run release.yml --repo CorbetQ/tramsim \
  --ref codex/angers-digital-twin \
  -f angers_publish=true -f angers_full_legacy_tests=true
```

Sur cette branche exacte, `release.yml` appelle le workflow réutilisable Angers
avec ses secrets hérités. Les jobs de build France et d'aperçu du parc général
sont désactivés ; leurs dépendances empêchent également les MSI et la publication
France. Les autres branches gardent leur fonctionnement habituel. Omettre
`angers_publish` ou le fixer à `false` produit des artefacts sans release.

L'option `publish` est désactivée par défaut. Quand elle est demandée, la
préversion GitHub `angers-v<version>-build.<run_id>` n'est créée qu'après succès
des exports et des deux validations Windows natives. Elle est distincte des
releases générales ; aucune fusion ni PR n'est ouverte. L'identifiant global
`run_id` évite les collisions entre un lancement direct et l'appel par `release.yml`,
dont les compteurs `run_number` sont indépendants.

La CI joint les journaux, les tailles réellement exportées, les contrôles de
signature et les résultats d'installation. Les tests headless ou en rendu
logiciel ne prouvent ni les FPS Android/ARM64 ni la stabilité thermique. Ces
mesures doivent être produites séparément sur les appareils de référence.
