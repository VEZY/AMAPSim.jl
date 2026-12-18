# Merisier à travail équivalent, 18 décembre 2026

**12 demi-pas, géométrie finale, même moteur AMAPSim.** La médiane
passe de 15,86 ms en Julia directe à 16,12 ms quand PlantSimEngine (PSE)
pilote la plante. La différence médiane par paire est de 0,07 ms.
Les distributions se recouvrent. On ne peut pas attribuer un facteur 11
à l'ordonnancement de la plante par PSE.

## Origine de la comparaison

Le [relevé du 17 décembre](../pse247-2026-12-17/README.md) rapprochait
16,29 ms pour une avance directe au stade 6 et 179,62 ms pour la
[qualification de l'adaptateur](../../../benchmark/juliac/app/src/fixture.jl).
Cette dernière exécute deux modèles de contrôle par entre-nœud en plus de
publier sa longueur et de maintenir les objets, leurs géométries et leurs
connexions. Même avec `outputs=:none`, PSE doit fournir les entrées de ces
modèles. Seule la rétention de l'historique est désactivée.

Dans la campagne du 14 décembre, le chronomètre JuliaC de la
[PR #247](https://github.com/VirtualPlantLab/PlantSimEngine.jl/pull/247)
appelait directement `NativeAMAP.advance_to!` douze fois avec
`geometry=false`, puis `geometry!` une fois. PSE fournissait l'outil de
compilation. La boucle chronométrée n'appelait pas `PSE.step!`.
Le C++ exécutait le planificateur jusqu'au stade 6 et une géométrie finale.
Les médianes de quatre essais alternés en mono-thread étaient de 14,53 ms
pour JuliaC et 14,83 ms pour le C++. Cette campagne utilise une autre
version du code natif, Julia 1.13.3 et JuliaC 0.3.12. Le verrou de mesures
du Mac étant occupé par une autre campagne, ces exécutables n'ont pas été
rechronométrés ici.

## Mesures du 18 décembre

Mac arm64, Julia 1.13.1 via Kaimon, BLAS limité à un thread, 14 threads
Julia disponibles. AMAPSim `f3b8470`, PlantSimEngine 0.15.1 à la tête
`8df0ec97686893a883be5d156ee848938c97518d` de la PR. Une compilation
MAESPA occupait aussi la machine. Les comparaisons les plus informatives
sont celles effectuées au sein de cette même série.

| Variante | Travail après chaque avance | Médiane (ms) | Q1–Q3 (ms) | Mo alloués |
|---|---|---:|---:|---:|
| `direct_one` | Julia, une seule avance de 6, géométrie finale | 16,19 | 15,96–16,54 | 8,78 |
| `direct_final` | Julia, géométrie à la fin des 12 pas | 15,86 | 15,57–16,54 | 8,78 |
| `plant_final` | PSE sur la plante, même géométrie finale | 16,12 | 15,55–16,30 | 8,78 |
| `direct_every` | Julia, géométrie à chaque pas | 18,10 | 17,64–18,36 | 9,60 |
| `plant_every` | PSE sur la plante, géométrie à chaque pas | 18,00 | 17,52–18,44 | 9,60 |
| `direct_slots` | Julia, géométrie et suivi par tableaux | 18,42 | 18,10–18,53 | 10,22 |
| `plant_slots` | PSE sur la plante, même suivi par tableaux | 18,16 | 17,41–18,58 | 10,22 |
| `length_every` | PSE, objets individuels et lecture de longueur | 121,21 | 115,59–125,02 | 86,89 |
| `qualification` | PSE, mêmes objets et compteur de passages | 166,83 | 164,41–170,98 | 128,08 |

Chaque essai utilise une plante neuve, la graine 1 et le même merisier.
Après un échauffement, 18 répétitions de chaque variante alternent dans
un ordre tournant. Les temps incluent les douze pas de 0,5 sauf pour le
premier témoin. Lecture, initialisation, préparation PSE, compilation,
contrôles et export sont hors chronomètre. Un ramasse-miettes complet est
demandé avant chaque mesure. Aucun des 162 intervalles mesurés ne signale
de compilation ou de collecte. Les Mo désignent les allocations cumulées.
Voir [les temps individuels](runs.csv).

## Vérifier l'équivalence

- Le fichier `test/fixtures/native_originals/merisier.fpa` a pour SHA-256
  `052ed21866f4ee31e3126cf26c2db99d8d0d87fd75e9a190d14c9f05bf3591ce`.
  Les neuf variantes donnent 637 axes et 2 334 organes actifs,
  3 762 événements et 5 048 tirages. Les empreintes de l'état natif
  complet sont identiques à fréquence géométrique égale. La géométrie
  intermédiaire peut modifier des enregistrements inactifs.
- Pour chaque variante, l'état final actif de l'échauffement a été encodé
  avec la fonction `emit` du chronomètre JuliaC archivé. Son SHA-256
  `68a3513332775f2432304efe2955fc6ea36d3c1eac020f9b6544e52f6fd09967`
  reproduit exactement celui de JuliaC. Le comparateur historique retrouve
  les mêmes axes et les 42 012 composantes géométriques du témoin C++ dans
  les tolérances absolue et relative de 1e-6. Écart absolu maximal de 2,38e-7.
- À chaque demi-pas, les deux variantes par tableaux et la qualification
  donnent les mêmes [empreintes](checks.csv) des identifiants actifs,
  géométries, longueurs lues et compteurs individuels. Le contrôle par
  tableaux parcourt directement les organes après chaque pas et utilise
  leurs indices stables. Il produit les mêmes observations pour cette sonde
  mais ne fournit pas les services génériques du registre d'objets
  (sélection, dépendances, événements et modèles indépendants).
  C'est une expérience de comparaison. Aucun chemin de production n'a changé.

## Où passe le temps ?

Dans une série distincte de douze répétitions, on compare les pas qui
créent ou suppriment des objets et les pas suivants à effectif identique.
Le travail de croissance varie aussi. Voir [les mesures par pas](by-step.csv).

| Pas | Actifs | Créés | Retirés | PSE plante, géométrie à chaque pas (ms) | Qualification (ms) |
|---:|---:|---:|---:|---:|---:|
| 1 | 22 | 22 | 0 | 0,211 | 1,207 |
| 2 | 22 | 0 | 0 | 0,006 | 0,025 |
| 3 | 71 | 58 | 9 | 0,336 | 2,275 |
| 4 | 71 | 0 | 0 | 0,016 | 0,064 |
| 5 | 272 | 226 | 25 | 1,247 | 8,549 |
| 6 | 272 | 0 | 0 | 0,065 | 0,260 |
| 7 | 733 | 558 | 97 | 3,007 | 23,989 |
| 8 | 733 | 0 | 0 | 0,187 | 0,799 |
| 9 | 1356 | 856 | 233 | 4,756 | 44,388 |
| 10 | 1356 | 0 | 0 | 0,359 | 1,511 |
| 11 | 2334 | 1328 | 350 | 7,286 | 78,849 |
| 12 | 2334 | 0 | 0 | 0,643 | 2,787 |

Au total, le registre reçoit 3 048 objets et en retire 714. Chaque modèle
de contrôle traite 9 576 couples organe–pas, y compris les organes disparus
avant le dernier pas. La première sonde copie la longueur. La seconde
incrémente un compteur dépendant de la première. Le surcoût d'un modèle
supplémentaire inclut sa connexion, son état et son exécution.

Sur six exécutions supplémentaires du cas de qualification, 454 des 677
échantillons de pile de `step!` traversent `_refresh_simulation_runtime!`
(67 %), 135 traversent `_synchronize!` (20 %) et 73 traversent
`advance_to!` (11 %). Ces fréquences inclusives sont indicatives.
Dans la première catégorie, 225 échantillons passent par la mise à jour des
liaisons et 132 par celle du plan d'exécution. Voir le
[code PSE](https://github.com/VirtualPlantLab/PlantSimEngine.jl/blob/8df0ec97686893a883be5d156ee848938c97518d/src/composite_model/runtime_outputs.jl#L7410)
et [la synchronisation AMAPSim](../../../dev/native/pse_projection.jl#L577).

Pour une simulation d'architecture seule, garder un état natif par plante
et calculer la géométrie aux échéances nécessaires. Lorsqu'un calcul
uniforme peut traiter les organes en bloc, tester un modèle sur la plante
qui utilise leurs tableaux. Réserver les objets individuels aux modèles
qui dépendent de leur identité, de leurs connexions ou de leur cycle de vie.
Un couplage radiatif ou carboné qui utilise la géométrie à chaque date
doit conserver cette fréquence. Les mesures ne couvrent ni ces couplages
ni l'API MTG publique `generate_plant`.

## Première optimisation à tester sur la PR 247

La révision `8df0ec976` distingue déjà les ajouts seuls des changements
structurels. Elle réutilise des groupes du plan d’exécution et des cibles.
Le premier essai viserait les pas qui mêlent naissances et retraits.
Au pas 11, 1 328 objets naissent et 350 disparaissent. Au pas 12, les
2 334 objets restent actifs. Les 78,85 et 2,79 ms du tableau incluent
aussi des travaux botaniques différents.

Dans [`_prepare_structural_compiled_delta`](https://github.com/VirtualPlantLab/PlantSimEngine.jl/blob/8df0ec97686893a883be5d156ee848938c97518d/src/composite_model/compilation.jl#L4500),
les retraits passent par un `deleteat!` par cible dans des vecteurs triés.
La fonction parcourt ensuite les liaisons d’entrée et d’appel et reconstruit
leurs index. Le profil mesure la mise à jour dans son ensemble. Il reste à
chronométrer séparément ces opérations avant de choisir la suivante.

1. Regrouper les retraits par application, conserver l’ordre des survivants
   en un passage et fusionner les nouvelles cibles triées. Conserver les
   identifiants, les états et les historiques. Mesurer ce changement seul.
2. Pour les processus qui ne lisent que l’organe courant, réutiliser les
   liaisons des survivants dont le statut et les entrées sont inchangés.
   Garder le traitement général pour les changements de parent, les sélecteurs
   de voisinage, les chaînes d’appels et les agrégations sur les descendants.
3. Vérifier les 12 empreintes par pas des deux sondes et la disponibilité
   des nouveau-nés pour les processus qui suivent dans le même pas. Refaire
   les mesures alternées en séparant ajouts seuls, retraits seuls, mélange
   et population stable. Vérifier aussi les allocations et les petites plantes.

La cible de comparaison est `qualification` avec les mêmes objets actifs,
les deux modèles et les mêmes sorties. Les 18,16 ms par tableaux constituent
un repère pour les calculs homogènes. Aucun gain du changement proposé n’a
encore été mesuré.

## Rejouer le contrôle local

Dans une session Kaimon neuve à la racine du projet AMAPSim, avec le
manifeste racine instancié, exécuter les commandes suivantes. Le script
vérifie l'état natif et les données par organe. La comparaison externe des
instantanés avec le C++ nécessite en plus les archives du 14 décembre.

```julia
using LinearAlgebra
BLAS.set_num_threads(1)
include("benchmark/merisier_equivalent.jl")
const M = MerisierEquivalent
result = M.compare()
M.summary_rows(result.rows)
dir = mktempdir(; cleanup=false)
M.save(joinpath(dir, "measurements.toml"), result)
include("dev/evidence/merisier-2026-12-18/diagnostics.jl")
MerisierDiagnostics.diagnose(joinpath(dir, "diagnostics.toml"))
```
