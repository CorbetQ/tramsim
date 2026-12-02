# Angers — auditeurs, voix et vérification audio

Base : `a1478c25bd62deedea30134f57667f9e0fb98b4b`. Banques, originaux, profils,
hauteurs et niveaux de référence approuvés conservés. Aucun candidat activé,
aucune extraction YouTube, inférence ou prestation payante.

## Comportement livré

`TramAudio.new(view, bell, family_id, variant_id)` résout l'identité avant
`_ready()`. La variante explicite est prioritaire sur la livrée de la vue.

`set_listener_mode("driver" | "passenger" | "exterior")` accepte une configuration
avant `add_child`. Le mode vide conserve le booléen extérieur historique.
Un mode explicite reste prioritaire sur le booléen reçu dans `update_state` ;
`set_external` reste une commande directe de bascule conducteur/extérieur.

- Conducteur : lecteurs 2D et filtre/corrections cabine approuvés, inchangés.
- Passager : émetteurs embarqués 3D suivant la rame occupée ; bus salon sans
  égalisation inventée. L'ambiance extérieure conserve son chemin filtré distinct.
- Extérieur : spatialisation et mix extérieur préexistants.

Le salon est une distinction de position et de routage, **pas une calibration
acoustique mesurée d'Angers**. Les niveaux de ses captures ne sont pas normalisés :
le scénario salon est environ 6 LU plus fort que la cabine dans cette scène de
contrôle. Une audition et des captations locales sont nécessaires pour calibrer
la transmission de caisse, les positions de bogies/portes et les niveaux réels.

Intégration passager :

```gdscript
var audio := TramAudio.new(view, null, rig.family, train.phys.profile.variant_id)
audio.source_modules.assign(rig.modules)
audio.set_listener_mode("passenger")
add_child(audio)
```

Les modules explicites fournissent l'ancre et les courbures de la rame occupée.
Le salon n'est donc plus initialisé comme une cabine sans identité de variante.

Chaque auditeur simultané possède un chemin cabine indépendant : une rame en
tunnel ne redirige plus la cabine d'une autre rame sur un pont. Le nom historique
`TramCabin` est conservé pour la première instance ; les suivantes ont des bus
privés. Les effets communs fixes restent partagés. Les bus privés et les voix
sont libérés à la sortie.

`AudioVoiceBudget` admet au maximum **24 lecteurs sur Mobile / 32 sur PC**, gong,
clics UI et lecteurs doublés pendant les fondus compris. Il compte les lecteurs
admis, pas seulement les événements logiques. Sous pression, les doublons de
fondu et les sources secondaires cèdent en premier ; urgence/portes sont
prioritaires. Le mix d'une rame de premier plan conserve toutes ses boucles
actives dans le stress testé. Les futurs émetteurs de trafic doivent définir
`voice_priority` inférieur au premier plan (`100` par défaut).

La pause rend sa capacité au budget ; la reprise réadmet les lecteurs sans
dépasser le plafond. La perte de focus suspend également la lecture. Le retour
de focus attend l'état réel de session et respecte une pause manuelle.

## Preuves et résultats

[Galerie d'écoute](angers-demos/index.html), [mesures](angers-measurements.json),
[contrôleur avant/après](angers-performance.json), [recherche](angers-research.json).
Les JSON de chaque aperçu contiennent les attributions, SHA et classifications.

- 26 tests Python Audio Studio réussis.
- Suites Godot `audio`, `audio_families`, `audio_interlocks`, `audio_rotterdam`,
  `audio_studio` réussies ; suites variantes : **80/80 France et 2/2 Angers**.
  L'ancien total fixe de 76 a été remplacé par le catalogue réel de l'édition,
  avec contrôle de couverture, d'identifiants, de profils et de provenance.
- Nouveau `tests/test_audio_listener.gd` : **28 contrôles**, zéro échec.
  Pic observé : 24 voix dans le stress Mobile ; 26 sous le plafond PC de 32.
  Rame occupée, trois sources secondaires, gong, UI, inversions de vue,
  pause/focus/reprise et destruction sont exercés.
- Le rapport historique `samples/tests/audio_variants.json` est préservé.
  Nouveaux audits et journaux : `docs/angers-twin/audio/`.

Dix sorties du **vrai mixeur Godot 4.6.3 / ALSA** ont été réalisées à 48 kHz
stéréo. Les huit captures courtes utilisent le même état cinématique imposé :
portes, gong, accélération, freinage, portes et pause/reprise. Deux captures
supplémentaires proviennent de la commande de production Audio Studio et de son
scénario de 48 s. Elles simulent notamment tunnel/pont ; ce n'est pas un trajet
angevin réel. La sortie ALSA null est cadencée par le helper C existant, sans
modifier les échantillons. Le capturier refuse explicitement le pilote Dummy.

| Capture Master | LUFS intégré | Crête estimée 4× | Samples écrêtés |
|---|---:|---:|---:|
| 302 cabine avant / après | −30,28 / −30,26 | −13,38 / −13,80 dBFS | 0 / 0 |
| 305 cabine avant / après | −29,84 / −29,83 | −14,55 / −13,26 dBFS | 0 / 0 |
| 302 salon / extérieur | −24,24 / −28,77 | −10,99 / −15,71 dBFS | 0 / 0 |
| 305 salon / extérieur | −23,94 / −28,75 | −12,45 / −15,29 dBFS | 0 / 0 |
| Studio 302 / 305 (~47,8 s) | −30,80 / −30,61 | −15,94 / −15,28 dBFS | 0 / 0 |

Ces mesures ne sont ni une audition, ni une preuve d'authenticité. Les captures
courtes « avant » chargent le contrôleur du commit de base extrait localement,
avec les mêmes assets ; seule sa déclaration `class_name` est retirée pour éviter
un doublon de classe. Les variations temporelles du mixeur interdisent de conclure
à une identité bit à bit. Aucun gain de normalisation n'a été appliqué aux WAV ou
aux aperçus OGG.

Le benchmark existant mesure seulement le **contrôleur avec Dummy** sur CPU cloud
partagé : p95 302 **79 → 108 µs**, 305 **74 → 108 µs**. Le contrôle global des voix
a donc un coût mesuré, sans gain de performance revendiqué. Maximum de lecteurs
observé dans ce scénario inchangé : 21 / 23. Le RSS, le CPU du mixeur réel, la
latence physique et le thermique Windows/Snapdragon/Android restent à mesurer.

Un premier lancement court ALSA a subi un SIG11 du moteur avec un message
`propagate_notification()` hors thread appelant. La relance inchangée et les
captures suivantes ont réussi ; la cause de cet incident isolé n'est pas établie.
Les tests finaux n'ont pas reproduit cette erreur. Les échecs initiaux de parsing
du script de capture ont été corrigés avant la production des preuves finales.

## Reproduire

Depuis un checkout importé avec Godot 4.6.3, Python/FFmpeg et GCC déjà disponibles :

```sh
TRAMSIM_EDITION=france godot --headless --path . -s tests/test_audio_listener.gd
TRAMSIM_EDITION=angers godot --headless --path . -s tests/test_audio_variants.gd
python tools/audio/studio.py test --godot
python tools/audio/studio.py demo --family citadis_302 --variant angers__citadis_302 --name studio_angers_listener_302 --expected-bank rotterdam_citadis_traction
bash tests/test_audio_listener_capture.sh citadis_302 passenger angers_302_passenger
```

Le dernier outil écrit ses WAV et reçus dans `.cache/audio-listener/captures`,
restaure `override.cfg` et utilise le verrou commun Audio Studio. Il ne faut pas
l'ajouter aux tests Dummy. Sur un volume système plein, utiliser un `TMPDIR` et
un `XDG_DATA_HOME` dédiés sur un volume disposant d'espace.

## Sources et acquisition locale à poursuivre

Le 302 conserve Rotterdam/LG **CC BY 4.0**, `recorded_related`, matériel non certifié
302 ; le 305 conserve `modeled`. Les boucles 302 du candidat Moscou ne sont pas
activées. Tous les droits des autres couches sont conservés dans le catalogue et
les JSON de démonstration ; aucune licence globale fictive n'est attribuée.

La recherche bornée via l'API officielle Commons (`Angers Citadis tram`, limite 3)
n'a fourni aucun candidat audio exploitable. Aucun média n'a été téléchargé.
Ce résultat n'établit pas l'absence de toute captation disponible ailleurs.

Priorité : captations autorisées des deux séries, avec numéro de rame, position
du micro, phases, vitesse mesurée ou explicitement estimée et droits écrits.
Quai, cabine et salon doivent être documentés séparément. Prévoir Ralliement/rue
de la Roë, Foch, Berges de Maine/Confluences, Molière/Arts et Métiers, Les Gares,
une section engazonnée et le dépôt avec accès autorisé. Les documents Alstom/ALM,
Commons et Panoramax restent des références visuelles tant que les droits de
chaque fichier ne permettent pas sa redistribution comme asset.
