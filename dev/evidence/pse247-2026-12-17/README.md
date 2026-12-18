# AMAPSim et PlantSimEngine #247 au 17 décembre 2026

## Branche de travail

La campagne a été conduite dans `codex/amapsim-pse247-guide`, intégrée
à `main` le 18 décembre. Le point de départ est
`codex/amapsim-pse247` (`d5a53a3`), qui contient déjà `main` (`86a3215`),
`codex/juliac-qualification` (`8c408eb`) et les derniers changements de
l'atelier botanique. La fusion `8f30592` reprend aussi la mise à jour
d'upload-artifact. Deux autres branches conservent des expériences séparées.

| Branche | Décision |
|---|---|
| `codex/amap-real-native-82ff-20261118` | Garder comme témoin. Sa CI remplace les tests courants par une qualification ciblée d'une ancienne révision de PSE (`eeeb365d`). |
| `codex/amapsim-ordinary-typing` | Examiner à part le partage du plan apical. La branche modifie le type de résultat et le code natif en conflit avec la base qualifiée. Son audit n'établit pas de gain de temps à chaud. |

### Intégration du 18 décembre

L'historique conserve les sept commits du diagnostic JuliaC jusqu'à
[`1bc3a48`](https://github.com/VEZY/AMAPSim.jl/commit/1bc3a488adcbdcf6a8c89d6d8b36eeeed15a95c2).
La [campagne sur PSE eeeb365d](https://github.com/VEZY/AMAPSim.jl/actions/runs/44437529115/job/135270026937)
a échoué à l'étape de compilation et de contrôle. Pour consulter ensemble
l'ancien workflow, son moniteur et son vérificateur de dépendances, utiliser
`git show 1bc3a48:.github/workflows/Test.yml`,
`git show 1bc3a48:ci/amap_native_monitor.py` et
`git show 1bc3a48:ci/amap_native_qualification.jl`. La CI courante conserve
ses tests complets. La qualification JuliaC actuelle est décrite dans
[`benchmark/juliac`](../../../benchmark/juliac/README.md).

La [PR 13](https://github.com/VEZY/AMAPSim.jl/pull/13) apporte un résultat
de planification apicale commun aux moteurs MTG et natif, les tests de
typage, de réutilisation des intentions et les
[mesures de novembre](../shared-planner-2026-11-03/README.md). Les identités
PSE, la publication des propriétés et le suivi des émissions issus de la
campagne de décembre sont conservés. Les mesures de novembre portent sur
une autre révision de PSE et ne quantifient pas les performances de cette
fusion.

### Dépendances de la campagne

La révision testée de [PlantSimEngine #247](https://github.com/VirtualPlantLab/PlantSimEngine.jl/pull/247)
est `8df0ec97686893a883be5d156ee848938c97518d` (0.15.1, arbre
`9795b7c7c1440bc0eca24490ddf5fdd49c194f6c`). Le projet racine et les
exemples actifs concernés la demandent explicitement. Les archives de
mesures et l'environnement de référence du caféier restent inchangés.
La galerie utilise le pilote du caféier dans l'environnement racine.

## Régression et correction

Après le retrait de `birth_status_types`, la création de la première unité
de croissance pouvait échouer avec « Status reference classes are incompatible
with this prepared object configuration/raw family ». Les contrôles natifs
passaient pourtant, car leur adaptateur ne construit pas la même hiérarchie.

Le modèle d'organe déclare maintenant les dimensions, les temps de naissance
et d'émission, l'âge physiologique et la provenance des produits. La création
enregistre uniquement ces entrées dans le statut et conserve la description
botanique sur le MTG. Un lecteur externe qui utilisait les angles depuis le
statut doit les lire sur le nœud source. Les fonctions de paramétrage sont
évaluées une fois par plante avant la construction du modèle pour identifier
les symboles des produits. Elles doivent être indépendantes de l'ordre des
autres fonctions d'initialisation.

## Mesures locales

Julia 1.13.1 sur macOS arm64, sessions Kaimon, merisier original,
graine 1 et stade 6. Même résultat final en effectifs pour les deux parcours,
637 axes actifs et 2 334 organes actifs. Sept passages après un échauffement,
sans démarrage, lecture FPA, construction ni préparation initiale. D'autres
tests tournaient sur la machine. Les valeurs sont indicatives.

| Parcours | Médiane | Sept temps en ms |
|---|---:|---|
| Moteur natif Julia, croissance puis géométrie finale | 16,29 ms | 16,29 · 16,34 · 16,37 · 16,78 · 16,18 · 15,45 · 16,13 |
| Adaptateur natif sur PSE, 12 pas de 0,5 avec projection et géométrie, sans historique | 179,62 ms | 207,97 · 177,69 · 179,62 · 232,74 · 168,23 · 175,41 · 300,94 |

Pour reproduire la première ligne, inclure `dev/native/native.jl`, lire
`test/fixtures/native_originals/merisier.fpa` et créer un nouveau
`NativeAMAP.NativeModel(parameters; seed=1)` à chaque passage. Chronométrer
`NativeAMAP.advance_to!(model, 6; geometry=false)` et `NativeAMAP.geometry!(model)`.

Pour la seconde, inclure `benchmark/juliac/downstream_amapsim_checks.jl`
et utiliser `F = DownstreamAMAPSimChecks.F`. Construire un nouveau
`F.construct(config)` et appeler `F.prepare_baseline(fixture, config)` avec
une plante, le fichier ci-dessus, `steps=12`, `increment=0.5`, `seed=1`,
`outputs=:none`. Chronométrer uniquement les douze `PlantSimEngine.step!`.
Vérifier ensuite `F.work(simulation, fixture)`.

Le [contrôle à travail équivalent du 18 décembre](../merisier-2026-12-18/README.md)
isole le coût des objets individuels et remplace cette comparaison pour
estimer le surcoût de PSE au niveau plante.

La différence inclut la fréquence des reconstructions et la publication
des objets. Elle ne mesure pas à elle seule le coût du moteur PSE. Aucun
des deux temps ne mesure l'API publique `generate_plant` ou l'affichage.
La comparaison du 14 décembre entre JuliaC (14,53 ms) et C++ (14,83 ms)
portait sur la croissance et la géométrie finale en mono-thread. Ces deux
exécutables n'ont pas été reconstruits ni chronométrés ici.

## Contrôles effectués

- Les 6 144 assertions de `test/native_original_checks.jl` passent sur
  les références numériques issues du C++.
- Les 98 assertions de `DownstreamAMAPSimChecks.run_checks()` passent
  pour Branch46 et Merisier. Elles comparent des exécutions indépendantes,
  les états, la géométrie, les historiques et les flux aléatoires.
- Le contrôle `DownstreamAMAPSimMatrixChecks.check_ordinary_matrix()`
  retrouve les 77 points de référence sur cinq scénarios (87 assertions
  avec les contrôles des fichiers et des longueurs). Voir la
  [recette](../../../benchmark/juliac/README.md).
- Le couplage des FPA Rauh et Merisier avec ArchimedLight et
  PlantBiophysics passe les 1 265 assertions de
  `examples/ecophysiology/test/fpa_runtests.jl`.

L'atelier avait ajouté `PlantAxis.emission` au moteur natif. L'encodage
automatique de ce champ modifiait les 77 empreintes dès le premier point
(+18 octets au stade zéro pour Branch46 avec une plante). Le format v2
préserve les champs d'origine dans les deux encodeurs. Les contrôles
ordinaires continuent de comparer aussi la provenance. Aucune référence
historique n'a été recalculée. La vérification binaire de cette nouvelle
version reste à faire avec JuliaC.

Dans la base séparée `AmapSimEnv/bdd/ParameterFiles.Plant`, sept des neuf
fichiers ont fourni des simulations pour la galerie. `cecropia.fpa` a un
maximum de tests négatif à la ligne 59 et `Eucapf1Plante.fpa` produit un
temps d'événement négatif. Les originaux ont été conservés en l'état.
Ces essais bornés ne valident pas les paramètres sur le terrain.

## Guide et API publique

L'export Bonito passe les dix assertions du site. Il contient 55 pages
HTML et 57 fichiers d'état Bonito. La vérification locale des destinations
des liens et des images ne signale aucun fichier manquant. Dans Edge,
la lecture, la pause, le déplacement au clavier, le respect du réglage
de réduction des animations et le filtre des 178 lois fonctionnent.
Les quatre dessins pédagogiques sont produits par les mêmes fichiers FPA
que le lecteur télécharge.

Sur le code final, 135 assertions passent sur la déclaration des produits,
les naissances en Float32 et Float64, les erreurs de branchement et
l'initialisation. Les 82 assertions de génération publique passent aussi.
Le premier passage plus large avait signalé six assertions en échec.
Elles portaient toutes sur le même diagnostic pour un axe dont le produit
est une feuille. La correction limite les entrées PSE aux symboles
déclarés par le paramétrage. Si l'on force un autre produit sur un bourgeon
après la préparation du modèle, ses attributs restent sur le MTG et le
planificateur botanique produit le diagnostic attendu.

Les 372 assertions d'allocation de carbone passent dans une nouvelle
session Kaimon (2 min 28 s avec compilation). Lors d'un essai intermédiaire,
déclarer systématiquement Leaf, y compris pour les plantes sans ce produit,
avait entraîné une compilation très longue. Le passage groupé de six fichiers
a alors dépassé le délai de Kaimon. La vérification finale porte sur des
groupes ciblés. Elle ne couvre pas toute la suite du dépôt.

Les 36 contrôles d'import FPA et les 55 contrôles de modèles natifs
passent également, soit 680 assertions dans les trois groupes rejoués
après la dernière modification de l'initialisation. Les résultats
écophysiologiques et les mesures de temps plus haut ont été obtenus avant
cette dernière modification. Le scénario de performance utilise le moteur
natif et son adaptateur distinct.
