# Installer TramSim Angers 2027 sous Windows

| Processeur | Version portable | Installateur |
| --- | --- | --- |
| Snapdragon / ARM64 | `TramSimAngers2027-windows-arm64.zip` | `TramSimAngers2027-arm64.msi` |
| Intel ou AMD x64 | `TramSimAngers2027-windows-x64.zip` | `TramSimAngers2027-x64.msi` |

**Version portable.** Extraire tout le ZIP dans un même dossier, puis ouvrir
`TramSimAngers2027.exe`. Il charge `TramSimAngers2027.pck` depuis ce dossier.

**Installateur MSI.** Le raccourci apparaît dans le menu Démarrer. Le dossier
par défaut est `%LOCALAPPDATA%\Programs\TramSimAngers2027\arm64` ou `x64`.
Les éditions Angers 2027, Angers et France peuvent être installées ensemble. Les sauvegardes
d’Angers sont conservées dans `%APPDATA%\TramSimAngers2027` après désinstallation.

La version portable et le MSI embarquent le moteur Godot officiel signé.
Windows peut donc afficher le nom de son éditeur dans les propriétés de
l’exécutable. Les MSI de développement sont distribués avec leur empreinte SHA-256.

Les crédits du jeu figurent dans `CREDITS.md` et la provenance du moteur dans
`RUNTIME-PROVENANCE.json`.

Pour vérifier la simulation déterministe depuis PowerShell, exécuter dans le
dossier du jeu la commande suivante. La sortie contient la signature du rejeu
de conduite en formation. Le test utilise les données du paquet et laisse les
sauvegardes intactes.

```powershell
.\TramSimAngers2027.exe --headless --log-file replay.log --script res://src/diagnostics/angers_service_replay.gd
```

Le script `qualify_performance.ps1` livré dans le même dossier enregistre sur
30 minutes les temps de trame, le 1 % bas et les phases météo. Les paramètres
du banc sont documentés dans `docs/angers-twin/BUILD-2027.md` du dépôt.
