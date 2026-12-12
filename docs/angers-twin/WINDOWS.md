# Installer TramSim Angers 2027 sous Windows

Chaque installateur contient le jeu complet, les cartes, les rames, les textures
et les sons. Après le téléchargement, le jeu fonctionne hors ligne.

| Type de PC sous Windows 11 | Unique fichier à télécharger |
| --- | --- |
| Intel ou AMD x64 | `TramSimAngers2027-x64.msi` |
| Snapdragon ou autre processeur ARM64 | `TramSimAngers2027-arm64.msi` |

1. Choisir le fichier correspondant au **type du système** dans **Paramètres → Système → Informations système**. [Préversions GitHub](https://github.com/CorbetQ/tramsim/releases?q=TramSim+Angers+2027)
2. Ouvrir le fichier `.msi` téléchargé pour installer le jeu dans le compte Windows courant.
3. En fin d’installation, cocher **Lancer TramSim Angers 2027**, puis cliquer sur **Terminer**.

Les éditions Angers 2027, Angers et France peuvent être installées ensemble. Les
sauvegardes Angers 2027 sont conservées dans `%APPDATA%\TramSimAngers2027` après
désinstallation.

Pour relancer le jeu, choisir **TramSim Angers 2027 (X64)** ou **TramSim Angers
2027 (ARM64)** dans le menu Démarrer. Le raccourci ouvre `TramSimAngers2027.exe`
dans `%LOCALAPPDATA%\Programs\TramSimAngers2027\x64` ou `arm64` par défaut. Si
Windows cite `C:\Program Files\Tram Sim France\TramSimFrance.exe`, le raccourci
lancé correspond à l’édition France.

La mention `(DEBUG)` dans la barre de titre vient de l’exécutable Godot 4.6.3
signé et distribué par son éditeur. Ce binaire inclut les contrôles de débogage
du moteur. Godot produit le fichier du jeu `TramSimAngers2027.pck` avec
`--export-pack`, qui utilise le mode release. Windows vérifie la signature de l’exécutable. La signature de
l’installateur MSI dépend du certificat de distribution du projet.
[Titre de fenêtre dans Godot](https://github.com/godotengine/godot/blob/4.6.3-stable/scene/main/window.cpp#L3200-L3212) · [Mode d’export du PCK](https://github.com/godotengine/godot/blob/4.6.3-stable/main/main.cpp#L3933-L4050)

Les crédits du jeu figurent dans `CREDITS.md` et la provenance du moteur dans
`RUNTIME-PROVENANCE.json`.

Sur Windows ARM64, le réglage **Automatique** sélectionne **Fluidité (Windows
ARM64)**. Le jeu utilise Forward+ avec Direct3D 12 et limite l’affichage à
60 images par seconde. Sur Windows x64, le jeu utilise
Forward+ avec Vulkan par défaut.

Si le jeu se ferme, le journal de la dernière session se trouve dans
`%APPDATA%\TramSimAngers2027\logs\godot.log`. Le début du fichier indique le
pilote graphique et la carte détectée. Copier ce fichier avant de relancer le
jeu permet de conserver la trace de la session interrompue.

## Contrôles techniques

Pour vérifier la simulation déterministe depuis PowerShell, exécuter dans le
dossier du jeu la commande suivante. La sortie contient l’empreinte du rejeu de
formation, des départs de jour et de nuit à Belle-Beille Campus et de la mise
sous tension au dépôt Raymond-Perron. Le test utilise les données du paquet et
laisse les sauvegardes intactes.

```powershell
.\TramSimAngers2027.exe --headless --log-file replay.log --script res://src/diagnostics/angers_service_replay.gd
```

Le script `qualify_performance.ps1` livré dans le même dossier enregistre sur
30 minutes les temps de trame, le 1 % bas et les phases météo. Les paramètres
du banc sont documentés dans `docs/angers-twin/BUILD-2027.md` du dépôt.
