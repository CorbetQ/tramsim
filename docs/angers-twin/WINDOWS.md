# Installer TramSim Angers sous Windows

| Processeur | Version portable | Installateur |
| --- | --- | --- |
| Snapdragon / ARM64 | `TramSimAngers-windows-arm64.zip` | `TramSimAngers-arm64.msi` |
| Intel ou AMD x64 | `TramSimAngers-windows-x64.zip` | `TramSimAngers-x64.msi` |

**Version portable.** Extraire tout le ZIP dans un même dossier, puis ouvrir
`TramSimAngers.exe`. Il charge `TramSimAngers.pck` depuis ce dossier.

**Installateur MSI.** Le raccourci apparaît dans le menu Démarrer. Le dossier
par défaut est `%LOCALAPPDATA%\Programs\TramSimAngers\arm64` ou `x64`.
Les éditions Angers et France peuvent être installées ensemble. Les sauvegardes
d’Angers sont conservées dans `%APPDATA%\TramSimAngers` après désinstallation.

La version portable et le MSI embarquent le moteur Godot officiel signé.
Windows peut donc afficher le nom de son éditeur dans les propriétés de
l’exécutable. Le rapport `MSI-signature-arm64.json` ou `MSI-signature-x64.json`
joint à la préversion indique le statut de la signature du MSI lui-même.

Les crédits du jeu figurent dans `CREDITS.md` et la provenance du moteur dans
`RUNTIME-PROVENANCE.json`.
