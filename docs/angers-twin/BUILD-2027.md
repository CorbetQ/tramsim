# Construire TramSim Angers 2027 pour Windows 11

Le projet produit un installateur autonome par architecture Windows 11. Le PCK inclut les cartes et les trois véhicules. L’édition 2027 possède son propre dossier de sauvegarde et sa propre identité Windows Installer. Les ZIP portables sont disponibles comme artefacts de test pour contrôler le même contenu avant l’installation.

Avec Python 3.11+ et l’éditeur Godot **4.6.3 stable officiel**, depuis la racine du dépôt, choisir un dossier de sortie neuf.

```bash
python tools/edition/windows_2027.py --godot /chemin/vers/godot --output build/angers2027
```

Le script prépare un arbre Angers isolé, l’importe une fois, exporte les deux PCK, vérifie les ressources et ouvre le menu depuis un dossier vide. Il télécharge les deux exécutables Godot officiels dont les SHA-512 sont épingés dans le dépôt. Le premier build nécessite donc une connexion. Le jeu extrait du ZIP fonctionne hors ligne. Les archives, sommes SHA-256 et journaux se trouvent dans `dist/` et `reports/` sous le dossier de sortie.

Le workflow **TramSim Angers 2027 Windows** compile les MSI avec WiX 5 sur deux runners Windows natifs. Il active la case de lancement de fin d’installation et vérifie le raccourci installé, la signature de l’exécutable, le démarrage, la réparation et la désinstallation. Les rapports et installateurs sont disponibles comme artefacts dans Actions.

Pour publier depuis `feature/tramsim-angers-2027`, activer l’option `publish_installers` au lancement manuel du workflow ou ajouter `[publish angers installers]` au message du dernier commit poussé. Une fois les deux validations natives passées, le workflow vérifie les empreintes des MSI et publie les deux fichiers ensemble dans une préversion GitHub. Les rapports de qualification et les ZIP restent dans Actions.

Un poste Linux équipé de `wixl`, `msibuild`, `msiinfo` et `msiextract` (msitools 0.106) peut aussi construire un MSI de qualification. Cette voie utilise l’auteur WiX sans l’option interactive, extrait le cabinet et recalcule les empreintes des fichiers pour comparer son contenu au portable.

```bash
python tools/edition/linux_msi.py --arch x64 --source build/angers2027/TramSimAngers2027-x64.wxs --output build/angers2027/dist/TramSimAngers2027-x64.msi
python tools/edition/linux_msi.py --arch arm64 --source build/angers2027/TramSimAngers2027-arm64.wxs --output build/angers2027/dist/TramSimAngers2027-arm64.msi
```

## Mesure sur un PC Windows physique

Depuis le dossier extrait, au premier plan sur un écran qui accepte la résolution cible, lancer le script livré dans le ZIP. Indiquer le mode d’alimentation réellement utilisé.

```powershell
.\qualify_performance.ps1 -GameDirectory . -Architecture x64 -OutputDirectory .\mesures -PowerMode "Secteur, performances élevées"
```

Utiliser `arm64` sur Snapdragon. Les cinq phases de six minutes chronomètrent conduite, caméra extérieure, nuit, pluie et terminus dans la même session du jeu. Le collecteur conserve les temps de trame en CSV, calcule le débit moyen et le débit des 1 % de trames les plus lentes, et décompte les trames de plus de 50 ms. Le rapport associe modèle de PC, pilotes, résolution, échelle interne et empreinte du PCK aux résultats. Le contrôle requiert 1440p Ultra sur x64 et 1080p Haut sur ARM64 ; le GPU et le niveau d’affluence sont à consigner pour interpréter le résultat. Les machines virtuelles CI valident l’installation.
