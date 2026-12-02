# Références photographiques : Citadis 302 et 305 d’Angers

**20 photographies originales distinctes : 10 par rame**, sous CC0 ou CC BY-SA.
Les métadonnées ont été relues dans l’API officielle Wikimedia Commons le
2 décembre 2026 : auteur, date de prise de vue, licence, URL et SHA1 de l’original.
Les SHA256 des preuves locales sont dans [le registre de sélection](selection.json)
et [le rapport contrôlé](audit.json). Le [relevé Commons](commons-metadata.json)
conserve la requête exacte et le SHA256 de sa réponse originale.

Huit photos individuelles et deux planches déjà livrées ont été réutilisées.
Une seule vignette nouvelle a été téléchargée : **199 639 octets**, pour le profil
sur le pont. Les planches servent à identifier des photographies différentes,
avec un identifiant Commons par case ; les recadrages ne créent pas de nouvelles
références. Les originaux individuels absents du cache ne sont pas déclarés
présents : leur SHA1 est celui publié par Commons ; le SHA256 historique des
anciennes copies est conservé séparément lorsqu’il existe.

Toutes ces images servent à la documentation. Aucune photographie nouvelle n’a
été placée dans une texture de jeu, aucun modèle n’a été généré depuis ces images
et aucun appel payant n’a été effectué. Les deux références privées 305 héritées
des brochures ALM sont exclues du minimum de dix et ne sont pas redistribuées ici.

## Contrôle reproductible

```sh
python tools/qa/angers_stock_references.py --self-test --output build/angers-stock-reference-audit.json
```

L’outil est hors ligne et ne demande que Python standard. Il contrôle les licences,
les hashes locaux, les métadonnées figées, les dates/auteurs, le budget d’images et
l’unicité des originaux par page et SHA1. Quatre essais négatifs vérifient le rejet
d’un doublon, d’un original renommé, d’une licence restrictive et d’une preuve
locale modifiée. Le code de sortie 0 atteste ces contrôles documentaires ; il ne
certifie pas les cotes, la forme des modèles ou la géométrie des toitures.

## Faces inspectées

| 302 : vue de face, feux rouges visibles | 305 : face rapprochée, côté droit coupé |
|---|---|
| ![302 réel](../../rolling-stock-rebuild/references/angers__citadis_302-3.jpg) | ![305 réel](../../rolling-stock-rebuild/references/angers__citadis_x05-review-3.jpg) |

À gauche : Maurits90, [Commons 16258672](https://commons.wikimedia.org/?curid=16258672),
CC0. À droite : Smiley.toerist,
[Commons 200659363](https://commons.wikimedia.org/?curid=200659363), CC BY-SA 4.0.
Ces deux fichiers et les vues de profil rapprochées ont été ouverts directement
pour cette revue. Les photos du registre marquées `labelled_contact_sheet` ont
été contrôlées dans les planches existantes, sans prétendre avoir consulté leurs
originaux haute définition.

![Comparaison réelle dans les mêmes conditions](../../rolling-stock-rebuild/references/angers__citadis_x05-review-4.jpg)

Photo Smiley.toerist, [Commons 200659362](https://commons.wikimedia.org/?curid=200659362),
CC BY-SA 4.0 : 305 n°2003 à gauche, 302 n°1012 à droite. Le bas de face, le masque
noir, les groupes optiques et les proportions de vitrage diffèrent. Cette photo
est comptée une seule fois dans la sélection 305. Elle ne justifie pas de copier
le nez d’une génération sur l’autre.

Les feux rouges/blancs permettent de qualifier l’extrémité en service sur quelques
photos. Ils n’identifient pas la cabine physique A ou B : **aucune vue A/B n’est
certifiée**. La symétrie des deux extrémités du modèle reste une hypothèse de
construction tant qu’un relevé des deux cabines identifiées ne l’établit pas.

## Liste des vingt originaux

Les angles sont des descriptions visuelles, pas des azimuts mesurés. Les dates
sont celles de prise de vue déclarées par Commons, distinctes de la date de revue.

### Citadis 302 / X02

| Original | Auteur | Prise de vue | Licence | Angle et rôle |
|---|---|---|---|---|
| [#41605227](https://commons.wikimedia.org/wiki/File:Alstom_Citadis_302_n%C2%B01001_IRIGO_-_Pont_Confluences.JPG) | Florian Fèvre | 2015-07-08 | [CC BY-SA 4.0](https://creativecommons.org/licenses/by-sa/4.0) | trois-quarts, face et flanc, pantographe ; exterior |
| [#16180671](https://commons.wikimedia.org/wiki/File:Citadis_302_Tramway_de_Angers_2011.jpg) | Maurits90 | 2011-08-17 | [CC0](http://creativecommons.org/publicdomain/zero/1.0/deed.en) | trois-quarts, face et flanc ; exterior |
| [#16258672](https://commons.wikimedia.org/wiki/File:Citadis_Angers_Voorkant.jpg) | Maurits90 | 2011-08-17 | [CC0](http://creativecommons.org/publicdomain/zero/1.0/deed.en) | face presque axiale ; exterior |
| [#29386027](https://commons.wikimedia.org/wiki/File:7,53_Ralliement_Citadis_n%C2%B01005_(tram_Angers)_par_Cramos.JPG) | Cramos | 2011-06-27 | [CC BY-SA 3.0](https://creativecommons.org/licenses/by-sa/3.0) | face et flanc en perspective ; exterior |
| [#28965331](https://commons.wikimedia.org/wiki/File:0,44_Bascule_Citadis_n%C2%B01007_(tram_Angers)_par_Cramos.JPG) | Cramos | 2011-05-20 | [CC BY-SA 3.0](https://creativecommons.org/licenses/by-sa/3.0) | trois-quarts distant, APS ; exterior |
| [#28979890](https://commons.wikimedia.org/wiki/File:2,76_Terra_Botanica_Citadis_n%C2%B01002_(tram_Angers)_par_Cramos.JPG) | Cramos | 2012-05-25 | [CC BY-SA 3.0](https://creativecommons.org/licenses/by-sa/3.0) | profil trois-quarts, rame entière ; exterior |
| [#28980687](https://commons.wikimedia.org/wiki/File:4,76_Jean_Moulin_Citadis_n%C2%B01004_(tram_Angers)_par_Cramos.JPG) | Cramos | 2011-09-10 | [CC BY-SA 3.0](https://creativecommons.org/licenses/by-sa/3.0) | profil presque latéral, rame entière ; exterior |
| [#21057172](https://commons.wikimedia.org/wiki/File:Angers_-_Tramway_-_Details_(7661520868).jpg) | IngolfBLN | 2012-07-28 | [CC BY-SA 2.0](https://creativecommons.org/licenses/by-sa/2.0) | intérieur longitudinal ; interior |
| [#21057272](https://commons.wikimedia.org/wiki/File:Angers_-_Tramway_-_Details_(7661525344).jpg) | IngolfBLN | 2012-07-28 | [CC BY-SA 2.0](https://creativecommons.org/licenses/by-sa/2.0) | intérieur, vestibule et sièges ; interior |
| [#21057264](https://commons.wikimedia.org/wiki/File:Angers_-_Tramway_-_Details_(7661532738).jpg) | IngolfBLN | 2012-07-28 | [CC BY-SA 2.0](https://creativecommons.org/licenses/by-sa/2.0) | intérieur longitudinal, soufflet ; interior |

### Citadis 305 / X05

| Original | Auteur | Prise de vue | Licence | Angle et rôle |
|---|---|---|---|---|
| [#133460785](https://commons.wikimedia.org/wiki/File:2005lignefochmb.png) | TCPDLL | 2023-06-21 | [CC BY-SA 4.0](https://creativecommons.org/licenses/by-sa/4.0) | profil trois-quarts, extrémité ; exterior |
| [#171177511](https://commons.wikimedia.org/wiki/File:Angers_-_15_boulevard_du_Mar%C3%A9chal-Foch_02.jpg) | Fab5669 | 2024-07-10 | [CC0](http://creativecommons.org/publicdomain/zero/1.0/deed.en) | profil latéral, extrémité ; exterior |
| [#200659363](https://commons.wikimedia.org/wiki/File:Angers_tram_2026_04.jpg) | Smiley.toerist | 2026-09-21 | [CC BY-SA 4.0](https://creativecommons.org/licenses/by-sa/4.0) | face rapprochée trois-quarts ; exterior |
| [#200659362](https://commons.wikimedia.org/wiki/File:Angers_tram_2026_05.jpg) | Smiley.toerist | 2026-09-21 | [CC BY-SA 4.0](https://creativecommons.org/licenses/by-sa/4.0) | faces302 et 305 côte à côte ; exterior |
| [#200659367](https://commons.wikimedia.org/wiki/File:Angers_tram_2026_08.jpg) | Smiley.toerist | 2026-09-21 | [CC BY-SA 4.0](https://creativecommons.org/licenses/by-sa/4.0) | face distante et contexte urbain ; exterior |
| [#188202395](https://commons.wikimedia.org/wiki/File:Citadis_305.jpg) | Blauer Pfeil | 2026-04-02 | [CC BY-SA 4.0](https://creativecommons.org/licenses/by-sa/4.0) | trois-quarts, face et flanc ; exterior |
| [#171229978](https://commons.wikimedia.org/wiki/File:Grand_th%C3%A9%C3%A2tre_et_tramway_d%27Angers,_place_du_Ralliement.jpg) | Florent Pecassou | 2025-07-30 | [CC BY-SA 4.0](https://creativecommons.org/licenses/by-sa/4.0) | trois-quarts en place urbaine ; exterior |
| [#197513331](https://commons.wikimedia.org/wiki/File:Tramway_quittant_la_station_Farcy,_Angers,_2026.jpg) | Antimuonium | 2026-08-14 | [CC BY-SA 4.0](https://creativecommons.org/licenses/by-sa/4.0) | trois-quarts, rame entière ; exterior |
| [#197513329](https://commons.wikimedia.org/wiki/File:Tramway_%C3%A0_la_station_Farcy,_Angers,_2026.jpg) | Antimuonium | 2026-08-14 | [CC BY-SA 4.0](https://creativecommons.org/licenses/by-sa/4.0) | trois-quarts rapproché ; exterior |
| [#171231181](https://commons.wikimedia.org/wiki/File:Ponts_d%E2%80%99Angers.jpg) | Florent Pécassou | 2025-07-30 | [CC BY-SA 4.0](https://creativecommons.org/licenses/by-sa/4.0) | profil distant sur pont ; exterior |

Les vues 302 intérieures décrivent les sièges verts, poignées, sol, vestibules,
soufflets et plafond. Elles ne prouvent pas que l’intérieur du 305 est identique.
Aucun intérieur 305 ouvert et vérifié n’a été trouvé dans le corpus retenu.
La référence Bascule contient une contradiction entre numéro dans le titre et
numéro dans la description ; la famille 302 est identifiable, le numéro individuel
reste incertain.

![Nouveau profil documentaire, vue distante](commons-171231181.jpg)

Florent Pécassou, [Commons 171231181](https://commons.wikimedia.org/?curid=171231181),
CC BY-SA 4.0, 30 juillet 2025. Le 305 est classé comme tel par Commons et visible
sur le pont. Cette vue étend le contrôle de silhouette et du contexte ; son poids
est faible pour les détails de portes ou de nez, et son numéro reste illisible.

## Comparaison avec les plans des kits actuels

Ces valeurs sont extraites des compositions livrées, avec leurs hashes dans le
rapport. Elles décrivent le modèle déclaré ; **les photos n’ont pas été étalonnées
pour confirmer des dimensions métriques**. Aucun nouveau contrôle de sommets GLB
ou rendu Godot n’est revendiqué par cet outil.

| Contrôle | 302 actuel | 305 actuel | Niveau de validation |
|---|---:|---:|---|
| Nombre de modules | 5 | 5 | Cohérent avec les profils photographiques |
| Longueur du kit maître | 32,4 m | 33,0 m | Déclarée ; pas mesurée dans les photos |
| Largeur / hauteur déclarées | 2,4 / 3,3 m | 2,4 / 3,3 m | Déclarées ; pas certifiées par cette revue |
| Ouvertures par module et par face | 1–2–0–2–1 | 1–2–0–2–1 | Plans cohérents avec les profils visibles |
| Ouvertures par face | 6 | 6 | Ne pas confondre ouverture et vantail |
| Vantaux par face | 10 | 12 | 302 : extrémités simples ; 305 : doubles |
| Porte d’extrémité | Un vantail, largeur déclarée 0,8 m | Deux vantaux, largeur déclarée 1,3 m | Type visible ; largeur exacte non calibrée |
| Nez / vitrage / optiques | Profil X02 spécifique | Profil X05 spécifique | Reconnaissance qualitative ; ajustement métrique à faire |
| Pantographe déclaré | Équipement sur module central | Équipement sur module central | Position grossière visible depuis le sol |
| Implantation précise du toit | Estimée | Estimée | Aucune photographie haute/plan technique suffisant |
| Intérieur | Trois vues ouvertes dans cette sélection | Référence ouverte manquante | Aucune substitution 302→305 certifiée |

Le plan générique X05 a une longueur de référence de 32,5 m, tandis que le kit
Angers 305 est assemblé à 33,0 m : c’est une mise à l’échelle déclarée du kit, pas
une nouvelle cote mesurée. L’ancien `meshy_citadis/build_report.json` déclare
20 et 24 éléments de portes respectivement ; ces nombres concordent avec les
vantaux sur deux faces, et ne signifient pas 20/24 ouvertures de portes.

Les toitures sont observées depuis le sol : contours et pantographe sont visibles,
mais l’organisation complète HVAC/coffres/câblage reste à documenter. Une prise
de vue haute autorisée ou un plan constructeur/exploitant est nécessaire avant
de qualifier cette implantation de fidèle. La prochaine modélisation doit garder
les éléments authentiquement observés et nommer les volumes/proportions estimés.
