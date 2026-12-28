# Tournesol Start · Du rang foliaire au capitule

**La tige compte 32 sites et porte un capitule.** Son dernier entre-nœud culmine à 165,36 cm. La plante entière atteint 187,03 cm en comptant la bordure du capitule. Le choix du point de mesure change donc le diagnostic de plus de 20 cm.

<img src="portrait.png" alt="Tournesol Start au stade final" width="510">

![Hauteur, largeur moyenne et apparition du capitule](figures/growth.png)

## Ce que contraignent les observations

[Rîșnoveanu et al. (2019), tableaux 2 et 3, p. 102](https://www.incda-fundulea.ro/rar/nr36/rar36.12.pdf#page=4) donnent les moyennes 2011–2013 de la variété cultivée Start, témoin d’un essai d’hybridation. Seule la ligne du témoin alimente le [tableau des dimensions](data/start.csv). La comparaison porte sur un individu simulé avec la graine 2026.

| Caractère | Référence | Utilisation ou écart |
|:--|--:|:--|
| Nombre de feuilles | 32 | Imposé via le FPA. Les limbes restent présents à la fin. |
| Branches | 0 | Axe unique. |
| Hauteur | 165,4 cm | Budget de longueur de la tige. La notice ne précise pas le repère vertical pour le capitule. |
| Distance entre nœuds | 6,2 cm | 5,17 cm uniformes dans le FPA. Appliquer 6,2 cm aux 32 rangs ferait 198,4 cm. Il faudrait des mesures par rang. |
| Diamètre de tige | 28,2 mm | Affecté à la base. L’effilement est supposé. |
| Limbe, longueur × largeur | 21,0 × 20,3 cm | Gabarit de référence. La moyenne sur les 32 rangs simulés est de 17,48 × 15,84 cm. |
| Pétiole | 14,5 cm | Référence de taille. Moyenne simulée de 10,00 cm. |
| Diamètre du capitule | 23,5 cm | Affecté au disque. La mesure pourrait comprendre les ligules. |

Ces écarts restent visibles dans la comparaison. Les articles ne donnent pas ici de distribution par rang ni de définition suffisamment précise de la feuille mesurée pour imposer les trois moyennes à tous les rangs. Les mesures d’adultes ne permettent pas de dater la floraison. La longueur de tige et le nombre de feuilles sont des entrées du modèle. Leur restitution contrôle le paramétrage.

## Architecture puis géométrie

Le [FPA](sunflower.fpa) émet les 32 phytomères. La ligne 20 avance la dernière émission au temps 7 par rapport au [scénario initial](data/parent.fpa). La divergence de 137,5° reste constante, y compris à la base. Un seul limbe est placé à chaque rang. Une éventuelle organisation en paires basales reste à décrire.

Le [profil](sunflower.toml) utilise `RankTransition@1` pour faire varier les dimensions entre les rangs 1, 6, 12, 19, 26 et 32. Les plus grands limbes occupent le milieu de la tige. Les coefficients, la torsion et la persistance des feuilles sont visuels.

Après l’émission du dernier support, `RadiateHead@1` ajoute un col de 6 cm, un réceptacle, des bractées, des ligules et un disque. Le bouton devient visible après 0,05 unité, puis s’ouvre sur 2,6 unités. Le premier bouton du film apparaît à l’image 51, au temps 7,113. Le profil impose l’orientation finale. Les 610 éléments du disque servent à dessiner sa texture. Ils ne permettent aucun calcul du nombre de graines. L’automate ne simule ni transition florale indépendante ni remplissage.

## Reproduire les chiffres

Dans le dossier du profil, avec un projet Julia qui fournit AMAPSim et PlantGeom, le code suivant mesure la partie végétative. Le [registre](decisions.toml) documente chaque décision et le [réglage de la série](series.toml) contient la caméra et les couleurs.

```julia
using AMAPSim, Statistics
import AMAPSim: MultiScaleTreeGraph as MTG, PlantGeom
plant = generate_plant("sunflower.toml"; seed=2026, stage=10)
scene = profile_geometry(plant)
nodes = filter(PlantGeom.has_geometry, collect(MTG.traverse(scene, identity)))
stems = filter(n -> MTG.symbol(n) === :Internode, nodes)
leaves = filter(n -> MTG.symbol(n) === :Leaf, nodes)
@show maximum(n[:VisualTip][3] for n in stems)
@show [mean(n[k] for n in leaves) for k in (:LeafBladeLength, :Width, :PetioleLength)]
@show profile_dimensions(plant; scene).height_m
```

Voir les [instructions générales de production des séries](../../profiles/README.md) pour les trois étapes communes d’export, de rendu et d’encodage.
