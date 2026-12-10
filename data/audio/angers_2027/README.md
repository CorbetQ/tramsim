# Sonorisation embarquée de TramSim Angers 2027

Les annonces ont été écrites pour le jeu à partir des noms de station du réseau. La voix française est une synthèse par formants eSpeak NG. Le signal d’attention, le traitement passe-bande et le bruit de pluie ont été produits par le projet. Ces sons ne sont pas des enregistrements Irigo.

Les fichiers Ogg sont embarqués et joués par Godot, y compris sur PC ARM64 hors ligne. eSpeak NG est un outil de préparation. Son programme, ses données et ses bibliothèques ne sont pas distribués avec le jeu. [Projet eSpeak NG](https://github.com/espeak-ng/espeak-ng)

La recette de création est `python tools/audio/build_angers_announcements.py` avec eSpeak NG, FFmpeg et les dépendances Python de l’Audio Studio. Les empreintes et mesures sont dans `data/audio/sources.json`. Les couches de traction, de roulement et de portes utilisent les banques et les attributions existantes.
