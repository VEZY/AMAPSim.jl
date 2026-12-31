# Feuille de route AMAPSim.jl

Mise à jour du **23 décembre 2026**. Ce document est l'unique feuille de route
active du projet. Les acquis, décisions et travaux restants des neuf anciens
plans et journaux temporaires ont été consolidés ici. Ces documents ont été
retirés du repository ; leurs anciennes cases à cocher, propositions d'API
et listes de blocages ne constituent plus une liste de tâches à exécuter.

## Objectif et périmètre

Importer les paramétrages FPA v2 dans un moteur Julia unique. La traduction
préserve les lois, les unités, les conventions d’âge et la provenance. Les
sorties historiques servent de témoins pour les règles étudiées. Les nouvelles
lois peuvent évoluer librement, sans exigence d’identité des tirages avec le
C++ ni de réexport universel en FPA.

La répartition reste : **AMAPSim** pour les règles botaniques et les événements ;
**MultiScaleTreeGraph** pour la topologie et les attributs scientifiques ;
**PlantSimEngine** pour l'exécution, les contrats, le statut fonctionnel et le
cycle de vie ; **PlantGeom** pour la géométrie ; **ArchimedLight** pour le
rayonnement ; **PlantBiophysics** et les modèles de demande/allocation/croissance
pour leurs hypothèses scientifiques. L'interface utilise ces mêmes objets.

Le mode fidèle aux règles AMAPsim reste reproductible. Les améliorations sont
des modèles ou options explicites, avec leurs propres validations.

## Couplage du caféier Rubi au 26 décembre 2026

Les trois exemples de lumière utilisent désormais les versions de General.
Avec ArchimedLight 0.4.1, PlantSimEngine 0.16.1 et PlantGeom 0.21.2, le
calcul annuel reproduit à l’octet près le CSV de référence des 365 jours.
Le comparateur et le caféier utilisent aussi PlantBiophysics 0.19.0.

- [x] Vérifier sur Metal le [bilan foliaire de Rubi par lots](examples/ecophysiology/test/coffee_carbon_gpu.jl).
  Sur six heures dont deux dans l’obscurité, le couvert passe de 206 à
  318 feuilles. L’écart absolu maximal de réserve entre CPU et Metal est
  inférieur à 3 × 10⁻⁸ g C par arbre. Seuls les échanges foliaires utilisent
  le GPU dans cet essai. La projection lumineuse sur Metal est vérifiée
  séparément.

### Référence du 23 décembre 2026

La [PR #19](https://github.com/VEZY/AMAPSim.jl/pull/19), qui reprend les
deux commits de la [PR #18](https://github.com/VEZY/AMAPSim.jl/pull/18),
est intégrée dans `main` au commit `7689ddb`. Les huit contrôles de la
révision `a233f50` ont réussi, dont [55 623 assertions du moteur et la
vérification des douze jeux de référence](https://github.com/VEZY/AMAPSim.jl/actions/runs/51292262796),
les [essais d’écophysiologie](https://github.com/VEZY/AMAPSim.jl/actions/runs/51292262766),
le [comparateur](https://github.com/VEZY/AMAPSim.jl/actions/runs/51292262811)
et [l’export Bonito](https://github.com/VEZY/AMAPSim.jl/actions/runs/51292262864).

Les trois exemples qui calculent l’interception lumineuse ont été testés
avec ArchimedLight 0.4.0 du registre General. Sous Julia 1.13.1, le
[projet d’écophysiologie](examples/ecophysiology/Project.toml) utilisait alors
PlantGeom 0.21.0, PlantBiophysics 0.18.1 et PlantSimEngine `8df0ec976`.
L’[exemple annuel](docs/src/58-yearly-light-coupling.md) emploie PlantGeom
0.21.1 pour ses 365 jours et ses quatre états géométriques.

- [x] Vérifier la [projection des triangles sur CPU et Metal](examples/ecophysiology/test/coffee_light_gpu.jl)
  dans ArchimedLight. Sur deux caféiers et six intervalles, dont deux
  dans l’obscurité, les 71 nouveaux entre-nœuds ont les mêmes identifiants.
  Pour chaque entre-nœud, les positions de son extrémité distale calculées
  sur CPU et avec Metal diffèrent de moins de 2,7 × 10⁻⁷ cm.
  Ce contrôle porte sur Metal, sans mesure de vitesse ni essai CUDA.
- [x] Relier la [réponse des pousses à la lumière](docs/src/53-coffee-growth-and-geometry.md)
  au [bilan carbone de chaque caféier](docs/src/59-leaf-photosynthesis-and-allocation.md)
  dans un [exemple Rubi sur CPU](examples/ecophysiology/coffee_carbon.jl).
  Les deux plantes partagent une scène optique. Chaque simulation de croissance
  garde sa réserve et ses intentions différées. Les [tests](examples/ecophysiology/test/coffee_carbon.jl)
  vérifient les échanges foliaires signés, les paiements par organe, la reprise
  et l’effet de la nouvelle géométrie sur les feuilles du voisin au pas suivant.
  La [PR #21](https://github.com/VEZY/AMAPSim.jl/pull/21) est intégrée à
  `main` au commit `2be8a40`. Le scénario court utilise des coûts fixes
  par organe et un rapport illustratif entre heure et âge virtuel.
- [x] Proposer une [horloge thermique](examples/growth_demand/models.jl)
  interchangeable avec le débit constant dans PlantSimEngine. Le
  [profil Rubi](examples/ecophysiology/coffee_development.jl) relie les
  degrés-jours au phyllochrone du tronc et permet de régler séparément
  les branches primaires et secondaires. Les [exemples](docs/src/59-leaf-photosynthesis-and-allocation.md)
  distinguent le développement potentiel journalier du bilan carbone horaire.
  La base de 10 °C de [DynACof](https://doi.org/10.1016/j.envsoft.2019.104609)
  et son emploi pour la croissance végétative de Rubi restent à éprouver.
- [ ] Rapprocher les températures de la parcelle des six dates de récolte.
  Estimer le nombre initial de métamères et distinguer le débourrement du
  rythme d’émission sur chaque axe actif. Réserver des dates pour la validation.
- [x] Relier la [demande en carbone](examples/ecophysiology/coffee_leaf_cost.jl)
  à la surface supplémentaire du limbe. Le scénario de départ utilise la
  surface foliaire spécifique et le coût de construction estimé chez Catuaí
  en plein soleil ([Cavatte et al., 2012](https://doi.org/10.1093/jxb/ers027)).
  Le tutoriel compare ces valeurs à celles de DynACof et à la surface
  foliaire spécifique mesurée chez Rubi irrigué au stade S3.
- [ ] Mesurer ou retrouver pour Rubi le coût de construction par unité
  de masse sèche et l’évolution de la surface foliaire spécifique pendant
  l’expansion. Tester la priorité donnée aux naissances avant l’expansion.
- [x] Facturer [l’allongement et l’épaississement des entre-nœuds](examples/ecophysiology/coffee_wood_cost.jl)
  sur le volume ajouté. Distinguer carbone incorporé et respiration de
  croissance. Comparer les paiements aux dimensions reconstruites et
  vérifier le rattrapage à âge constant.
- [x] Ajuster le [diamètre des branches primaires](examples/ecophysiology/coffee_diameter.jl)
  de Rubi à S3 en fonction de la surface foliaire portée. Vérifier la prédiction
  en retirant un caféier à la fois et comparer les masses à densité constante.
- [ ] Mesurer la décroissance du diamètre le long des axes et vérifier
  les longueurs du tronc avant de généraliser la loi à d’autres récoltes.
- [ ] Mesurer chez Rubi la masse sèche par volume frais sur les jeunes axes
  et distinguer tronc et rameaux. Confronter la masse cumulée des axes aux
  récoltes destructives à âge comparable. Tester le partage du carbone
  entre limbes et bois et le coefficient de respiration repris de DynACof.
- [ ] **Différé.** Après les prochaines versions de PlantSimEngine puis
  de PlantBiophysics, comparer les calculs par lots et sur GPU à la
  référence CPU. À travail identique, distinguer le coût du calcul
  physiologique de celui de la mise à jour des lots lors des naissances
  et des chutes de feuilles. Vérifier les trajectoires, les bilans et les
  historiques avant de comparer les durées.

## Import et essais du 21 décembre 2026

- [x] Conserver les âges numériques des FPA et résoudre les identifiants
  neutres à la demande. Les profils botaniques explicites peuvent être
  discontinus et doivent couvrir les âges réellement émis.
- [x] Traiter la néoformation binomiale négative, la dormance DRP à
  probabilité un et les rangs calculés sur le cycle du porteur. Empêcher
  une naissance antérieure à l’origine du temps pour les organes immédiats
  de nature 2. Les autres rétrodatations historiques méritent une étude
  séparée avant de mélanger ces profils sur une horloge commune.
- [x] Compléter les modes primaires, les tables DTA et la lecture des
  architectures historiques. Voir PAR-4 et PAR-5.
- [x] Tester les [réponses à l’environnement](examples/environment/README.md)
  sur des scènes fixes. L’expérience ArchimedLight mesure la lumière par
  direction sur un capteur virtuel. Le caféier sert à tester l’encombrement
  et la résultante des efforts sur le feuillage.
- [x] Coupler [deux caféiers Rubi](examples/ecophysiology/coffee_phototropism.jl)
  dans une scène ArchimedLight. Mesurer le PAR par direction aux apex
  avant la croissance des deux plantes. Le PAR total module la vigueur
  relative et l'élongation des nouveaux entre-nœuds. Sa répartition fixe
  leur orientation. Comparer séparément les deux réponses dans les douze
  simulations du [tutoriel](docs/src/53-coffee-growth-and-geometry.md).
- [x] Distribuer les sorties d’un [calcul lumineux commun](examples/ecophysiology/coffee_light_model.jl)
  par type d’organe dans PlantSimEngine. Les feuilles reçoivent l’aPPFD
  et les apex le PAR incident et sa direction moyenne. Le bois reste
  dans la scène pour l’ombrage.
- [x] Décaler les dates de plantation dans un essai à horloges indépendantes.
  L'exemple prévient quand l’âge local dépasse `glmaxcalc`. Deux autres
  essais repèrent les segments qui croisent un plan de taille et calculent
  la section conductrice des derniers cernes.
- [ ] Compléter le catalogue PlantGeom pour le palmier à huile. Les cinq
  noms manquants de la table Elaeis représentent dix entrées. Le dessin
  `rachis_Elaeis` est identique à `rachcoco` dans les archives examinées.
  Les trois segments de foliole et `rach107F` ont leurs propres sommets.
- [ ] Valider le pas de temps et calibrer le phototropisme par catégorie
  d’axe. Relier les autres observations locales aux événements de
  croissance. La fermeture du couvert, les dégâts
  de contact, l’acclimatation au vent et la reprise après taille demandent
  des données propres à chaque mécanisme.

**Contrôle sur le corpus local.** Au stade 1 avec la graine 1, les 357
fichiers v2 sont lus, importés dans un `PlantTemplate` et simulés par la voie
directe avec une géométrie non vide. Au point de départ `c969412`, les
effectifs respectifs étaient de 356, 256 et 320. Les 320 cas conservent
leur nombre de lignes géométriques. Les 25 fichiers v0 restent exclus du
lecteur v2. Les deux voies Julia donnent des tables identiques pour les
11 920 événements du stade 1 et pour 19 contrôles complémentaires à des
horizons et graines spécifiés. Une égalité entre ces voies ne valide ni les trajectoires
botaniques ni l’identité avec des simulations C++.

## Intégration du 18 décembre 2026

La branche de travail est `main`. Elle intègre la branche de qualification
`codex/amapsim-pse247` à partir de `d5a53a3`, les modifications de l’atelier,
le guide et les [contrôles historiques](https://github.com/VEZY/AMAPSim.jl/blob/2e78149f6cd22788abcca06362828d3e2e8b4b37/dev/evidence/cpp-julia-equivalent-2026-10-28/README.md).
Le [test à travail équivalent](dev/evidence/merisier-2026-12-18/README.md)
distingue le coût du pilotage de la plante de celui des objets individuels.
La révision testée de
[PlantSimEngine #247](https://github.com/VirtualPlantLab/PlantSimEngine.jl/pull/247)
est `8df0ec976`. Elle a supprimé `birth_status_types`. Les champs d'un produit
sont désormais déclarés par les entrées du modèle d'organe. Les annotations
structurelles restent accessibles sur le MTG.

Voir le [bilan de qualification](dev/evidence/pse247-2026-12-17/README.md)
pour les mesures, les branches déjà intégrées et les exclusions. Le
[guide Bonito](docs/README.md) propose un parcours de calibration et une
galerie produite par simulation.

## État de référence au 1er décembre 2026

La base de travail vérifiée à cette date associe PlantSimEngine `9c373255b` (PR #247) aux
adaptations AMAPSim `8c408eb` (PR #14). Cette dernière documente 77 points de
contrôle identiques entre Julia ordinaire et JuliaC pour cinq scénarios Branch46
et Merisier, sur **l'ancien commit PSE `9f1dd76`**. La PR AMAPSim #13 traite
séparément la planification apicale commune aux deux moteurs.
[PlantSimEngine #247](https://github.com/VirtualPlantLab/PlantSimEngine.jl/pull/247) ·
[Qualification AMAPSim #14](https://github.com/VEZY/AMAPSim.jl/pull/14) ·
[Planification apicale #13](https://github.com/VEZY/AMAPSim.jl/pull/13)

Un Merisier couplé exécuté sur `main` d'AMAPSim (`86a3215`) avec cette même
PR de PlantSimEngine échoue lors d'une naissance. `_add_hierarchy_node!`
appelle `add_organ!` avec l'ancien mot-clé `use_status_adapter`. La PR #14
transmet `initial_status=attributes` et déclare les champs des nouveaux
organes. La branche locale `codex/amapsim-pse247`, issue de #14, fixe les
révisions vérifiées dans les projets racine et écophysiologie.
[Adaptation des naissances dans la PR #14](https://github.com/VEZY/AMAPSim.jl/blob/8c408ebc03ffac51b736420fb710dbc245a664d8/src/models/architecture_development.jl#L1898)

1. **Rejeu vérifié sur les deux révisions.** Le 1er décembre, Kaimon sous
   Julia 1.13.1 (macOS arm64) a retrouvé en Julia ordinaire les **77/77** lignes
   des références gelées de la PR #14, tailles et deux empreintes SHA-256
   incluses. Branch46 couvre une et quatre plantes, avec et sans rétention
   (4 × 17 points). Le Merisier couvre neuf points, 733 nouveaux entre-nœuds
   au dernier contrôle et 1 554 tirages aléatoires cumulés. Dans les cinq cas,
   les fichiers de forçage et les sources sont restés identiques. Dans la même
   session, `generate_plant(path; stage=2, seed=1)` puis `build_geometry!`
   aboutissent sur les originaux `mod_Rauh.fpa` (1 079 objets PSE) et
   `merisier.fpa` (331). La preuve JuliaC citée ici date du 21 novembre.
   Les quatre comparaisons historiques avec le C++
   fournissent d'autres témoins pour les grands arbres Rauh et Merisier.
   [Références Branch46 et Merisier](https://github.com/VEZY/AMAPSim.jl/tree/8c408ebc03ffac51b736420fb710dbc245a664d8/benchmark/juliac/app/src/reference_cases) ·
   [Périmètre des comparaisons C++](dev/evidence/native-originals-2026-10-28/README.md)
2. **Livrer un exemple public de couplage reproductible (COUP-3/5).** Sur
   AMAPSim #14 et PSE #247, les 1 265 assertions de
   `examples/ecophysiology/test/fpa_runtests.jl` passent en Julia ordinaire.
   Le test utilise ArchimedLight 0.2.0, PlantBiophysics 0.18.1 et PlantGeom
   au commit `1e0051143` de la recette #14. Il exerce deux réserves initiales
   par profil, avec trois intervalles sur Rauh et quatre sur Merisier. Les
   paramètres de coût et l'horloge de développement restent illustratifs.
   [Test de couplage](examples/ecophysiology/test/fpa_runtests.jl) ·
   [Environnement de référence de la PR #14](https://github.com/VEZY/AMAPSim.jl/blob/8c408ebc03ffac51b736420fb710dbc245a664d8/benchmark/juliac/Project.toml)

   Le premier [exemple XPalm](examples/growth_demand/xpalm/run.jl) compose les
   degrés-jours de XPalm, l’horloge de développement, les événements botaniques
   natifs du FPA Merisier et la demande, l’allocation et l’expansion dans le
   même `CompositeModel`. Deux scénarios d’allocation suivent les mêmes
   identités et comparent la topologie et l’état du générateur aléatoire au
   témoin autonome. Les 74 tests couvrent les bilans journaliers, l’allométrie
   des feuilles et du bois en centimètres et l’expansion partielle. Pour la
   feuille n° 6, à stade constant, les longueurs réalisées sont 0, 15,49 et
   22 cm pour un potentiel de 22 cm. L’apport de carbone y est prescrit.
   Pour qualifier l’échange TOML (COUP-5), repartir de ce petit Merisier,
   désigner sa production foliaire, puis
   choisir les modèles de lumière, de photosynthèse et d'allocation dans un même
   `CompositeModel`. Déclarer l'allocation avec `Apply`, la remplacer avec
   `replace_model`, puis rouvrir le scénario TOML avec ses liaisons et
   sorties distribuées. Vérifier le propriétaire de chaque feuille, son premier
   intervalle d'assimilation, le bilan carbone et l'effet sur la croissance.
   [Boucle dynamique et conventions de surface](docs/src/59-leaf-photosynthesis-and-allocation.md)
3. **Compléter le parcours Paramétrage (UI-2/3).** Le nouvel
   [atelier d’axe de référence](examples/reference_axis/README.md) ouvre un
   FPA, importe les noms d’âges de sa CFG, édite les points et l’interpolation
   des 104 lois à une dimension, affiche résidence et destinations du bourgeon et
   enregistre un projet réouvrable ou un FPA. Les 56 contrôles de l’édition de
   document couvrent aussi les sources multilignes, Latin-1 et CRLF.
   Le [suivi des étapes historiques](docs/src/67-historical-workflow.md)
   distingue chaque geste du Qt AmapSimEdit et des modules Xplo/Simeo.
   L’atelier permet aussi de sélectionner ou dupliquer une production latérale,
   de choisir sa zone préformée ou néoformée et son mode de ramification, puis
   de modifier une loi sur une coupe à âge physiologique ou position fixés.
   Le FPA exporté et le projet rechargeable conservent les modifications.
   La commande **New plant** propose les réglages de création d’AmapSimEdit,
   un axe sans production ou le modèle courant comme gabarit sous un nouveau
   nom. Le parcours règle le bourgeon fondateur, les
   cycles et le polycyclisme, ajoute des productions et transmet leur rôle
   explicite à PlantSimEngine via `read_reference_axis_project`. Le modèle Qt
   neuf produit 0, 1, 3, 6 et 10 segments aux stades 0 à 4 avec la graine 1.
   L’axe seul en produit 0, 1, 2, 3 et 4. Le rejeu historique couvre également
   l’insertion de type 9 avec décalage radial au niveau du porteur.
   L’atelier regroupe les cinq rubriques de branche (forme, insertion,
   dimensions et élagage, prolepsie, sympodialité). Il édite les multiplicateurs
   de longueur et de diamètre et la survie à un âge et une position donnés.
   Il affecte un symbole graphique à chaque âge de contrôle et mémorise les
   colonnes de courbes choisies. Le panneau **Metamorphosis** permet de passer
   de la probabilité et de l’incrément simples à une durée de résidence et
   jusqu’à cinq destinations semi-markoviennes. Le projet conserve les deux
   calibrations et le FPA exporté reproduit les âges des unités de croissance
   du C++ sur l’axe isolé. L’import du CFG restaure les colonnes par production et zone puis les colonnes personnalisées.
   Les six colonnes du merisier ouvrent leurs lois aux âges du tableau. Certains anciens contrôles
   de géométrie propres aux productions restent sans équivalent dans le FPA V2.
4. **Relier le mode Simulation au paramétrage (UI-1/4, PERF-3).** Simuler la
   définition acceptée, comparer au même stade deux plantes ou deux scénarios,
   parcourir les captures et revenir du clic sur un organe à sa loi. Un retour
   dans l'historique doit préserver le simulateur et son générateur aléatoire.
   Dans l’atelier Bonito/WGLMakie en anglais, on choisit un point sur la courbe
   pour modifier sa valeur ou le supprimer. Les deux moteurs affichent le
   squelette ou les surfaces en volume à chaque stade. Une ligne du tableau
   sélectionne la production correspondante, y compris l’axe fondateur.
   Le catalogue `.headeropf` fournit les formes dessinées aux dimensions
   calculées. Il peut être importé et enregistré dans le projet. Les feuilles
   peuvent être masquées pour examiner les branches. Ces gestes, l’export
   du FPA et la navigation entre stades ont été vérifiés dans Chromium et
   WebKit sur macOS. [Exemple du merisier](examples/reference_axis/README.md)
   Avec le lanceur de l’atelier, le rejeu historique LP64 est proposé par
   défaut. Le comparateur affiche les deux squelettes dans le même repère,
   détaille les effectifs par production et signale les sites modifiés. Sur le
   Merisier de graine 1 au stade 2, le C++ et le rejeu historique passent de
   25 à 24 feuilles quand on annule la probabilité initiale de ramification
   immédiate de la zone néoformée à l’âge 1, position 1. La feuille disparue
   était au rang 6 du rameau inséré au rang 11 du tronc. Le moteur Julia
   courant reste sélectionnable pour travailler avec l’architecture
   PlantSimEngine. [Cas de vérification](test/extensions/lateral_replay.jl)
   Les [tests du visualiseur](test/extensions/reference_axis_views.jl)
   vérifient que le dernier squelette est identique après un saut
   direct ou après une capture intermédiaire. Dans la vue 3D, un clic sur le
   segment permet d’ouvrir sa loi de longueur ou de diamètre à l’âge retenu
   par le moteur. Pour la feuille du merisier ci-dessus, il s’agit de l’âge
   601, alors que le rameau porteur est à 237. Le clic ouvre aussi le
   symbole graphique et les multiplicateurs de longueur et diamètre à leurs
   coordonnées FPA. Il reste à relier les lois de ramification au site
   d’émission. Comparer les mêmes captures au
   GLMakie existant sur Windows, Linux et macOS, en mesurant le premier
   affichage à froid, le recalcul d'un candidat à chaud, le passage entre
   stades déjà calculés et la mémoire après plusieurs simulations. Prendre un
   petit arbre et le Merisier au stade 20 (56 951 organes dans le témoin
   architectural) pour distinguer coût de simulation, transfert et rendu.
   BonitoBook pourra servir de carnet pour les mesures, ajustements et jeux de
   validation indépendants (EXT-2). [BonitoWidgets](https://bonito.sh/dev/v5-release.html#bonitowidgets) ·
   [Présentation Makie à JuliaCon 2026](https://pretalx.com/juliacon-2026/talk/3NCWH3/) ·
   [BonitoBook](https://bonitobook.org/)

   Le [comparateur GLMakie](examples/interactive_growth/README.md) charge les
   symboles du `.headeropf` associé au FPA dans son éditeur architectural.
   Sur Rauh avec la bibliothèque d’origine, les douze feuilles au stade 1
   reprennent leur limbe. Sur le Merisier au stade 2, le C++ compte
   25 feuilles pour 71 organes. Dans le comparateur fonctionnel, la largeur
   relative du limbe reprend celle du symbole source. Ce scénario garde son
   échelle réduite et ses réserves illustratives. Les aperçus corrigés et les
   paramètres sont documentés à côté des exemples.

## Référence historique d’octobre 2026 et sens des statuts

La branche **`main`** a été consolidée et poussée le
24 octobre 2026 avec les 153 commits de `canonical-botanical-mtg`. La migration
des dépendances enregistrées (`c4de32d`, [PR #10 fusionnée](https://github.com/VEZY/AMAPSim.jl/pull/10))
et les mises à jour utiles de CI/compatibilité sont intégrées. Les anciennes
branches sont supprimées ; les commits des essais CI ponctuels restent dans
l'historique sans réintroduire leurs scripts obsolètes. Cette consolidation
préserve le moteur architectural et les fixtures historiques validés.

Cette consolidation a été vérifiée par lots via Kaimon. Les 238 contrôles C++,
les 172 contrôles du scénario café autonome et un dernier lot de 12 943
assertions se recouvrent. Ce dernier lot (233 s sur 600 s) incluait les
298 contrôles qualité/assets et 44 cas `broken` sur PlantGeom 0.20.0.
La [CI GitHub du 24 octobre](https://github.com/VEZY/AMAPSim.jl/actions/runs/40076440513)
était bloquée par la facturation. Les contrôles de décembre figurent en
tête de cette feuille de route.

Le 19 octobre 2026, les environnements ont été résolus puis validés via Kaimon
2.9.0 sous Julia 1.13.1 : PlantSimEngine 0.15.1, PlantGeom 0.20.0,
MultiScaleTreeGraph 0.16.0 et PlantMeteo 0.9.1 proviennent des registres,
sans dépendance par chemin vers un sibling. Les manifestes résolus, rapports
d’environnement et résultats datés sont conservés hors du package ; les hashes et
limites figurent dans les [preuves BASE-1/PAR-1](dev/evidence/base1-par1-2026-10-19/README.md).
La lecture en lot couvre 298/298 FPA et les 303 cas déclarés, sans modifier les
entrées. PAR-2 apporte désormais 26 comparaisons mécanistes déterministes avec
un moteur C++ indépendant : événements, états et comptes observés concordent
exactement. Les 32 écarts de coordonnées initialement déclarés sur ces petits
cas sont résolus aux seuils inchangés après PAR-4 ; leurs exceptions obsolètes
sont retirées le 24 octobre. Les preuves et leurs limites sont dans le
[rapport PAR-2](dev/evidence/par2-2026-10-19/README.md). La parité globale de
topologie, de distributions et de géométrie reste à établir ; les acceptations
bornées PAR-3 et PAR-4 permettent néanmoins de poursuivre les usages protégés.

Les validations distantes du 14 octobre restent des preuves historiques :
[matrice Julia, CLI, extensions, outils de référence et benchmark de contrôle](https://github.com/VEZY/AMAPSim.jl/actions/runs/35599669279),
[tests de PR](https://github.com/VEZY/AMAPSim.jl/actions/runs/35599666532)
et [documentation](https://github.com/VEZY/AMAPSim.jl/actions/runs/35599666262).
Les validations locales du 19 octobre sont consignées séparément dans les
preuves datées ci-dessus ; elles ne constituent pas une nouvelle CI distante.

- **Fait** : implémentation présente ; la preuve citée précise sa portée.
- **Partiel** : chemin utilisable, avec un besoin ou une validation encore ouvert.
- **À intégrer** : travail existant sur une autre branche, absent du checkout.
- **À faire** : travail restant décrit ci-dessous.
- **Différé** : besoin retenu sans priorité pour la première version utile.

Un test réussi ne vaut pas calibration biologique ; une CI verte ne vaut pas
validation de performance, fusion, publication ou parité historique complète.

## Acquis à conserver

| Domaine | Statut | Acquis et limite |
| --- | --- | --- |
| Lecture FPA | Fait | Parseur version 2, validation, indices historiques, courbes/surfaces et provenance. Lecture vérifiée des 298 FPA version 2 et des 303 cas déclarés (PAR-1) ; parité des simulations encore ouverte. |
| Développement architectural | Fait | Files d'événements, dormance, croissance préformée/néoformée, mortalité, ramifications et réitération, élagage et coordination multi-plantes. La parité authentique complète reste ouverte. |
| Topologie et organes | Fait | Schéma natif v0.3, phytomères réalisés, registre privé des tentatives, Leaves natives créées par le développement ; ajout, suppression et réorganisation via PlantSimEngine. |
| API native | Fait | Catégories d'axes, sélecteurs botaniques, applications nommées, templates, scènes hétérogènes, overrides par instance et par objet, remplacement et switching. COUP-6 vérifie les contrats scientifiques de `SwitchingModel`. |
| Échange natif | Partiel | TOML versionné avec registre de modèles, MTG natif et OPF autonome. Overrides par objet et certains bindings restent script-only ; destinations distribuées et format complet de paramètres restent ouverts. |
| Géométrie et feuilles | Partiel | Dimensions, phyllotaxie, insertion, flexion, maillages foliaires partagés et reconstruction PlantGeom. Géométrie historique globale et feuilles composées restent à traiter. |
| Exemple coffee | Fait | Leaves natives, géométrie, cycle de vie, croissance radiale, provenance et ensemble de seeds. Démonstrateur documenté, sans calibration générale de l'espèce ni calendrier validé. |
| Lumière dynamique | Partiel | ArchimedLight calcule le rayonnement sur la géométrie présente en début d'intervalle et distribue ses sorties aux organes par propriétaire. Les nouvelles feuilles participent à l'intervalle suivant. Les correspondances temps physique/stade restent exploratoires. |
| Photosynthèse et allocation | Partiel | Sur de petits cas, le scénario MTG couple Monteith, FvCB et Medlyn à un bilan carbone et finance ou reporte la création d'organes. Le visualiseur natif utilise FvCB/Medlyn à température imposée et limite masse et dimensions réalisées. Les paramètres physiologiques sont illustratifs. La composition complète depuis l'API native et son échange TOML restent ouverts (COUP-5). |
| Interface | Partiel | L'éditeur Bonito gère scènes, templates et applications. GLMakie offre le rejeu par stades, la comparaison de deux réserves de carbone et l'édition de deux multiplicateurs FPA (longueur, diamètre) avec patch reproductible. L’atelier WGLMakie édite les lois FPA, compare les stades et affiche les surfaces des organes avec les deux moteurs. Le parcours botanique complet et sa qualification multiplateforme restent à réaliser. |
| Validation et performance | Partiel | Douze fixtures synthétiques préservées et 26 cas mécanistes C++ indépendants, hachés et rejouables hors ligne ; tests, CI, documentation et benchmarks avec provenance. Parité globale et budgets temps réel restent ouverts. |
| Dette de conception | Fait | Chantier local clôturé dans l'historique du projet : identité/statut, mutations MTG, contrats et migrations ont été traités. Ne pas rouvrir les anciens problèmes sans régression démontrée. |
| Dépendances enregistrées | Partiel | La migration d’octobre reste documentée dans BASE-1. Le projet utilise PlantSimEngine 0.16 et PlantGeom 0.21.1 depuis General. Il reste à qualifier les versions enregistrées pour la [première publication](docs/src/92-release-checklist.md). |

Références maintenues : [fonctionnalités](docs/src/90-supported-features.md),
[validation](docs/src/70-validation.md), [API native](docs/src/12-native-quickstart.md),
[éditeur actuel](docs/src/66-native-editor.md),
[couplage physiologique](docs/src/59-leaf-photosynthesis-and-allocation.md).

## Priorités et ordre d'exécution

**P0** stabilise la base et la compatibilité historique ; **P1** fournit les
premiers usages interactifs et couplés mesurés ; **P2** élargit ces usages ;
**P3** reste différé. Les dépendances indiquent l'ordre technique, sans imposer
d'attendre une parité universelle pour expérimenter sur un cas déjà protégé.

| Ordre | Priorité | Lot | Livrable attendu |
| --- | --- | --- | --- |
| 1 | P0 | BASE-1, DOC-1 | Base reproductible identifiée et documentation réconciliée. |
| 2 | P0 | PAR-1 à PAR-4 | Corpus FPA vérifié, mécanismes comparés ; tranche géométrique Rauh/Merisier au stade 2 acceptée. Compléments globaux hors du chemin critique. |
| 3 | P1 | PERF-1, UI-1 | Petit visualiseur progressif instrumenté et choix de backend fondé sur les mesures. |
| 4 | P1 | COUP-6, COUP-1 à COUP-3 | Contrats vérifiés et premier cycle demande → allocation → croissance sur plusieurs pas. Peut avancer en parallèle du lot 3. |
| 5 | P1/P2 | UI-2, UI-3, PERF-2, PERF-3 | Édition botanique, comparaison de candidats et optimisations justifiées par le prototype. |
| 6 | P2 | PAR-5, COUP-4, COUP-5, UI-4, EXT-1 | Imports historiques, contexte environnemental, échange des couplages, sélection 3D et organes composés. |
| 7 | P2/P3 | EXT-2, EXT-3 | Évaluation/calibration et fonctionnalités supplémentaires selon les besoins. |
| 8 | P3 | EXT-4 | Générateur foliaire paramétrique texturé dans PlantGeom, puis intégration AMAPSim et démonstrateur visuel validé. Chantier différé. |

**Point d'arrêt PAR-4 (23 octobre) :** la tranche Rauh/Merisier au stade 2 est
terminée et suffisante pour avancer. **COUP-6, COUP-1 et le prototype COUP-2
sont validés le 24 octobre.** Une première tranche **COUP-3** ferme maintenant
la boucle lumière → Monteith/FvCB/Medlyn → bilan carbone → création d'organes,
sur une puis deux plantes synthétiques et quelques pas, avec IDs sources
recouvrants et comptes carbone séparés. L'expansion progressive préfinancée
et l'abscission foliaire sont maintenant validées sur ces deux plantes.
L'éditeur UI-2/UI-3 peut
continuer par petits incréments sur la boucle FPA déjà utilisable. Les compléments
PAR-4 restent explicites ci-dessous, sans poursuivre l'identité des arrondis C++.

### Base et documentation

- [x] **BASE-1 — choisir et consolider la base validée (P0).** Fusion locale
  `415922a` de la migration existante, nettoyage et feuille de route préservés.
  Dépendances enregistrées et environnements résolus conservés ; voir les
  [preuves du 19 octobre](dev/evidence/base1-par1-2026-10-19/README.md).
  **Acceptation satisfaite :** sources enregistrées sans chemins vers des
  siblings, manifestes conservés, 12 fixtures / 38 fichiers hachés inchangés,
  suite complète 7 313/7 313, CLI 42/42, extensions 40/40, documentation et six
  cas de benchmark de contrôle validés via Kaimon ; 79/79 tests Python passés
  séparément. Aucun seuil de performance n'est revendiqué.
- [ ] **DOC-1 — réconcilier les bilans maintenus (P0).** Actualiser les anciens
  inventaires de dépendances, totaux de tests et blocages de release à partir du
  candidat retenu. Distinguer cette feuille de route, les frontières publiques
  et les preuves datées ; utiliser l'historique Git pour les anciens incréments.
  **Acceptation :** aucun ancien blocage présenté comme actuel sans vérification,
  liens valides et build documentaire sur l'environnement retenu.

### Parité AMAPsim

- [x] **PAR-1 — couvrir le corpus historique (P0 ; après BASE-1).** Audit
  reproductible : 298/298 FPA version 2 lus, 303/303 cas déclarés expliqués,
  13 familles et 435 ressources hachées. Les cinq cas supplémentaires réutilisent
  cinq FPA SPG aux horizons 3 et 4. Le fallback d'encodage existant suffit pour
  cinq fichiers ; aucune correction du parseur ni valeur source modifiée.
  **Acceptation satisfaite :** résultat explicite par entrée, hashes et
  provenance, rejeu identique dans une session Kaimon fraîche et tests ciblés
  55/55. Les ressources sont inventoriées ; leur résolution et les simulations
  ne sont pas validées. Voir le [rapport et ses limites](dev/evidence/base1-par1-2026-10-19/README.md).
- [x] **PAR-2 — comparer les mécanismes indépendamment (P0 ; après PAR-1).**
  26 cas de 13 profils déterministes : dormance, ramifications, tests non
  réalisés, fins de cycle, mortalité, élagage et insertion géométrique. Deux
  seeds par profil et deux processus C++ frais par cas donnent 52 captures
  reproductibles ; les attentes sont extraites uniquement de leurs traces.
  Ordonnancement, calendrier et compte des tests, insertion primaire et
  consommation des événements ont été corrigés selon ces observations.
  **Acceptation mécaniste satisfaite via Kaimon :** traces, événements, états,
  ramifications et comptes topologiques observés concordent exactement. Les
  32 écarts géométriques initialement déclarés sur 10 cas ont été recontrôlés
  après PAR-4 : aucun écart ne reste aux seuils inchangés (`atol=1e-7`,
  `rtol=1e-12`). Seules les exceptions devenues obsolètes et leurs hashes de
  manifestes sont actualisées ; captures C++, entrées et attentes restent
  inchangées. Voir le [reçu courant](dev/parity/mechanism-residual-refresh.toml).
  Les 157 fichiers du nouveau registre
  sont vérifiés et rejouables sans moteur historique ; les 38 fichiers du
  registre synthétique original restent inchangés. La validation Kaimon
  combine une suite complète et le rejeu des quatre tests ajustés :
  7633 assertions couvertes sans échec restant, à code de production
  inchangé. La documentation et les 96 tests Python passent également.
  Les limites géométriques et du mode primaire 6 restent dans PAR-4.
  Voir le [rapport et les reçus](dev/evidence/par2-2026-10-19/README.md).
- [x] **PAR-3 — établir une validation déterministe raisonnable de la topologie (P0 ; après PAR-2).**
  Réévaluer Rauh et le résidu latéral Merisier avec des observables concordants.
  Le premier jalon a corrigé la confusion entre tests et Internodes réalisés,
  la visibilité des conteneurs vides et le rang réalisé du porteur ; les états
  `DEATH` ambigus et les âges de définitions différentes restent indisponibles.
  Les nouvelles références authentiques reproduisent les hashes historiques,
  avec chaîne de provenance vérifiée. Les 28 microcaptures conservent leurs
  six échecs explicites. Quatre captures supplémentaires avec `-S0 -s0`
  montrent que la simplification historique partage des topologies et change
  les effectifs : le déficit Rauh de 606 devient un excédent Julia de 77 sur
  ce seed ; cela n'établit aucune équivalence de distributions. Définir
  explicitement le mode de référence avant les ensembles et distinguer les
  réalisations indépendantes du comportement simplifié partagé.
  Aucun holdout n'est généré. Voir les
  [contrats et preuves](dev/evidence/par3-2026-10-19/README.md).
  Une paire déterministe supplémentaire confirme le masque global U sur son
  contraste ciblé ; le lecteur accepte désormais les niveaux U/Z omis dans
  `CLASSES`, avec zéros de lignes exportées sans inférence d'organes logiques.
  Validation Kaimon : suite native terminée avec 7 687 réussites et un échec
  Aqua, corrigé par une borne de signature ; le rejeu ciblé incluant Aqua
  passe 1 366 assertions et les 12 trajectoires avant/après optimisation
  concordent encore. Il ne s'agit pas d'une nouvelle suite complète verte.
  Les 142 tests de l'outillage de référence passent ; les fixtures figées
  restent inchangées. Les [reçus](dev/evidence/par3-2026-10-19/validation.json)
  conservent les échecs et interruptions antérieurs.
  **Projection des niveaux compressés terminée pour la topologie non
  simplifiée :** masque global U/C/Z calculé avant filtrage des conteneurs
  vides et des sous-arbres Nature 2, comptes d'export distincts des candidats,
  et contrat explicite utilisé par les comparateurs. Cinq contrôles C++ gelés
  avant capture donnent dix captures authentifiées ; le rejeu Julia concorde
  sur les comptes, classes/échelles compressées et ordres. Les résumés génériques
  ne capturent toujours pas C par ordre et le signalent indisponible ; le
  fixture ciblé le conserve directement depuis les lignes brutes.
  Validation Kaimon du lot : 1 432 assertions ciblées, 56 de rejeu indépendant
  et 81 de préparation des distributions ; 151 tests d'outillage passent.
  Aucun nouveau passage de la suite complète n'est revendiqué. Les diagnostics
  Rauh/Merisier régénérés conservent les compteurs natifs et les écarts connus.
  Voir le [rapport du lot](dev/evidence/par3-projection-2026-10-19/README.md).
  Les protocoles de distributions et leur planificateur restent des propositions
  historiques ; ils ne définissent plus la prochaine étape de PAR-3.
  **Évaluateur d'incertitude implémenté :** contrastes de Welch propres à chaque
  borne du rapport des moyennes, bandes DKW marginales avec borne d'union et
  rapports de quantiles obtenus par inversion de CDF. Le noyau passe 285
  assertions via Kaimon, dont des oracles R indépendants et des cas adverses
  d'arrondi, de variance nulle et de queues non bornées. L'adaptateur hors ligne
  impose les ensembles de graines prévus, les identités et les reçus hachés,
  sans compter les répétitions techniques comme des plantes supplémentaires.
  L'admission passe 58 assertions et les 81 régressions de préparation restent
  vertes, soit 424 assertions ciblées pour ce lot, sans nouvelle suite complète.
  Les preuves et le résultat du contrôle d'admission sont dans le
  [rapport d'incertitude](dev/evidence/par3-uncertainty-2026-10-19/README.md).
  **Réorientation demandée :** la campagne 32/512 et ses 3 272 invocations sont
  retirées du plan courant, car leur coût est disproportionné pour diagnostiquer
  la parité. La [proposition chiffrée](reference/legacy/distributions/final-proposal-v1/README.md)
  reste conservée comme preuve de cette option écartée ; ses fichiers et reçus
  figés ne sont pas réécrits. L'évaluateur d'incertitude n'est pas un prérequis
  de la validation déterministe. Aucun ensemble n'a été généré.
  **Prochaine étape :** exploiter les petits cas et traces C++ de PAR-2 pour
  comparer les mécanismes avec des tirages contrôlés. Une graine fixe permet
  de reproduire chaque moteur ; elle ne suffit pas à aligner leurs tirages.
  L'audit confirme `Xoshiro` et Distributions.jl côté Julia, avec des algorithmes
  de lois différents de ceux du C++. **Prototype implémenté :** une microplante,
  une Bernoulli de survie à 0,5 et deux fichiers partagés contenant respectivement
  0,25 et 0,75. Deux captures C++ indépendantes concordent avec le rejeu Julia :
  survie puis mort du bourgeon, un événement à t=1 et un entre-nœud réalisé dans
  les deux cas (la mortalité suit la croissance). Chacun consomme exactement
  un tirage ; les valeurs manquantes, restantes ou attribuées à une autre loi
  sont refusées. `rng_factory` intervient désormais avant l'initialisation du
  bourgeon, sans changer le comportement par défaut. Les [preuves du prototype](https://github.com/VEZY/AMAPSim.jl/blob/2e78149f6cd22788abcca06362828d3e2e8b4b37/dev/evidence/par3-replay-2026-10-20/README.md)
  et ses petites références C++ sont conservées ; les tests courants ne
  démarrent ni Docker ni compilation C++. Validation Kaimon : 244 assertions
  de rejeu et 89 régressions du contrat retiré, soit 333 assertions ciblées
  en 18,1 secondes hors démarrage/chargement ; pas de nouvelle suite complète.
  Poursuivre ensuite sur un autre mécanisme isolé, avec un contexte de tirage
  explicite et arrêt à la première divergence. La politique générale de
  compatibilité des lois n'est pas encore implémentée par ce prototype.
  Vérifier séparément les transformations des lois et les règles d'architecture :
  forcer un résultat tiré ne prouve pas que la loi qui le produit est correcte.
  L'oracle C++ recompilé et le binaire historique restent deux références
  distinctes ; un rejeu instrumenté du premier ne valide pas le second.
  Le prototype ne construit ni géométrie ni exports volumineux ; son entrée
  de tests ciblée évite de parcourir tous les sources et exemples du dépôt.
  **Extension binomiale sur une petite ramification :** la préformation réelle
  `binodec(2, 0,5, 0)` du C++ reçoit deux uniformes partagés avec Julia.
  Les trois séquences `(0,75 ; 0,75)`, `(0,25 ; 0,75)` et `(0,25 ; 0,25)`
  donnent respectivement zéro, un et deux entre-nœuds porteurs, chacun portant
  une branche immédiate déterministe. Ce cas teste la transformation binomiale
  historique (deux essais Bernoulli en précision `float`) et sa propagation
  dans l'architecture, sans modifier le moteur ni le tirage Julia par défaut.
  Les nouvelles captures et les [preuves du lot](https://github.com/VEZY/AMAPSim.jl/blob/2e78149f6cd22788abcca06362828d3e2e8b4b37/dev/evidence/par3-binomial-replay-2026-10-20/README.md)
  sont distinctes du prototype Bernoulli et des références historiques figées.
  Validation Kaimon : **757 assertions ciblées**, dont **424 binomiales**, en
  **22,2 secondes** hors démarrage/chargement (3,5 secondes pour le testset
  binomial). Tirages, comptes, événements, attaches, dates de naissance et âges
  initiaux concordent ; les 333 régressions du lot précédent passent encore.
  Six tests hors ligne du producteur et onze contrôles du header passent.
  Aucun nouvel ensemble ni passage de suite complète ; les 214 fichiers
  précédemment figés restent inchangés.
  **Rejeu mixte avec enfant actif :** trois petits scénarios combinent la
  préformation binomiale et la survie Bernoulli, avec six uniformes partagés
  et un enfant qui croît à 0,75 puis 1. Chaque appel vérifie son événement,
  axe, temps, GU, cycle, site, rôle et loi avant de consommer le tirage.
  Le cas avec fin de cycle a révélé un vrai écart : le C++ se repositionne
  temporairement sur le dernier entre-nœud réalisé avant ramification ;
  Julia utilisait la position après remplissage des tests restants et
  supprimait cette branche. La position de ramification est corrigée,
  sans perdre les compteurs et tirages de la queue de cycle. Les trois
  tapes prédéclarées et les références C++ restent inchangées. Voir les
  [preuves mixtes](https://github.com/VEZY/AMAPSim.jl/blob/2e78149f6cd22788abcca06362828d3e2e8b4b37/dev/evidence/par3-mixed-replay-2026-10-20/README.md).
  Validation Kaimon : **1 601 assertions ciblées**, dont **844 mixtes**, en
  **28,4 secondes** hors démarrage/chargement ; les 757 régressions précédentes
  passent. Le correctif passe également **92 assertions** sur les **26 cas
  mécanistes C++ historiques**, en 18,6 secondes. Six tests du producteur et
  quatorze contrôles du header passent. Pas de nouvelle suite complète ; les
  références historiques, les anciens rejeux et leurs producteurs sont préservés.
  Les coûts historiques Julia incluent parsing, construction et croissance
  sous `--compile=yes -O0`, sans mesure d'un débit stabilisé ; les exports sont
  hors de ce timer. Mesurer le coût d'une exécution Julia optimisée avant
  toute extrapolation.
  **Profil Rauh authentique, arrêt au premier écart :** le stade 1 demandé
  s'arrête dès l'initialisation, avant tout événement. Pour la non-différenciation
  `binodec(-1,1,0)`, le C++ consomme l'uniforme partagé 0,25 et renvoie 0 ;
  Julia renvoie également 0, sans tirage. C'est un écart de consommation RNG,
  pas encore un écart botanique. Aucun tirage artificiel ni stade ultérieur
  n'a été exécuté. Les captures C++ record/replay indépendantes concordent ;
  les [preuves Rauh](https://github.com/VEZY/AMAPSim.jl/blob/2e78149f6cd22788abcca06362828d3e2e8b4b37/dev/evidence/par3-short-profile-rauh-2026-10-20/README.md)
  consignent le stade atteint 0, zéro événement et `completed=false`.
  Validation Kaimon : **1 796 assertions ciblées**, dont **195 nouvelles**,
  en **34,5 secondes** hors démarrage/chargement. Six tests du producteur et
  treize contrôles du header passent ; les 662 fichiers existants figés sont
  préservés.
  **Confirmation Merisier :** après publication du lot Rauh, le fichier
  Merisier authentique donne le même premier écart : résultat brut 0 des
  deux côtés, un uniforme C++ contre zéro Julia, avant tout événement.
  Les [preuves Merisier](https://github.com/VEZY/AMAPSim.jl/blob/2e78149f6cd22788abcca06362828d3e2e8b4b37/dev/evidence/par3-short-profile-merisier-2026-10-20/README.md)
  conservent les captures propres à chaque entrée ; les références et preuves
  Rauh restent inchangées. La passe Kaimon finale valide **1 863 assertions**,
  dont **262** sur les profils courts, en **35,5 secondes** hors démarrage et
  chargement. Six tests hors ligne passent sur les deux profils. Aucun stade
  de croissance court n'est encore validé : traiter le contrat de consommation
  de ce cas déterministe avant de reprendre les comparaisons événementielles.
  **Correction de consommation et reprise :** les résidences historiques
  `n<0,p=1` consomment maintenant leur uniforme, pour le primaire comme pour
  les axes latéraux, via un helper privé de production. Les samplers standard
  publics gardent leurs raccourcis déterministes. Les résultats ci-dessus
  décrivent l'état antérieur ; leurs captures et preuves restent inchangées.
  La reprise au stade 1 utilise le moteur ordinaire, les mêmes uniformes et
  une comparaison après chaque événement, avant le candidat suivant.
  **Premier nouvel écart :** naissance du premier axe latéral à **0,20 C++
  contre 0,24 Julia** pour Rauh (événement 6), et **0,0100 contre 0,0125** pour
  Merisier (événement 5), en coordonnée de développement native. Cinq événements
  Rauh et quatre Merisier concordent intégralement avant cet écart ; quatre
  résidences et quatre tirages concordent pour chaque profil. L'événement
  suivant n'est pas exécuté. Le stade 1 n'est pas validé globalement.
  Les [preuves de reprise](https://github.com/VEZY/AMAPSim.jl/blob/2e78149f6cd22788abcca06362828d3e2e8b4b37/dev/evidence/par3-negative-endpoint-replay-2026-10-20/README.md)
  enregistrent les préfixes, limites et champs comparés. Validation Kaimon :
  **2 130 assertions de régression + 185 nouvelles**, en deux passes de
  **62,4 s + 23,8 s** hors démarrage/chargement ; **19 tests hors ligne C++**
  passent. Aucun ensemble ni nouvelle suite complète.
  **Correction des naissances et nouvelle reprise :** les branches immédiates
  de Nature 2 naissent désormais au temps du dispatch moins l'intervalle courant
  du porteur, conformément au C++. Cette date est portée par l'axe, sa pousse
  annuelle et son bourgeon ; elle ancre également le premier événement enfant.
  Le recalcul d'intervalle de fin de GU suit aussi la condition C++ lorsque le
  porteur s'arrête par mortalité ou par nombre maximal de GU.
  Les Natures 0 et 1 conservent leur date de dispatch. **Rauh concorde jusqu'au
  stade 1** sur les champs observés : **29 événements et 73 résidences/tirages
  partagés**, y compris les branches et les premiers événements enfants.
  **Merisier concorde sur 20 événements et 27 résidences/tirages**, puis atteint
  la limite explicite de l'outil de rejeu : une Bernoulli à probabilité Float32
  ≈ 0,4 dans l'événement 21. Aucun nouvel écart botanique n'est observé avant
  cet arrêt ; le stade 1 Merisier reste à valider. Les
  [preuves de cette reprise](https://github.com/VEZY/AMAPSim.jl/blob/2e78149f6cd22788abcca06362828d3e2e8b4b37/dev/evidence/par3-lateral-birth-replay-2026-10-20/README.md)
  distinguent l'horizon concordant de Rauh de ce préfixe Merisier incomplet et
  conservent les anciennes références. Validation Kaimon : **3 431 assertions
  de régression + 387 assertions ciblées**, en **71,0 s + 80,6 s** hors
  démarrage/chargement ; **15 contrôles hors ligne** passent.
  **Instrumentation Bernoulli et reprise Merisier :** le site réel est une
  ramification différée **RETARDE1, production latérale 1**, à probabilité
  Float32 ≈ 0,4. Le C++ observe désormais le phytomère scanné, ses compteurs,
  le rang axillaire, le tirage et le résultat natif. Avec les mêmes valeurs,
  **Merisier concorde jusqu'au stade 1** sur les champs observés : **22
  événements et 38 tirages**, dont **34 résidences et 4 Bernoulli axillaires**.
  Aucun nouvel écart n'est observé dans cet horizon. Les
  [preuves et limites](https://github.com/VEZY/AMAPSim.jl/blob/2e78149f6cd22788abcca06362828d3e2e8b4b37/dev/evidence/par3-axillary-profile-replay-2026-10-20/README.md)
  conservent une référence C++ indépendante et distinguent l'accord borné d'une
  parité globale. L'observateur Julia reste opt-in ; le moteur botanique et les
  anciennes références sont préservés. Validation Kaimon : **387 assertions
  historiques + 1 651 nouvelles**, en **85,1 s + 34,5 s** hors démarrage et
  chargement ; **13 contrôles de capture/extraction** passent.
  **Stade 2 demandé, arrêt au premier écart :** les nouvelles captures C++
  observent réellement l'horizon 2, avec les mêmes valeurs et budgets bornés.
  **Rauh : 29 événements et 73 tirages concordants**, puis une loi hors du
  périmètre instrumenté : Bernoulli Float32 ≈ 0,9 côté C++, demande binomiale
  côté Julia dont les paramètres ne sont pas exposés. Le stade 2 reste incomplet.
  **Merisier : 34 événements et 38 tirages concordants**, puis premier écart
  sur `events[35].time` : **1,0101020336151123 C++ contre 1,010102010001 Julia**,
  avant l'élagage observé côté C++. L'écart vaut environ **2,36 × 10⁻⁸** en
  coordonnée de développement ; aucune tolérance ni correction du moteur ne
  le masque. La nouvelle référence C++ distingue 92 croissances et 9 élagages,
  et corrige les identifiants d'observation recyclés après suppression d'axes.
  Les [preuves et limites du stade 2](https://github.com/VEZY/AMAPSim.jl/blob/2e78149f6cd22788abcca06362828d3e2e8b4b37/dev/evidence/par3-stage2-profile-replay-2026-10-20/README.md)
  conservent les anciennes références et séparent les résultats Julia des
  attentes issues uniquement du C++. Aucun des deux stades 2 n'est validé.
  La cause est identifiée : l'horloge d'élagage native est stockée et additionnée
  en `Float32`, contre `Float64` dans Julia ; la reproduction arithmétique
  retrouve exactement les deux dates. Validation Kaimon : **3 383 assertions
  en 38,7 s** hors démarrage/chargement, avec les deux positifs historiques au
  stade 1 ; **87 contrôles hors ligne** passent en 0,75 s.
  **Arrondi natif corrigé et reprise Merisier :** l'horloge initiale, les délais,
  l'epsilon et la somme d'élagage total sont désormais arrondis en `Float32`,
  puis reconvertis dans le type de temps du modèle, avec les sentinelles natives.
  La référence C++ existante est conservée sans recapture. **101 événements,
  dont 9 élagages, et 126 tirages concordent** (122 résidences + 4 Bernoulli).
  Le prochain arrêt est une **Bernoulli axillaire à probabilité interpolée**,
  Float32 ≈ 0,3993333, encore hors instrumentation, pendant le dispatch 102 ;
  le tirage 127 n'est pas consommé. Le stade 2 reste incomplet. Les
  [preuves de cette correction](https://github.com/VEZY/AMAPSim.jl/blob/2e78149f6cd22788abcca06362828d3e2e8b4b37/dev/evidence/par3-pruning-clock-replay-2026-10-20/README.md)
  distinguent le diagnostic complet (63,3 s hors démarrage/chargement) du test
  rapide borné au premier élagage. Validation Kaimon : **3 652 assertions
  ciblées en 59,5 s**, dont régressions d'élagage total, progressif et simultané.
  Ancre progressive et précision du coefficient restent inchangées ; aucune
  parité globale des élagages n'est revendiquée.
  **Bernoulli interpolée instrumentée, nouvelle reprise Merisier :** le mode
  explicite accepte une probabilité native `Float32` finie dans `]0,1[` au même
  site **RETARDE1/LP1**, compare le paramètre réellement calculé avant chaque
  tirage et conserve les anciens modes stricts. Les 8 nouveaux appels à
  Float32 ≈ 0,3993333 et les résidences des 4 initialisations latérales
  concordent : **101 événements terminés et 142 tirages/appels** au total
  (130 résidences + 12 Bernoulli). Les 17 appels de la tentative 102 font partie
  de ce total ; ses 4 nouvelles attaches ne sont pas validées comme commises.
  L'arrêt suivant est une **loi catégorielle**, avant le tirage 143, toujours
  pendant le dispatch 102. Le stade 2 reste incomplet et aucun paramètre complet
  de cette catégorielle n'est qualifié. Les
  [preuves de l'instrumentation interpolée](https://github.com/VEZY/AMAPSim.jl/blob/2e78149f6cd22788abcca06362828d3e2e8b4b37/dev/evidence/par3-interpolated-axillary-replay-2026-10-20/README.md)
  conservent les attentes C++ indépendantes et la séparation des appels de
  l'événement interrompu. Validation Kaimon : **2 451 nouvelles assertions en
  6,2 s**, avec **3 380 assertions historiques** réussies ; le diagnostic
  complet est exécuté une fois en **65,9 s**. Les **97 contrôles hors ligne**
  passent en 1,26 s. Le montage d'un microtest isolé a été corrigé puis
  revalidé, sans modifier le moteur ni le résultat du rejeu complet.
  **Transition cumulative native instrumentée, Merisier au stade 2 atteint :**
  le site réel est le Markov différé **LP1/testDelayedRamification**. Le fichier
  transmet une ligne native `[≈0,8, 1, ≈−0,8]`, interprétée par le C++ comme
  des seuils cumulés séquentiels en `Float32` ; elle n'est pas une PMF valide.
  Le mode de validation compare la ligne réellement calculée, sa CDF et le
  porteur avant le tirage, puis traduit l'indice natif dans l'état botanique
  Julia. Aucune normalisation du vecteur natif ni résultat attendu injecté.
  La nouvelle référence indépendante et son rejeu C++ sont identiques octet
  pour octet. **123 dispatchs terminés** (114 croissances + 9 élagages),
  **229 tirages** (181 résidences + 38 Bernoulli + 10 transitions cumulatives)
  et les champs partagés des **63 créations latérales** concordent jusqu'au
  stade 2, **sans divergence**. Les 55 raccourcis catégoriels sans tirage sont
  conservés séparément, sans comparaison dédiée ; snapshots finaux et géométrie
  restent hors qualification. Les anciens modes et toutes leurs références
  sont préservés, le moteur de production est inchangé. Les
  [preuves du rejeu catégoriel](https://github.com/VEZY/AMAPSim.jl/blob/2e78149f6cd22788abcca06362828d3e2e8b4b37/dev/evidence/par3-categorical-replay-2026-10-21/README.md)
  précisent ces limites et l'acceptation bornée du stade. Validation Kaimon :
  **378 nouvelles assertions en 5,3 s**, plus **5 831 assertions historiques**
  réussies ; **109 contrôles hors ligne en 2,01 s**. Le diagnostic complet est
  exécuté une fois en **109,9 s** ; il n'est pas ajouté aux tests rapides.
  Une tape dont seul le deuxième paramètre change est rejetée par le vrai
  binaire avant U143. Aucun budget n'a été augmenté, aucune parité globale
  n'est revendiquée.
  **Rauh repris au stade 2, préformation binomiale instrumentée :** le vrai
  appel est `CycleAMAP::init`, après plafonnement : une binomiale décalée à
  **n=1, p Float32 ≈0,9, d=0**, avec une Bernoulli interne. Le mode explicite
  vérifie les paramètres réels, leurs arrondis, les âges et le contexte du
  cycle avant le tirage, puis compare l'agrégat du noyau original. Les anciens
  modes restent stricts ; les essais actifs autres que n arrondi 1 s'arrêtent
  avant tirage. La nouvelle référence C++ et son rejeu strict sont identiques
  octet pour octet. **161 dispatchs terminés** (157 croissances + 4 élagages),
  les champs partagés de **96 créations latérales** et **256 tirages/appels**
  (251 résidences + 5 préformations) concordent **sans divergence**. Le budget
  existant interrompt la résidence suivante avant U257 ; le stade 2 reste
  incomplet. Les 254 appels des dispatchs terminés sont distingués des deux
  appels de la tentative 162 : acteur planifié 16, nouveau constructeur 98
  encore incomplet. Le contexte de sa résidence suivante concorde avant arrêt.
  Les observations sans tirage (55 préformations + 36 catégorielles) restent
  conservées séparément, sans comparaison dédiée. Les
  [preuves Rauh/préformation](https://github.com/VEZY/AMAPSim.jl/blob/2e78149f6cd22788abcca06362828d3e2e8b4b37/dev/evidence/par3-rauh-stage2-law-replay-2026-10-21/README.md)
  précisent les champs et limites. Validation Kaimon : **6 645 assertions**
  ciblées en **55,6 s**, dont **436 nouvelles dans un bloc de 2,9 s** ;
  **121 contrôles hors ligne** passent. Le diagnostic borné est exécuté une
  seule fois en **172,8 s**, hors tests rapides par défaut. Un décalage modifié
  est rejeté par le vrai binaire avant U74. Aucun budget n'a été augmenté ; le
  moteur de production et les références historiques sont inchangés.
  **Rauh au-delà de U256, stade 2 atteint :** une référence indépendante
  distincte porte le plafond à **512 tirages / 512 événements**, avec **30 s**
  maximum par capture native. La même séquence `.25, .75, .125, .625` et la
  graine 1 sont conservées ; aucune loi supplémentaire n'est admise. Le record
  C++ et son rejeu strict sont identiques, et tout le préfixe brut antérieur
  au terminal U256 est préservé. Le rejeu Julia via Kaimon atteint le stade 2
  **sans écart sur les champs comparés : 219 événements** (207 croissances +
  12 élagages), les champs partagés de **161 créations latérales**, et
  **414 tirages/appels** (409 résidences + 5 préformations). L'ancienne tentative
  162 est désormais terminée : acteur 16, constructeur 98, résidence U257.
  Les modes historiques restent à 256 par défaut. Le diagnostic complet,
  hors tests rapides, coûte **173,5 s**, dont **171,3 s de compilation** rapportée
  par Julia ; ce n'est pas un benchmark de production. Les
  [preuves de continuation](https://github.com/VEZY/AMAPSim.jl/blob/2e78149f6cd22788abcca06362828d3e2e8b4b37/dev/evidence/par3-rauh-stage2-extended-replay-2026-10-21/README.md)
  précisent les plafonds et les champs non comparés. **6 746 assertions Julia**
  ciblées passent en **65,3 s**, dont **101 nouvelles dans un bloc de 9,5 s** ;
  les **128 contrôles hors ligne** passent également.
  Les 80 préformations et 100 transitions catégorielles sans tirage, les 150
  axes finaux natifs et le MTG final restent hors de cette qualification.
  **Sans tirage et état physique final, comparaison arrêtée au premier écart :**
  le nouveau flux ordonné vise les 80 préformations Cycle135 et 100 transitions
  retardées LP1 natives sans uniforme. **42 observations** (25 + 17),
  **46 dispatchs terminés** et **83 tirages** concordent avant l'entrée 43,
  axe 1 / dispatch 47 / coordonnée 1,04 : **indice GU C++ 1 contre Julia 0**
  (base zéro). Le compteur réel Julia passe bien à la GU suivante ;
  l'observateur conserve sa photographie antérieure à `_prepare_cycle!`.
  Il s'agit d'un écart de phase d'observation, sans défaut botanique établi.
  Le rejeu n'est pas prolongé au-delà ; le dispatch 47 reste non validé.
  **L'état MTG final n'est donc pas encore qualifié.** La référence physique
  C++ indépendante et son comparateur sont prêts : 150 axes, 73 GU, 73 cycles,
  87 zones et 195 tests / internœuds, sans dupliquer l'ancien raw ; toutes ses
  observations et les 414 uniformes historiques sont conservés exactement.
  Les 27 autres raccourcis Julia observés (17 LP2 + 10 LP3) sont explicitement
  non comparés ; le périmètre 180 n'est pas exhaustif de ces sites natifs.
  Les [preuves de l'arrêt](https://github.com/VEZY/AMAPSim.jl/blob/2e78149f6cd22788abcca06362828d3e2e8b4b37/dev/evidence/par3-rauh-stage2-state-replay-2026-10-21/README.md)
  distinguent la concordance acquise, les tests du comparateur et la validation
  finale encore non atteinte. **6 905 assertions ciblées** passent via Kaimon
  en **89,1 s**, dont **159 nouvelles** ; **136 contrôles hors ligne** passent.
  Le diagnostic froid coûte **186,9 s**, dont **186,5 s de compilation**, hors
  tests rapides par défaut. Les anciens résultats restent immuables.
  **Phase GU corrigée et MTG final Rauh au stade 2 qualifié sur les champs
  partagés :** l'observateur lit désormais l'indice GU réel à l'entrée
  d'`initialize_cycle`, après création de la GU, en conservant le curseur test
  antérieur et l'argument du cycle cible. Aucun changement du moteur ou des
  références. Les mêmes tirages concordent jusqu'au stade demandé :
  **219 événements, 161 créations latérales, 414 tirages et 180 décisions
  sans tirage** (80 préformations + 100 transitions LP1), sans premier écart.
  La projection finale concorde sur ses **773 enregistrements physiques** :
  150 axes, 73 GU, 73 cycles, 87 zones, 195 tests et 195 internœuds, avec leurs
  identités, rangs et attachements comparés. Les **128 raccourcis LP2/LP3**
  observés restent explicitement non comparés (53 + 75) ; géométrie et autres
  états exclus du protocole restent hors qualification.
  **6 936 assertions ciblées** passent via Kaimon en **92,8 s**, dont
  **31 assertions supplémentaires** ; le diagnostic complet reste hors tests
  rapides par défaut (**171,6 s**, dont **169,3 s de compilation**).
  Les [preuves de continuation GU et MTG](https://github.com/VEZY/AMAPSim.jl/blob/2e78149f6cd22788abcca06362828d3e2e8b4b37/dev/evidence/par3-rauh-gu-observation-fix-2026-10-21/README.md)
  conservent le rapport réel, les champs comparés, les exclusions et les audits
  des références inchangées. Les résultats précédents restent historiques.
  **LP2/LP3 sans tirage désormais comparés :** une capture C++ indépendante
  supplémentaire observe **53 raccourcis LP2 et 75 LP3**, sans changer les
  219 événements ni les 414 tirages. Les anciennes références sont préservées
  exactement ; seul un supplément de 256 lignes est ajouté. Le rejeu Julia
  avec activation explicite de cette couverture atteint le stade 2 sans
  écart sur les champs partagés : **308 décisions sans tirage** (80
  préformations + 100 LP1 + 53 LP2 + 75 LP3), **219 événements, 414 tirages
  et 773 enregistrements physiques finaux** concordent. Aucun des raccourcis
  observés dans ce périmètre ne reste non comparé ; les états omis du
  protocole et la géométrie restent hors qualification.
  Les **121 nouvelles assertions de microtests** incluent les vrais checkpoints
  natifs LP2/LP3 et passent via Kaimon en **22,5 s** ; **6 936 assertions de
  compatibilité** passent séparément en **94,4 s**, soit **7 057 assertions
  uniques**. Les **150 contrôles natifs hors ligne** passent aussi ; les 14
  nouveaux sont revérifiés après fermeture de provenance sans être comptés
  deux fois. La trajectoire complète reste hors tests rapides par défaut.
  La mesure du rejeu passe à **42,8 s**, dont **24,1 s de compilation**,
  en compilation normale sans optimisation/inlining, hors chargement initial.
  Les essais ayant dépassé leurs bornes sont archivés sans être comptés comme
  validations. Les [preuves LP2/LP3](https://github.com/VEZY/AMAPSim.jl/blob/2e78149f6cd22788abcca06362828d3e2e8b4b37/dev/evidence/par3-rauh-lp23-zero-replay-2026-10-21/README.md)
  précisent les champs, limites, contrôles et modes d'exécution.
  **Seuil technique raisonnable atteint :** Merisier termine désormais le
  stade 2 avec **123 événements, 229 tirages, 108 décisions sans tirage ciblées
  et 401 enregistrements physiques finaux** concordants. Une nouvelle capture
  C++ indépendante conserve les 53 préformations déterministes, les 55
  transitions LP1 et la clôture physique ; les références historiques restent
  identiques. Les transitions signées natives `[1,1,-1]` sont conservées dans
  leur ordre cumulatif, sans normalisation. Le même observateur final est
  revérifié sur Rauh : **219 événements, 414 tirages, 308 décisions sans tirage
  ciblées et 773 enregistrements physiques** concordent encore. Aucun écart
  ni raccourci non comparé ne reste dans ces sites déclarés.
  **Validation Kaimon : 8 740 assertions uniques** passent en quatre groupes
  bornés, dont 108 nouvelles ; les **164 contrôles d'outillage natif** passent
  également. Les deux diagnostics complets restent hors tests rapides par
  défaut et prennent respectivement **30,8 s pour Merisier** et **42,0 s pour
  Rauh**, compilation comprise et chargement initial exclu. Les audits
  indépendants des appels, observations sans tirage et états finaux retenus
  concordent sans delta temporel. Aucun changement de code de production ni
  de dépendances et aucune nouvelle suite complète ne sont revendiqués.
  Ce seuil clôt le jalon technique PAR-3 ; il ne démontre pas une parité
  globale de distributions ni tous les états/horizons. Les flags natifs
  indisponibles, les mécanismes hors sites ciblés et la géométrie restent
  exclus. La validation visuelle sur les exemples reste prévue pour plus
  tard dans PAR-4. Les [preuves de clôture et limites](https://github.com/VEZY/AMAPSim.jl/blob/2e78149f6cd22788abcca06362828d3e2e8b4b37/dev/evidence/par3-merisier-stage2-state-replay-2026-10-21/README.md)
  explicitent ce périmètre et les reçus.
  **Prochaine étape :** établir les mesures PERF-1 et les besoins UI-1 ; aucun
  nouvel ensemble ni allongement systématique des horizons n'est requis pour
  passer à cette suite.
  **Acceptation :** lois testées sur des entrées contrôlées et événements,
  états, attachements et comptes comparés sur les cas déterministes ; tout
  écart restant est localisé et décrit. Un rejeu conditionné par des tirages
  imposés établit une parité bornée des mécanismes, sans prétendre à lui seul
  démontrer l'équivalence globale des distributions de plantes.
- [ ] **PAR-4 — qualification géométrique (tranche porteurs P0 terminée ;
  surfaces partielles, correction des normales fusionnée et revalidée).** **Tranche bornée acceptée le 23 octobre :**
  cônes Rauh/Merisier au stade 2, à état architectural et entrées géométriques
  alignés. Cette campagne est clôturée ; la case globale reste ouverte pour
  les fonctionnalités et observations hors de ce périmètre.
  **Preuves :** 195/195 et 105/105 cônes appariés, aucun organe supplémentaire ou
  sans géométrie, 900 observations de longueur/diamètre dans les seuils.
  Les 414/229 tirages architecturaux et le MTG physique final concordent avec
  les références ; les RNG architecturaux complets et le RNG géométrique Julia
  sont préservés avant/après reconstruction. Les entrées géométriques effectives
  natives sont imposées pour isoler les mécanismes, sans revendiquer une identité
  globale des sous-flux RNG C++/Julia. Le dernier lot (`780595e`, rapport
  `ce87c7c`) passe **1 129 assertions via Kaimon en 264,826 s / 600 s** et ses
  figures de lignes centrales ont été régénérées et inspectées.
  **Petits écarts numériques et conventions de repère :** maxima par composante
  de **0,04419 mm pour Rauh et 0,03344 mm pour Merisier** ; maxima des composantes
  de repère de 1,410e-4 et 1,506e-4. Float32, association des produits et passage
  des repères C++ obliques aux repères orthonormaux PlantGeom expliquent les
  causes identifiées ; chaque résidu n'est pas attribué individuellement.
  Les seuils diagnostiques `atol=rtol=1e-6` restent inchangés et ne passent pas
  partout. Ces résidus sont acceptés pour cette tranche, sans les transformer
  en succès numériques ni poursuivre une identité bit à bit.
  **Extension du 21 décembre.** Les modes 1 à 9 sont intégrés au premier
  axe et aux latéraux. Les repères primaires 2, 4, 5, 7 et 8 sont vérifiés sur
  des cas obliques. Le mode 8 reçoit sa direction explicitement. Les modes
  absolus 4 et 7 gardent la convention Julia sur les axes latéraux.
  La lecture des tables DTA voisines du FPA associe les dessins aux maillages
  PlantGeom et signale les symboles non résolus.
  **Feuilles et maillages — extension du 23 octobre :** les vrais propriétaires
  `Leaf` Julia passent les contrôles de surface, normales, aire par propriétaire,
  reconstruction, abscission et RNG. Les 300 porteurs natifs restent des cônes ;
  cinq symboles sélectionnés et un fruit autonome sont maintenant observés par
  le parseur C++ original. Le backend PlantGeom reproduit leurs sommets à
  **2,4045e-8 m** au maximum, sous les mêmes entrées de placement et de taper.
  Les labels DTA (dont 40 supports `feuille`) dépendent d'un catalogue choisi ;
  le FPA Merisier associé diffère du FPA gelé du rejeu. Ce résultat n'établit
  ni une identité botanique `Leaf`, ni un import SMB/DTA automatique en production,
  ni la parité des poses ou des surfaces de toute la plante. Aucune feuille
  n'est déduite de Nature 2. Trois formes entièrement créées pour les tests
  fournissent une référence C++ redistribuable et hermétique.
  **Orientation corrigée, fusionnée et revalidée le 24 octobre :** la
  [PR PlantGeom #179](https://github.com/VEZY/PlantGeom.jl/pull/179) est fusionnée
  dans `main` au commit **`0926bd7`**. Les faces et bouchons sont orientés selon
  le sens du profil fermé et la parité des échelles ; sommets, diagonales et
  profils ouverts préservés. La campagne initiale sur `5483584` passait
  644 assertions PlantGeom et 907 assertions AMAPSim en 261,651 s / 600 s.
  La nouvelle validation via Kaimon qualifie l'arbre fusionné, qui inclut aussi
  les changements antérieurs de la base `10530b52` (transformations, terrain,
  alias numériques) : **907 assertions AMAPSim strictes et 26 assertions sur
  les six ressources natives passent**. Les 195/105 vrais porteurs sont comparés
  ouverts puis bouchés : maillages corrigés exactement identiques au candidat,
  aires préservées, normales sortantes et volumes fermés positifs ; traces
  414/229 tirages et MTG physique final identiques. Chaque reconstruction
  préserve les octets complets des RNG ; les hachages du RNG à callbacks ne
  servent pas à comparer deux processus. Le compteur de version géométrique
  est vérifié séparément (+1 par reconstruction).
  **Budget : 216,078 s / 600 s**, tous essais inclus et aucun timeout. Deux
  comparaisons supplémentaires échouaient sur la projection du rapport natif
  (champs bruts puis `bounds` absents du résumé historique) ; la projection
  corrigée reproduit toutes ses mesures exactement, sans changer les seuils.
  Compilation distinguée du temps total dans le
  [reçu après fusion](dev/parity/meshes/merged-validation.json).
  La source fusionnée reste **non publiée**, version 0.20.0. Les environnements
  externes chargent explicitement ce commit ; Project/Manifest et cache de la
  dépendance publiée restent inchangés. Un contrôle de compatibilité passe
  863 assertions avec 44 échecs connus réservés à la version et au SHA exacts
  de l'ancienne extrusion publiée ; toutes les autres sources exécutent les
  assertions strictes du dépôt, sans réécriture des tests. Publier/adopter une
  version corrigée reste à faire avant de la distribuer via le registre.
  **Surfaces natives encore partielles :** polygones observés, mais tessellation
  GPU historique non observée ; certains polygones non plans, concaves ou
  dégénérés exigent un contrat explicite de nettoyage/triangulation avant d'en
  exploiter les aires et normales. Les ressources réelles et figures restent
  externes ; outils, formes créées pour les tests et diagnostics scalaires sont
  conservés dans le [bilan maillages](dev/parity/meshes/README.md).
  **Autres compléments :** déviation non nulle du porteur de bout en bout et
  autres profils/horizons. Ces limites ne bloquent ni UI-2/UI-3 ni le cadrage
  COUP-6/COUP-1. Les feuilles composées restent EXT-1 et le réalisme texturé
  EXT-4. Aucun nouvel ensemble bruteforce n'est requis.
  **Décision de release :** l'identité numérique ou bit à bit avec le C++ n'est
  pas un objectif du package publié. Lorsque la validation de référence bornée
  sera jugée suffisante, supprimer avant release le code de production ajouté
  uniquement pour imiter ses artefacts : arrondis Float32 imposés, ordre des
  produits, perturbation verticale `main.x = 0.0001` et fallbacks historiques
  sans justification dans le modèle. Conserver les règles AMAPsim utiles et
  les contrats RNG ; utiliser une géométrie robuste et des repères orthonormaux.
  L'émulation encore utile aux comparaisons reste dans les outils de référence.
  Revalider les mécanismes, Rauh/Merisier et le rendu après nettoyage, en
  documentant les différences géométriques intentionnelles. Cette suppression
  reste à faire ; voir la [politique de release](dev/parity/KNOWN_DIFFERENCES.md#release-policy-remove-temporary-numerical-emulation).
  **Avant publication :** le nettoyage numérique ci-dessus reste à faire, puis
  revalider mécanismes, repères dégénérés, géométrie/RNG et vues Rauh/Merisier ;
  les différences géométriques intentionnelles doivent être documentées. Le bilan
  présent ne modifie pas le runtime et ne vaut pas validation de release.
  Voir le [bilan et le critère d'arrêt](dev/parity/README.md#par-4-decision-and-remaining-scope),
  les [mécanismes et limites](dev/parity/KNOWN_DIFFERENCES.md) et le
  [reçu de validation existant](dev/parity/validation.toml). Aucune suite complète
  supplémentaire n'est revendiquée par la validation ciblée après fusion.
- [x] **PAR-5 — importer des plantes historiques.** [`read_legacy_plant`](docs/src/91-legacy-boundaries.md)
  conserve les niveaux disponibles, attributs et unités des MTG aériens FORM-A
  et la géométrie des OPF 2.0 autonomes. Les identifiants et échelles reconstitués
  sont signalés. Ces archives permettent une inspection sans reprise du moteur.

La compatibilité initiale vise le moteur architectural aérien et FPA version 2.
Les anciennes versions et plugins ne deviennent prioritaires qu'avec un cas
utilisateur. Voir [les limites historiques](docs/src/91-legacy-boundaries.md).

### Optimisation et visualisation progressive

- [ ] **PERF-1 — établir les mesures actuelles (P1 ; après BASE-1, avec UI-1).**
  Mesurer petits, moyens et grands cas protégés : compilation, développement,
  cycle de vie, extraction/capture, géométrie, préparation/transfert des maillages
  et rendu. Séparer démarrage et exécution chaude ; enregistrer événements,
  nœuds, feuilles, primitives, latence et mémoire retenue.
  **Base CPU Rauh/Merisier établie (2026-10-21) :** six cas aux stades 1/2/3,
  un processus neuf par profil, compilation normale optimisée et un thread.
  Cinq répétitions chaudes avec états neufs par cas, trois pour la géométrie
  et trois pour les maillages, donnent des empreintes identiques et aucune
  compilation chaude mesurée. Au stade 2, la croissance médiane mesure
  **101,0 ms / 154,27 Mio alloués pour Rauh** et **22,4 ms / 28,85 Mio pour
  Merisier** ; la compilation dans le premier appel prend respectivement
  **129,35 s et 127,40 s**. La reconstruction géométrique coûte **82,47 ms et
  17,61 ms**, contre **0,634 ms et 0,183 ms** pour matérialiser/fusionner les
  maillages CPU. Lecture, construction, extraction, copie de buffers, mémoire
  retenue et profils CPU/allocations sont mesurés séparément. Les 34 assertions
  du harnais passent via Kaimon ; aucun changement de production ni nouveau
  passage de la suite complète n'est revendiqué. Les effectifs mesurés sont
  ceux du RNG ordinaire, distincts des tirages prescrits de PAR-3.
  Cette tranche CPU est terminée ; grands cas feuillés représentatifs,
  transfert GPU, rendu et réactivité dans la durée restent à mesurer avec
  UI-1/PERF-3. La case globale reste ouverte pour ce périmètre. Voir les
  [mesures, répétitions et limites](https://github.com/VEZY/AMAPSim.jl/blob/2e78149f6cd22788abcca06362828d3e2e8b4b37/dev/evidence/perf1-2026-10-21/README.md).
  **Acceptation :** répétitions comparables et rapport complet ; budgets définis
  ensuite, sans transformer le benchmark de contrôle CI en seuil temps réel.
- [ ] **PERF-2 — optimiser les coûts mesurés (P1/P2 ; après PERF-1).**
  **Moteur Julia natif : cible comparative atteinte sur les quatre cas originaux
  Rauh/Merisier (28 octobre 2026).** Les arènes typées, liens par indices,
  paramètres compilés et tas binaire sortent MTG/PSE de la boucle de croissance.
  Initialisation complète + croissance + géométrie analytique : ratios CPU
  Julia/C++ de **0,561× sur Rauh 8, 0,224× sur Rauh 14, 1,159× sur Merisier 6
  et 0,452× sur Merisier 20**. Sept simulations fraîches à chaud côté Julia,
  sept processus C++ frais ; compilation séparée et nulle dans les mesures
  acceptées. Jusqu'à 28 333 axes et 56 951 organes ; tous les champs d'axes,
  organes, dimensions, positions et trois vecteurs bruts des repères contrôlés,
  sans ajustement ni élargissement des tolérances. **7 780 assertions Kaimon
  passent**, avec un benchmark de dépôt réexécutable et validé. Les FPA d'espèce
  sont inchangés, en distinguant l'ancien Merisier mécaniste modifié.
  La limite d'âge physiologique est convertie en entier comme dans le C++ ;
  la précision Float32 et les primitives géométriques source sont qualifiées
  indépendamment. Voir le [noyau expérimental](dev/native/README.md) et les
  [mesures et preuves originales](dev/evidence/native-originals-2026-10-28/README.md).
  **Frontière native PSE pilotée par les modèles (28 octobre 2026) :**
  prototype expérimental de projection sélective : seuls les symboles ciblés
  par des applications déclarées créent des Objects PSE, y compris après
  croissance. Correspondance explicite des échelles et rôles LP ; publication
  des propriétés natives demandées, sans aire foliaire inventée. Un état privé
  par plante conserve le noyau hors de la boucle générique par événement.
  **1 653 assertions d'adaptateur et 1 276 assertions PSE passent via Kaimon**,
  ainsi que les 18 721 valeurs finales et les états/RNG aux quatre frontières
  de chacun des cas Rauh 8 et Merisier 6. À cadence géométrique identique,
  l'enveloppe vide prend 0,205 s contre 0,203 s en direct sur Rauh ; exposer
  tous les 16 387 produits avec un modèle Length reste plus coûteux : 1,763 s.
  Une intersection quadratique dans PSE est corrigée dans la
  [PR #241 ouverte](https://github.com/VirtualPlantLab/PlantSimEngine.jl/pull/241),
  ramenant ce cas dense de 5,228 à 1,763 s et de 10,906 à 0,881 Go alloués.
  Le surcoût dense reste à réduire ; ne pas l'assimiler à celui de l'enveloppe.
  Voir le [contrat d'intégration](dev/native/PSE.md) et les
  [mesures et validations](dev/evidence/native-pse-boundary-2026-10-28/README.md).
  **Transaction carbone native par organe (29 octobre 2026) :**
  préparation apicale échantillonnée une seule fois, refus local avec conservation
  de l'événement, poursuite des autres axes/élagages puis réalisation et débit
  unique après financement. Le pont PSE réutilise les intentions publiques,
  modèles de demande/allocation et clés complètes de plante ; aucun Object
  foliaire n'est créé pour la seule allocation. **13 915 assertions passent**
  via Kaimon, plus 20 comparaisons de préfixes avec le code figé antérieur et
  402 assertions sur la correction CI de PSE. L'exemple littéral produit
  80 organes pour 0,664 gC, après deux refus, avec bilan conservé et aucun
  organe restant en attente. Architecture, file, traces et RNG sont identiques
  au cas natif en carbone abondant. Les reprises gardent le temps virtuel
  initial ; l'expansion nominale et la mortalité de famine restent distinctes.
  Sur quatre frontières géométriques, Rauh 8 prend 0,155 s sans contrôle et
  0,212 s avec une politique native acceptante, contre 0,201 s avant refactor.
  Le chemin pédagogique PSE complet reste plus coûteux : 7,535 ms contre
  0,441 ms sur Merisier 1,5 et 2,784 ms contre 0,185 ms sur branch46.
  Ne pas confondre ces appels/historiques par organe avec la politique native.
  Voir le [contrat carbone et exemple](dev/native/CARBON.md) et les
  [preuves et mesures](dev/evidence/native-carbon-2026-10-29/README.md).
  La PR PSE #241 reçoit la déclaration Random manquante du projet de tests
  (592307c5) ; le moteur public et le visualiseur restent sur le chemin existant.
  **Politique carbone typée préparée par PSE (29 octobre 2026) :**
  `FixedCarbonPolicy` prépare une trame par plante/pas PSE ; les devis et débits
  par organe sont réalisés directement dans le noyau. Seuls les devis en attente
  restent en cache, sans appels PSE ni copies d'historiques à chaque organe.
  **15 218 assertions ciblées passent** via Kaimon : mêmes états natifs, RNG,
  reports et bilans que la référence ; Float32/64, deux banques indépendantes,
  élagage et exposition des seuls organes demandés par des modèles.
  Le même exemple produit 80 organes pour 0,664 gC, après deux refus.
  Sur Merisier 1,5, la voie PSE passe de 7,574 à 0,654 ms CPU ; sur branch46,
  de 2,843 à 0,302 ms. Ces gains retirent aussi la rétention des historiques
  pédagogiques ; les bilans scalaires et décisions botaniques sont conservés.
  Sur Rauh 8 (31 569 organes, quatre frontières géométriques), le couplage prend
  0,2205 s contre 0,2213 s pour la même banque sans pilotage PSE : pas de
  surcoût PSE visible à cette résolution. La croissance sans contrôle prend
  0,1579 s et ne réalise pas le même travail de préparation/allocation.
  Initialisation, préparation PSE et compilation sont mesurées séparément ;
  aucun gain de latence froide complète ni de maillage/lumière n'est revendiqué.
  Les masses/coûts sont fixes et fournis explicitement ; l'offre gC cumulative
  vient encore de l'environnement. Aucun package MTG/PSE n'est modifié ici.
  Voir le [guide exécutable](dev/native/FAST_CARBON.md) et les
  [mesures comparées](dev/evidence/native-carbon-policy-2026-10-29/README.md).
  **Deux modes architecture / structure–fonction (29 octobre 2026) :**
  `mode=:reference` garde le moteur natif et son entrée historique ;
  `mode=:coupled` utilise des modèles PSE pour les vitesses de développement,
  la demande, l'allocation et les dimensions réalisées. Les contrôles locaux
  par axe remplacent le défaut de la plante sans effacer le retard acquis.
  Un temps physique commun ordonne les événements ; les nouveaux axes suivent
  le défaut jusqu'à leur contrôle suivant. Les dimensions potentielles restent
  séparées des dimensions réalisées et de la masse déjà construite.
  Les modèles peuvent travailler en lots par plante ou sur les organes exposés :
  publication du potentiel avant demande, collecteur des demandes, allocation,
  expansion puis publication des dimensions réalisées. Deux lois d'expansion
  PSE distinctes réutilisent la même transaction carbone. Les coupes naturelles
  et les commandes de gestion invalident les événements et enregistrent la
  biomasse retirée sans remboursement du carbone dépensé.
  **20 887 assertions ciblées passent** via Kaimon, dont 15 218 régressions
  antérieures, 138 sur les horloges et 2 252 sur la demande par organe.
  La tolérance locale est corrigée en unités physiques (1b148c3), avec 21 cas
  extrêmes ; le répartiteur de référence garde sa convention historique.
  Sur quatre frontières géométriques, les médianes CPU référence / PSE sans
  stress / PSE demande-allocation-expansion sont 13,29 / 13,04 / 15,27 ms
  pour Merisier 6 et 161,37 / 158,81 / 174,85 ms pour Rauh 8. Les horloges
  différenciées sont aussi mesurées avec les mêmes contrôles directs/PSE :
  14,87 / 15,01 ms et 164,19 / 156,84 ms, sans surcoût matériel détectable
  de l'enveloppe. Ces petites différences ne prouvent pas une accélération.
  Les 36 observations chaudes sur 48 n'ont aucune compilation ; parsing,
  initialisation et préparation PSE sont séparés. Le mode référence conserve
  l'état complet ; le mode structure–fonction conserve architecture/RNG à
  horloges égales et applique sa propre loi aux dimensions réalisées.
  Guide : [deux usages et exemple exécutable](dev/native/MODES.md) ;
  [preuves et mesures](dev/evidence/native-coupled-modes-2026-10-29/README.md).
  Ce prototype contrôle l'état apical des axes existants, pas chaque bourgeon
  axillaire dormant. Le premier GU conserve sa contrainte initialisée ; il ne
  se resynchronise pas continuellement avec son porteur après un changement
  de vitesse. Une durée de vie tissulaire indépendante, la maintenance et les
  coupes partielles restent des extensions explicites. Le paquet et le
  visualiseur existants ne changent pas encore de moteur par défaut.
  **Lumière et assimilation sur le noyau natif (29 octobre 2026) :**
  une composition PSE optionnelle calcule ArchimedLight sur la géométrie
  réalisée en début de pas, puis FvCB/Medlyn sur les seules Leaves déclarées,
  l'échange carbone signé, la demande, l'allocation et l'expansion. Les tiges
  font de l'ombre sans devenir des objets PSE si aucun modèle ne les sélectionne.
  Les feuilles nouvelles contribuent au pas suivant. La température et les
  conditions de surface sont imposées par l'air ; le bilan énergétique Monteith
  et la calibration ne sont pas revendiqués. Les unités, le limbe en losange
  et la demande de masse par tronc de cône sont des hypothèses explicites.
  Le bilan conserve séparément construction et pertes nettes : réserve initiale
  + gains nets positifs = réserve + construction + pertes nettes payées.
  Les pertes sont payées avant la construction, sans dette implicite.
  **7 848 assertions ciblées passent via Kaimon**, dont 5 744 sur les horloges,
  la croissance et le bilan natifs, et 2 098 sur les vrais backends lumineux
  et physiologiques, et six sur la documentation : Rauh/Merisier abondant/limité,
  obscurité, propriétaires de deux
  plantes aux IDs bruts recouvrants, suppression naturelle, coupes et libération
  du cache quand la scène devient vide. Le rejeu d'un intervalle interrompu avant
  l'avancée native est refusé ; aucune transaction globale PSE n'est promise.
  Guide et exemple : [lumière et carbone natifs](dev/native/PHYSIOLOGY.md) ;
  [preuves et mesures](dev/evidence/native-physiology-2026-10-29/README.md).
  Les dépendances qualifiées sont identifiées par révision et hash. Le visualiseur
  couplé utilise désormais ce noyau ; le runtime public, le visualiseur progressif
  autonome et l'éditeur de paramètres gardent leur moteur existant.
  **Suite prioritaire : réduire le coût de démarrage, puis ajouter des modèles
  de stress et de bilan énergétique explicites.** Les autres exemples publics
  conservent leur chemin existant. Matérialiser
  les vues et transférer les organes/statuts aux points d'échange, sans remettre
  le coût générique dans chaque événement de croissance ; mesurer le parcours
  complet. La qualification de parité C++ porte sur croissance puis géométrie finale,
  sans maillages triangulés, lumière ou physiologie, et ne promet pas tous les
  mécanismes historiques ni les checkpoints RNG internes C++ après géométrie.
  Les explorations antérieures ci-dessous portaient notamment sur
  la reconstruction des seuls organes modifiés, les mises à jour groupées du
  cycle de vie, la réutilisation des maillages, les sorties demandées et les
  caches bornés. Une copie intégrale du registre de ramification par événement
  a été localisée pendant PAR-3 et remplacée par la préparation des seules clés
  consultées. Pour une mise à jour chaude d'un site, les allocations mesurées
  passent de 2 732 896 à 592 octets sur un registre de 10 000 sites ; ce chiffre
  concerne cette opération, pas le run complet. Les autres pistes restent à
  mesurer. Une seconde prise de profil montre du travail dans la mise à jour
  des dimensions des phytomères ; elle ne donne pas encore sa part du coût total.
  Un échantillon de la validation compilée montre aussi de l'optimisation LLVM :
  isoler la latence de compilation initiale du coût du modèle déjà compilé,
  sans déduire leur part dans le temps total de cette seule observation.
  Tester séparément les types de callbacks et l'arité des tuples d'organes
  ajoutés : ils pourraient déclencher de nouvelles spécialisations pendant
  la croissance. Le [diagnostic et les pistes](dev/evidence/par3-2026-10-19/full-validation-runtime.json)
  restent exploratoires.
  **Priorités issues de PERF-1 :** amortir puis réduire la compilation
  initiale ; prototyper les copies ciblées du bourgeon et limiter les valeurs
  temporaires/parcours répétés d'axes pendant la croissance ; reconstruire la
  géométrie des organes modifiés à une cadence indépendante de l'affichage.
  Les profils montrent aussi le chemin d'enregistrement des organes PSE ; une
  éventuelle mise à jour groupée devra préserver son cycle de vie. Les copies
  de buffers CPU et l'extraction publique sont secondaires dans ces six cas.
  Les autres copies ciblées et la géométrie incrémentale restent à
  mesurer ; leur acceptation exige le même état botanique, RNG, outputs et
  maillages, puis un benchmark du parcours complet. Les critères et coûts sont
  dans le [rapport PERF-1](https://github.com/VEZY/AMAPSim.jl/blob/2e78149f6cd22788abcca06362828d3e2e8b4b37/dev/evidence/perf1-2026-10-21/README.md).
  **Première réduction de compilation mesurée (2026-10-21) :** l'initialiseur
  de statuts conservé par PlantSimEngine a désormais un type stable, indépendant
  des types concrets des paramètres et callbacks. Leur résolution, la factory
  RNG et l'ordre d'initialisation restent ceux du même initialiseur. Dans un
  processus neuf par profil et révision, la compilation du premier appel public
  `generate_plant` au stade 2 passe de **160,46 à 130,69 s pour Rauh (-18,6 %)**
  et de **138,07 à 113,93 s pour Merisier (-17,5 %)**. Cette mesure inclut
  lecture FPA, construction et croissance ; elle diffère du seul avancement
  chronométré dans PERF-1. Le chargement des paquets est mesuré séparément,
  avec caches installés présents. Les états retenus, états RNG complets,
  outputs, géométries et maillages concordent aux stades 1/2/3, y compris les
  six répétitions neuves de chaque stade mesuré. Les temps chauds et leurs
  plages sont conservés ; une seule mesure froide par profil/révision ne donne
  pas d'intervalle de confiance ni de budget temps réel. Les 128 assertions
  ciblées d'initialisation/propriété des états, les 19 contrôles du harnais et
  les deux rejeux C++/Julia bornés passent via Kaimon sans divergence. Le premier
  essai global de ce lot s'était arrêté dans son budget de 600 s, en compilation
  LLVM depuis un test microplante ; ce point d'arrêt ne mesure pas le coût du
  seul test. Voir le [rapport historique avant/après](https://github.com/VEZY/AMAPSim.jl/blob/2e78149f6cd22788abcca06362828d3e2e8b4b37/dev/evidence/perf2-compilation-2026-10-21/README.md).
  **Réutilisation entre RNG de rejeu (2026-10-21) :** les statuts Plant initiaux
  recevant une `rng_factory` partagent désormais le type de leur cellule RNG,
  tout en conservant les objets et méthodes RNG réellement fournis. Le chemin
  sans factory est inchangé. Sur trois adaptateurs microplante de types distincts,
  une paire avant/après en compilation normale `-O0 --inline=no` donne
  **17,444 à 15,490 s de compilation cumulée (-11,2 %)** ; les deux adaptateurs
  supplémentaires passent de **4,222 à 2,717 s (-35,6 %)**. Les types de statut
  conservés passent de trois à un. Ce protocole mesure la réutilisation entre
  types dans un processus, sans démontrer un gain général du premier appel
  ni des performances ordinaires `-O2`. États publics et RNG complets sont
  identiques. Les 1 751 assertions ciblées, les 25 contrôles d'intégrité et les
  rejeux complets bornés Rauh/Merisier au stade 2 passent via Kaimon, avec MTG
  finaux identiques et aucun premier écart. La suite Julia globale passe
  **19 981/19 981 assertions**, sans échec ni erreur, en **703,11 s**, sous le
  plafond de 900 s, en compilation normale `-O0 --inline=no` avec sources
  figées. Le premier parcours complet (724,67 s) avait révélé
  31 attentes café antérieures à la correction des naissances Nature 2 et un
  inventaire englobant à tort des corpus indépendants. Le code précédent
  reproduit les valeurs café ; seuls les tests et le périmètre du registre ont
  été réconciliés, sans modifier les modèles, tirages, tolérances ou fixtures.
  Voir le [rapport microplante, preuves et limites](https://github.com/VEZY/AMAPSim.jl/blob/2e78149f6cd22788abcca06362828d3e2e8b4b37/dev/evidence/perf2-microplant-2026-10-21/README.md).
  **Copies ciblées des bourgeons (2026-10-21) :** la préparation d'un événement
  apical copie les sept vecteurs mutables de l'état, conserve leur alias éventuel
  et réutilise les enregistrements immuables. Les horloges non `isbits` gardent
  le `deepcopy` complet ; la copie du RNG et l'ordre de validation restent
  inchangés. En compilation normale `-O2`, sur trois répétitions chaudes avec
  états neufs par cas et une paire de processus par profil/révision, la médiane
  de la seule croissance `advance_to!` passe de **92,05 à 71,44 ms pour Rauh2**,
  **460,64 à 385,45 ms pour Rauh3**, **18,06 à 13,63 ms pour Merisier2** et
  **76,45 à 57,55 ms pour Merisier3**, soit **16,3 à 24,7 % de baisse observée**.
  Les plages individuelles, temps du premier appel et compteurs de compilation
  sont conservés séparément. Les octets alloués par cette croissance ne baissent
  que de 0,28 à 0,35 % ; le gain isolé des copies ne s'applique pas à tout le
  moteur. Les états/RNG/sorties des 64 plantes chronométrées et les champs
  complets de bourgeons de huit diagnostics frais concordent avant/après,
  modulo le renommage canonique des identifiants. Les 3 993 assertions ciblées,
  dont 387 nouvelles, et les rejeux C++/Julia bornés Rauh/Merisier au stade 2
  passent via Kaimon. La suite Julia globale passe **20 368/20 368 assertions**,
  sans échec ni erreur, en **748,75 s**, sous le plafond de 900 s, en compilation
  normale `-O0 --inline=no` avec sources figées. Les fixtures, FPA et précédentes
  preuves sont préservés. Voir le
  [rapport copies de bourgeons](https://github.com/VEZY/AMAPSim.jl/blob/2e78149f6cd22788abcca06362828d3e2e8b4b37/dev/evidence/perf2-bud-copy-2026-10-21/README.md).
  **Parcours locaux de croissance (2026-10-21/22) :** les profils CPU chauds
  montrent des parcours répétés d'axes pendant la mise à jour des dimensions,
  la phyllotaxie et la recherche des voisins physiques. Ces recherches coupent
  désormais les sous-arbres des autres axes ; la recherche d'un voisin s'arrête
  au premier résultat, en conservant l'ordre de parcours et les références aux
  nœuds. Aucun index persistant ni nouvelle règle RNG n'est introduit. Sur une
  paire de processus neufs par profil/révision, cinq répétitions chaudes avec
  états neufs en `-O2` donnent **70,856 → 68,332 ms pour Rauh2 (-3,6 %)**,
  **460,085 → 302,445 ms pour Rauh3 (-34,3 %)** et **72,383 → 53,510 ms pour
  Merisier3 (-26,1 %)**. Merisier2 passe initialement de **13,972 à 16,156 ms
  (+15,6 %)** ; une paire supplémentaire de onze répétitions donne
  **15,305 → 15,389 ms (+0,55 %)**, donc une croissance pratiquement stable,
  sans gain confirmé pour ce cas ni cause établie de l'écart entre les paires.
  Les deux distributions sont conservées séparément. Les octets alloués par
  la croissance diminuent de 1,17 à 3,47 %, les allocations de 4,71 à 11,96 %.
  États sélectionnés, RNG complets, sorties et projections complètes des
  bourgeons concordent ; les audits indépendants passent 652 et 246 contrôles.
  Les **2 811 assertions ciblées**, dont 40 nouvelles, et les rejeux C++/Julia
  bornés Rauh/Merisier au stade 2 passent via Kaimon jusqu'aux MTG partagés
  finaux, sans premier écart. La suite globale passe
  **20 408/20 408 assertions**, sans échec ni erreur, en **736,82 s** sous le
  plafond de 900 s, avec sources figées en compilation normale `-O0 --inline=no`.
  Le processus Rauh avant optimisation a atteint
  son plafond de 360 s pendant le profilage final, après les mesures et
  diagnostics complets ; son arbre CPU partiel et le profil d'allocations absent
  ne sont pas présentés comme validés. Les mesures individuelles, le périmètre
  RNG, les preuves et limites sont dans le
  [rapport des parcours locaux](https://github.com/VEZY/AMAPSim.jl/blob/2e78149f6cd22788abcca06362828d3e2e8b4b37/dev/evidence/perf2-growth-hotspot-2026-10-21/README.md).
  **Audit des dimensions et cache rejeté (2026-10-28) :** les axes déterministes
  de 32/64/256 entre-nœuds subissent respectivement 528/2 080/32 896 évaluations
  de dimensions, soit un parcours quadratique. Un cache de huit paramètres
  numériques, limité à une mise à jour et un bloc d'âge, augmente les octets
  alloués de **5,24 % pour Merisier6** et **2,56 % pour Rauh8**, sans gain global
  utile sur ces axes. Il n'est pas intégré. Les dimensions finales ne peuvent
  généralement pas être réutilisées : diamètre et index depuis la fin évoluent
  encore. États finaux, continuations et RNG comparés concordent ; tests ciblés
  et audit candidat par événement restent non validés, le prototype étant rejeté.
  Ce refus mène au lot d'écritures MTG ci-dessous. Voir le
  [diagnostic et les mesures](https://github.com/VEZY/AMAPSim.jl/blob/2e78149f6cd22788abcca06362828d3e2e8b4b37/dev/evidence/axis-dimension-cache-2026-10-28/README.md).
  **Écritures MTG groupées (2026-10-28) :** 18 lignes de méthodes MTG résolvent
  une fois par `NamedTuple` le stockage, le bucket et la ligne ; neuf lignes
  PlantGeom utilisent l'API publique `append!` avec les mêmes écritures ordonnées.
  Les [PR MTG #113](https://github.com/VEZY/MultiScaleTreeGraph.jl/pull/113) et
  [PlantGeom #181](https://github.com/VEZY/PlantGeom.jl/pull/181) sont poussées et
  ouvertes pour revue ; les dépendances ordinaires AMAPSim ne les intègrent pas
  encore. Sur six microcas, CPU observé -46 à -87 % ; sur Merisier6/Rauh8 complets,
  octets alloués -5,19 %/-2,68 %, CPU médian -4,2 à -7,7 %/-2,4 à -6,1 % selon
  les références d'ouverture et de clôture. Les plages Rauh se recouvrent sous
  charge concurrente : ce sont des gains modestes, sans preuve d'un facteur ×100.
  Les 6 157 assertions MTG et 58 PlantGeom passent ; 24 croissances et six
  continuations conservent états, registre, événements et RNG exactement.
  Plafond Kaimon respecté : 1 103,30/1 200 s ; cinq enfants possédés arrêtés.
  Le parcours quadratique des dimensions reste ouvert. Voir le
  [bilan reproductible](https://github.com/VEZY/AMAPSim.jl/blob/2e78149f6cd22788abcca06362828d3e2e8b4b37/dev/evidence/mtg-bulk-writes-2026-10-28/README.md).
  **Statuts structurels PSE — prototype refusé (2026-10-28) :** des lignes
  typées indépendantes réduisent le coût du constructeur, mais le parcours
  complet avec accès public à tous les statuts finaux ne gagne pas les 20 %
  requis. CPU Merisier6 : 0,288 → 0,341 → 0,279 s ; Rauh8 :
  5,628 → 5,831 → 5,259 s (référence, candidat, référence de clôture).
  Les allocations complètes changent de +1,36 %/-0,35 % ; les accès finaux
  allouent davantage. Les 117 assertions ciblées, 24 croissances et six
  continuations concordent ; types, ordre et valeurs des statuts non-Plant sont
  aussi comparés à la référence. Plafond Kaimon respecté : 917,29/1 800 s,
  sept enfants possédés arrêtés. Code/tests/activation expérimentaux et branche
  locale non publiée supprimés ; aucune PR ni modification de production
  conservée. Ce résultat refuse cette implémentation compatible avec `Status`,
  sans démontrer qu'un autre stockage natif par lignes serait inutile. Voir le
  [bilan et les mesures](https://github.com/VEZY/AMAPSim.jl/blob/2e78149f6cd22788abcca06362828d3e2e8b4b37/dev/evidence/structural-status-2026-10-28/README.md).
  **Diagnostic du parcours courant (2026-10-28) :** contrôles complets et
  continuations Rauh8/Merisier6 concordants, avec statuts finaux publics inclus
  dans les chronos. Création/cycle de vie : 34,8 %/41,1 % des échantillons CPU
  sélectionnés Merisier/Rauh ; ce ne sont pas des durées exactes par paquet.
  Le rejeu courant confirme un coût substantiel des mutations PSE au-delà des
  écritures MTG, sans constituer une simulation équivalente. Le prototype de
  dimensions différées conserve les résultats, le RNG et les statuts Merisier,
  mais réduit les allocations de 8,56 % en ralentissant le parcours complet :
  refusé et supprimé ; Rauh candidat non lancé après ce seuil manqué.
  Prochaine hypothèse : coût de l'enregistrement des objets, chemins topologiques
  et instantanés de cycle de vie, avec observations/couplages préservés et PR
  séparée si une modification de dépendance est retenue. Plafond Kaimon respecté :
  739,91/1 800 s, trois enfants arrêtés. Aucun nouveau code de production retenu.
  Voir le [bilan courant](https://github.com/VEZY/AMAPSim.jl/blob/2e78149f6cd22788abcca06362828d3e2e8b4b37/dev/evidence/current-cost-breakdown-2026-10-28/README.md).
  **Préfixes d'ascendance et instantanés PSE — prototype refusé (2026-10-28) :**
  chemins immuables partagés et projections publiques différées validés par
  2 211 assertions, 24 croissances et six continuations : états, RNG, ordre et
  statuts finaux concordants. Allocations complètes -3,32 %/-5,30 % sur
  Merisier6/Rauh8 ; CPU +7,87 %/+0,41 % face aux références de clôture,
  avec dérive des références sous charge. Le seuil déclaré n'est pas atteint.
  Les microcas profonds non inspectés gagnent, mais la projection publique
  forcée augmente les coûts : 80 observations et 40 paires de hachages publics
  concordantes. Code/tests/worktree et branche non publiée supprimés ; aucun
  nouveau code de production ni PR retenu. Budget Kaimon : 1 125,85/1 800 s,
  quatre enfants arrêtés, tentative de harnais invalidée incluse dans le budget.
  Ne pas poursuivre ce stockage pour un gain marginal ; choisir un changement
  plus important d'enregistrement ou d'accès aux données sur les mesures actuelles.
  Voir le [bilan](https://github.com/VEZY/AMAPSim.jl/blob/2e78149f6cd22788abcca06362828d3e2e8b4b37/dev/evidence/compact-lifecycle-paths-2026-10-28/README.md).
  **Acceptation :** amélioration du parcours complet avec comportement botanique,
  ordre des événements, tirages RNG, identités et outputs inchangés.
- [ ] **PERF-3 — vérifier la réactivité dans la durée (P1 ; avec UI-3/COUP-3).**
  Mesurer navigation, publication de frames, annulation et mémoire sur des runs
  répétés. Découpler fréquence d'affichage et cadence biologique.
  **Acceptation :** budgets mesurés respectés aux tailles annoncées, caches bornés
  et absence de croissance mémoire inexpliquée.
  **Premier pilote interactif (2026-10-22) :** l'exemple optionnel
  [Rauh/Merisier](examples/interactive_growth/README.md) sépare croissance,
  copie du MTG, reconstruction, assemblage/copie du maillage, publication des
  contrôles et rendu GL synchronisé avec relecture du framebuffer. En `-O2`,
  trois trajectoires neuves chaudes `0:0.25:3` donnent des sommes médianes de
  pipelines de **3,237 s pour Rauh** et **0,858 s pour Merisier**, dont
  **2,588 s et 0,632 s de reconstruction** ; les colonnes se recouvrent et ne
  s'additionnent pas. Les 104 frames incluent 78 observations chaudes ; leurs
  702 métriques chronométrées gardent des compteurs de compilation nuls.
  Le driver et les contrôles UI terminent en **320,119 s**, sous le plafond
  de 600 s. Les 149 assertions du contrôleur et 27 contrôles UI passent via
  Kaimon, avec quatre captures et au plus 13 métriques retenues sur les 64
  autorisées. La relecture inclut un rendu et son transfert CPU ; elle ne mesure
  ni le seul GPU ni la latence d'une action à l'écran. Géométrie incrémentale,
  budgets de latence, stabilité RAM/VRAM dans la durée et comparaison WGLMakie
  restent ouverts. Voir les
  [mesures, plages et limites](https://github.com/VEZY/AMAPSim.jl/blob/2e78149f6cd22788abcca06362828d3e2e8b4b37/dev/evidence/perf3-2026-10-22/README.md).
  **Reconstruction optimisée (2026-10-22) :** une rotation Euler nulle dans la
  seule vue temporaire évite le chemin d'exception de PlantGeom 0.20 pour les
  rotations absentes. Les alias Euler existants et prototypes personnalisés
  conservent le chemin ordinaire. Sur 26 états figés `0:0.25:3`, 104 paires
  référence/optimisation concordent exactement (géométrie non arrondie,
  attributs, propriétaires, RNG complet). Les médianes chaudes de reconstruction
  passent de **80,00 à 11,37 ms sur Rauh** et de **16,31 à 2,80 ms sur Merisier**,
  avec environ **0,7 % d'octets alloués en plus**. Les 2 695 assertions ciblées
  et 149 contrôles du visualiseur passent via Kaimon ; comparaison finale en
  278,002 s sous un plafond de 420 s. Aucun nouveau temps de rendu ni budget
  de latence complète n'est déduit de ces mesures géométriques. Les contrôles
  dans la durée et la comparaison WGLMakie restent ouverts. Voir le
  [rapport avant/après](https://github.com/VEZY/AMAPSim.jl/blob/2e78149f6cd22788abcca06362828d3e2e8b4b37/dev/evidence/perf3-geometry-2026-10-22/README.md).
  **Correction amont et migration (2026-10-22) :**
  [PlantGeom PR #177](https://github.com/VEZY/PlantGeom.jl/pull/177) traite à la
  source les dérivées `UniformScaling` sans exception. Sur les mêmes 26 états,
  104 paires par version et 1 456 comparaisons entre versions concordent
  exactement, RNG complet inclus. Sans adaptation AMAP, les médianes passent
  de **72,567 à 10,285 ms pour Rauh** et de **15,962 à 2,266 ms pour Merisier**.
  Ce résultat retrouve le gain de l'adaptation déjà poussée ; il ne constitue
  pas un gain supplémentaire de ce facteur sur l'AMAP optimisé actuel.
  Les 312 mesures chaudes ont des compteurs de compilation/recompilation nuls.
  Les 1 285 assertions de la suite PlantGeom, 2 879 assertions AMAP par version,
  179 contrôles VPalm plus 23 contrôles de flexion par version passent via Kaimon.
  Les petites géométries VPalm statiques et dynamiques 2→3→4 sont identiques.
  La documentation complète atteint son plafond de 600 s ; seule la nouvelle
  section de migration est compilée séparément avec succès en 5,070 s.
  Le contrat numérique devient explicite : ignorer absent/`nothing`/`missing`,
  la première valeur fournie dans l'ordre du mapping doit être numérique, sinon
  erreur. Après une valeur valide, les alias suivants ne sont pas inspectés.
  Aucun mode historique. AMAP garde sa dépendance
  publiée et son adaptation jusqu'à revue/release amont, puis les migrera dans
  un lot ciblé. Fusion, version et release restent à la main de l'utilisateur.
  Voir les [preuves et limites](https://github.com/VEZY/AMAPSim.jl/blob/2e78149f6cd22788abcca06362828d3e2e8b4b37/dev/evidence/perf3-upstream-2026-10-22/README.md).
  **Parcours axial livré (2026-10-22) :** le sélecteur géométrique réutilise
  le helper privé d'appartenance à l'axe, avec sélection mixte Internode/Leaf.
  Il garde les feuilles `+`, les niveaux comprimés et les erreurs existantes,
  en arrêtant les sous-arbres aux axes imbriqués. Aucun nouveau helper public
  MTG ni cache. Les 104 paires concordent exactement, RNG complet inclus ;
  3 093 assertions ciblées et 149 contrôles du visualiseur passent via Kaimon.
  Les octets alloués baissent dans chaque paire chaude non nulle : réductions
  appariées médianes **1,924 % Rauh / 1,493 % Merisier**. Les temps restent
  modestes et bruités : médianes groupées **10,500→10,872 ms** et
  **2,671→2,654 ms** ; aucun gain uniforme annoncé. Voir les
  [mesures et preuves](https://github.com/VEZY/AMAPSim.jl/blob/2e78149f6cd22788abcca06362828d3e2e8b4b37/dev/evidence/perf3-axial-2026-10-22/README.md).
  **Réutilisation locale évaluée :** 216 comparaisons exactes sur des tubes
  sous trois poses. Malgré de nombreux doublons, la clé conservatrice coûte
  plus que le gain brut de maillage, avant recherche/éviction. Ce prototype
  ne justifie pas un cache de production sur ces petits tubes ; clés moins
  coûteuses et géométries plus grandes restent à étudier.
  **Construction de la vue livrée (2026-10-22) :** chaque organe prépare ses
  attributs dans un conteneur colonnaire neuf et détaché, directement rattaché au
  nœud ; la seconde copie du dictionnaire et son pré-parcours sont supprimés.
  Les IDs utilisent la racine connue de la vue. Attributs arbitraires, identité
  des valeurs mutables, absences et suppressions avant rattachement sont conservés.
  Les 104 paires concordent exactement, RNG complet inclus ; 3 138 assertions
  ciblées et 149 contrôles du visualiseur passent via Kaimon. Audit indépendant :
  2 884 contrôles. Les 156 mesures chaudes ont des compteurs de compilation nuls.
  Médianes groupées **10,341→10,003 ms Rauh / 2,703→2,479 ms Merisier** ;
  les octets baissent dans chaque paire chaude non nulle, avec une réduction
  appariée médiane de **4,645 % / 3,436 %**. Le nombre d'allocations augmente légèrement
  (**+0,329 % / +0,356 %** en médiane appariée), et certaines paires sont plus
  lentes : aucun gain uniforme ni de compilation annoncé. L'ordre interne des
  colonnes de la vue peut changer ; les sorties géométriques complètes, les
  alias et les tests de prototypes existants concordent. Comparaison complète
  en **252,217 s**, sous un plafond de 420 s. Voir les
  [mesures et limites](https://github.com/VEZY/AMAPSim.jl/blob/2e78149f6cd22788abcca06362828d3e2e8b4b37/dev/evidence/perf3-view-2026-10-22/README.md).
  **Pipeline complet tenté, non qualifié (2026-10-22) :** la fermeture de
  l'écran OpenGL possédé est corrigée : GLMakie conservait l'écran fermé dans
  son registre jusqu'à destruction explicite. Deux essais interrompus passent
  les gardes de fermeture en mode manuel ; les vrais contrôles du worker restent
  à exercer. Les premières comparaisons de runtime fondées sur `repr` se sont
  révélées sensibles aux noms de types et à l'ordre des dictionnaires ; l'outil
  expérimental compare désormais tous les champs structurellement face à des
  références indépendantes, avec les gardes figées topologie/attributs/RNG/maillage.
  La dernière tentative n'accepte que Rauh 0 avant timeout ; aucune trajectoire
  chaude ni mesure mémoire multi-cycle n'est qualifiée. Le watchdog se déclenche
  à **598,178 s cumulées**, mais SIGTERM ne termine pas le REPL ; un SIGKILL
  ultérieur est nécessaire. Le plafond strict de terminaison à 600 s n'est donc
  pas certifié. Aucun nouveau run Julia après cet arrêt. Voir les
  [preuves partielles et limites](https://github.com/VEZY/AMAPSim.jl/blob/2e78149f6cd22788abcca06362828d3e2e8b4b37/dev/evidence/perf3-pipeline-2026-10-22/README.md).
  **Reprise bornée (2026-10-23) :** les 13 états Rauh `0:0,25:3` passent
  les comparaisons exactes source/runtime/RNG/affichage en O2 ; le pilote
  s'arrête ensuite à la garde de collecte des buffers, avant les cycles chauds.
  Les observations WeakRef sont isolées dans des fonctions non inlinées et
  les détails de rétention sont sauvegardés avant chaque échec. Un diagnostic
  O0 court sur les deux profils (`0:0,25:0,5`, trois cycles chacun) passe
  **18 frames exactes et six observations mémoire strictes** ; ses 96 mesures
  de phases chaudes ont des compteurs de compilation nuls. Il ne remplace pas
  les mesures optimisées jusqu'à 3. Le worker conservait une ancienne frame
  après consultation de l'historique ; chaque opération retourne désormais
  avant la suspension de la tâche. Après cette correction, **74 contrôles
  réels** passent sur les deux profils, fermeture et libération des anciens
  buffers/scènes comprises. Les sources scientifiques et les appels RNG sont
  inchangés. Les six processus contrôlés par Kaimon totalisent **571,378 s**,
  terminaison effective vérifiée sous le budget cumulé de 600 s.
  Les contrôleurs/scènes sont collectés ; l'objet Screen détruit reste visible
  via la dernière Figure globale de Makie, malgré la libération des ressources
  et registres. Le validateur global exige encore sa collecte immédiate :
  ce contrat doit être clarifié avant de reprendre les 78 frames O2.
  **PERF-3 reste ouvert** ; aucune stabilité RSS/VRAM ni performance O2 chaude
  nouvelle n'est annoncée. Voir les [résultats et limites de la reprise](https://github.com/VEZY/AMAPSim.jl/blob/2e78149f6cd22788abcca06362828d3e2e8b4b37/dev/evidence/perf3-pipeline-2026-10-23/README.md).
  **Clarification et tentative finale (2026-10-23) :** le test séparé confirme
  que l'ancienne Figure et son Screen détruit sont collectés après remplacement
  de la Figure courante. Le validateur garde la libération immédiate des
  ressources/contrôleurs/scènes, puis exige la collecte Figure/Screen après
  remplacement conditionnel de sa seule Figure. Une autre rétention est
  reproduite sans rendu ni biologie : `push!`/`popfirst!` laisse deux anciennes
  frames dans la mémoire sous-jacente du Vector sous Julia 1.13.1. L'historique
  utilise désormais une fenêtre stable ; quatre capacités sont vérifiées et
  les deux cycles Rauh complets collectent chacun leurs 11 paires de buffers
  évincées, y compris celles des horizons 1,75 et 2 qui restaient retenues.
  Le formatage textuel redondant du runtime est supprimé ; tous les champs
  structurels, paramètres, attributs et RNG restent comparés exactement.
  La tentative finale accepte **36/78 frames O2 Rauh**, dont 23 chaudes et
  21 à horizon positif ; leurs 184 mesures de phases ont une compilation nulle.
  Les 13 états de référence, RNG complets et géométries concordent avec le
  premier essai. Arrêt au budget avant Merisier, les contrôles et les gardes
  Figure/Screen intégrées de fin de profil. Le test Figure séparé passe, mais
  **la validation globale des 78 frames reste incomplète**. Les cinq processus
  sont terminés en **595,266 s cumulées** sous 600 s. Voir les
  [preuves et mesures partielles finales](https://github.com/VEZY/AMAPSim.jl/blob/2e78149f6cd22788abcca06362828d3e2e8b4b37/dev/evidence/perf3-pipeline-2026-10-23-final/README.md).
  **Protocole complet validé (2026-10-23, budget dédié 1 200 s) :**
  **78/78 frames O2 Rauh/Merisier** passent sur `0:0,25:3`, trois trajectoires
  par profil, avec 84 contrôles de l'état vivant et 26 références indépendantes.
  États, RNG d'architecture complets et buffers d'affichage concordent ; le RNG
  géométrique interne garde la qualification indirecte déjà documentée.
  Les 52 frames chaudes, dont 48 à horizon positif, ont **416 mesures de phases
  sans compilation ni recompilation**. Six cycles mémoire et **74 contrôles
  interactifs réels** passent, avec libération complète après fermeture et
  remplacement de la Figure. Un cache de coordonnées identiques Merisier est
  qualifié séparément : au plus un ancien vecteur, identique aux positions
  actives du plot et du shader, de valeurs égales à la frame courante ; aucun
  ancien vecteur propriétaire ne reste, tous les buffers précédents sont
  collectés après reset. Cette propriété ne masque pas l'ancien bug d'historique.
  Le processus complet termine normalement en **462,774 s**. Le premier essai
  arrêté sur l'ancienne garde mémoire, la sonde ciblée et la reprise complète
  totalisent **911,224 s / 1 200 s**. L'audit indépendant passe **10 787 contrôles**,
  dont les 287 fichiers protégés inchangés pendant la reprise et la concordance
  des états historiques acceptés. Compilation, temps par étape, allocations
  et mémoire sont détaillés dans les
  [preuves complètes et leurs limites](https://github.com/VEZY/AMAPSim.jl/blob/2e78149f6cd22788abcca06362828d3e2e8b4b37/dev/evidence/perf3-pipeline-2026-10-23-1200s/README.md).
  **Pic de latence Rauh 2 → 2,25 réduit (2026-10-23) :** les copies de gros
  paramètres aux appels dynamiques sont ciblées par six assertions locales de
  types scalaires déjà garantis. Sur cinq états neufs chauds, les allocations
  médianes passent de **306,362 à 248,165 Mio (-19,0 %)** ; le nombre d'allocations
  diminue de 0,83 %. Le temps médian passe de **171,988 à 145,133 ms (-15,6 %)**,
  comparaison descriptive dont l'historique de diagnostics hors timer diffère.
  Les compteurs de compilation chauds sont nuls ; les douze états complets
  avant/après transition et RNG complets concordent exactement. **857 assertions
  ciblées passent via Kaimon**. L'essai `@inline` sans gain d'allocations est
  écarté ; le profilage initial incomplet et une tentative interrompue avant
  mesure sont conservés. Le plafond cumulé initial de 600 s a été relevé
  explicitement à 900 s ; les cinq processus terminent en **768,265 s**.
  Cette validation finale porte sur Rauh 2 → 2,25 et ne répète pas le protocole
  GL des 78 frames. Voir les
  [mesures ciblées et limites](https://github.com/VEZY/AMAPSim.jl/blob/2e78149f6cd22788abcca06362828d3e2e8b4b37/dev/evidence/perf3-rauh-latency-2026-10-23/README.md).
  Les prototypes de cache de maillage, de cache de repères et de vue persistante
  ne sont pas retenus : code, options, tests dédiés et preuves de ces expériences
  ont été supprimés. La reconstruction complète reste le chemin unique.
  Les optimisations simples déjà intégrées sont conservées. Les micro-optimisations
  supplémentaires cessent d'être prioritaires ; la suite porte sur **PAR-4**, puis
  sur une première boucle d'édition **UI-2/UI-3** dans le visualiseur existant.
  Stabilité mémoire prolongée et comparaison WGLMakie restent des travaux ouverts ;
  **PERF-3 reste ouvert** pour ce périmètre, sans nouvelle campagne de caches.

Le compromis Task 13 v3 déjà accepté reste acquis. Les anciens gains sont des
diagnostics datés, non une baseline actuelle ni une obligation de parité de
microbenchmarks. Références : [benchmarks](benchmark/README.md) et
[politique de performance](docs/src/75-performance.md).

### Interface botanique

- [ ] **UI-1 — prototyper le contrôleur et le visualiseur (P1 ; après BASE-1).**
  Une simulation avance à travers au moins trois horizons explicites ; les
  frames affichées sont détachées du runtime. Comparer GLMakie et WGLMakie sur
  les mêmes captures ; Bonito/WGLMakie en localhost est la cible proposée,
  sous réserve des mesures. Réutiliser PlantGeom et un seul contrôleur scientifique.
  **Acceptation :** run direct et incrémental équivalents ; le slider sélectionne
  une capture sans modifier horizon vivant, RNG, événements ou système de fichiers.
  **Prototype GLMakie (2026-10-22) :** choix Rauh/Merisier, lecture/pause,
  pas suivant, reset à graine identique et menu de captures récentes fonctionnent
  sur un maillage détaché et un plot persistant. La sélection passée préserve
  horizon vivant et RNG ; reset/changement de profil créent une simulation neuve,
  et les demandes en attente gardent la plus récente. Les contrôles vérifient
  l'équivalence botanique/RNG direct-incrémental et la géométrie finale directe,
  avec fermeture propre du worker, des callbacks et de l'écran. Les captures
  Rauh3/Merisier3 ont été inspectées sans revendiquer la parité visuelle C++.
  Il s'agit d'un exemple interactif ; comparaison WGLMakie/Bonito, budgets dans
  la durée et parcours d'édition complet restent à réaliser. Voir le
  [rapport du prototype](https://github.com/VEZY/AMAPSim.jl/blob/2e78149f6cd22788abcca06362828d3e2e8b4b37/dev/evidence/perf3-2026-10-22/README.md).
- [ ] **UI-2 — construire le noyau d'édition (P1 ; peut avancer avec UI-1).**
  L’[atelier botanique](examples/reference_axis/README.md) édite les lois
  par âge et les surfaces de production latérale, duplique une production
  et réexporte le FPA. Les choix botaniques encore à couvrir sont suivis
  [par fenêtre de l’éditeur historique](docs/src/67-historical-workflow.md).
  Descripteurs stables, unités/domaines, scalaires, courbes, surfaces irrégulières,
  probabilités et angles ; patches versionnés liés au FPA source, diff, reset
  et undo/redo. Le TOML natif de scène ne sérialise pas tous ces paramètres.
  **Acceptation :** copies sans aliasing ; saisie invalide préserve le candidat
  accepté ; save/reload détecte un changement de base et reproduit les edits.
  **Première tranche utilisable (23 octobre) :** deux multiplicateurs positifs
  sans dimension sur les courbes de longueur/diamètre initiaux, copies possédées,
  reset du draft et patches TOML versionnés liés au SHA256 du FPA, sans writer
  FPA. Le rechargement vérifie les octets avant parsing ; une opération invalide
  conserve le candidat accepté. **137 assertions** couvrent le workflow, les
  deux profils et la reproduction géométrie/RNG après réouverture via Kaimon.
  Courbes point par point, autres paramètres et undo/redo restent ouverts.
- [ ] **UI-3 — livrer la boucle d'ajustement manuel (P1/P2 ; après UI-1/UI-2).**
  Dans l’atelier, on peut comparer le FPA ouvert et le candidat sur une série
  de stades à graine fixée. Le tableau et le squelette situent les variations
  d’effectif par production, axe porteur, rang physique et place dans le
  verticille. [Exemple du merisier](examples/reference_axis/lateral-comparison.png)
  Parcours guidé : ouvrir FPA, choisir portée botanique, éditer, simuler, explorer,
  comparer à horizon égal, accepter et sauvegarder. Séparer baseline, draft et
  dernier candidat simulé ; recherche des paramètres et présentation simple/experte.
  Contrôleur et caches isolés par session, un worker contrôlé, annulation
  coopérative entre avancées/captures, résultat le plus récent prioritaire,
  frames/caches bornés et dernier résultat complet préservé.
  **Acceptation :** reproduction après réouverture ; changements biologiques
  déclenchent un nouveau run ; continuation réservée à une identité inchangée
  et des cibles/captures strictement postérieures à l'horizon vivant. Une capture
  antérieure manquante exige un nouveau run.
  Les frames circulent en mémoire, sans OPF intermédiaires ni reprise depuis une image.
  **Première boucle GLMakie (23 octobre) :** ouvrir FPA → régler longueur et
  diamètre → simuler baseline/draft à seed et horizon égaux → comparer →
  accepter → sauvegarder/recharger un patch. Baseline, draft, dernier run et
  candidat accepté sont distincts. Un worker sérialise les demandes ; les deux
  vues partagent limites et caméra. **23 vérifications graphiques** passent via
  Kaimon, fermeture et libération des ressources incluses. Une fermeture attend
  la fin du run courant ; annulation fine et édition botanique générale restent
  ouvertes. Usage et aperçu dans le [guide interactif](examples/interactive_growth/README.md).
  **Comparaison couplée GLMakie (25 octobre) :** entrée optionnelle
  `create_coupled_viewer` / `run.jl --coupled`, avec chargement de la physiologie
  à la demande. Les presets Rauh/Merisier réutilisent COUP-3 ; réserves initiales,
  masses sèches et coût gC/gMS sont éditables avec unités explicites. Deux runs
  indépendants à seed/horizon égaux diffèrent uniquement par leur réserve.
  Les deux vues partagent caméra, limites et captures aux mêmes endpoints ;
  bilans signés, constructions, réserves et reports restent séparés. Les réglages
  en cours d'édition sont distincts de ceux du résultat affiché. Erreur, annulation
  coopérative ou demande périmée préservent la dernière comparaison complète.
  Au plus neuf captures détachées par cas, sans MTG vivant dans le résultat.
  **606 assertions passent via Kaimon**, contrôleur réel et widgets GLMakie,
  puis les 168 contrôles graphiques repassent après correction du premier
  chargement sous Julia 1.13.1. Validation cumulée **358,09 s / 600 s** ;
  callbacks, Screen possédé et worker fermés, sans qualification GC/VRAM prolongée.
  Le Manifest optionnel correspond au graphe testé avec les corrections
  PlantSimEngine fusionnées. Guide et captures dans le
  [visualiseur](examples/interactive_growth/README.md#compare-lightcarbongrowth-scenarios),
  [preuves](dev/evidence/ui-coupled-growth-2026-10-25/README.md).
  Paramètres illustratifs et annotations foliaires explicites ; persistance
  TOML des réglages de carbone et calibration restent hors de cette tranche.
  **Visualiseur couplé sur le noyau natif (29 octobre 2026) :** la même entrée
  `create_coupled_viewer` utilise maintenant le développement natif, ArchimedLight,
  FvCB/Medlyn à conditions foliaires imposées, puis demande/allocation/expansion.
  Les deux profils ont quatre pas horaires jusqu'au stade virtuel 2. Les réserves
  abondante/limitée, la densité, le coût gC/gMS et le rapport largeur du limbe /
  diamètre sont modifiables. L'architecture potentielle et le RNG restent égaux
  à développement égal ; le carbone limite dimensions et masse réalisées.
  L'affichage reconstruit la géométrie réalisée de fin de pas en mètres, avec
  propriétaires natifs complets ; la lumière conserve la géométrie de début de
  pas. Les captures détachées ne modifient ni le RNG, ni la croissance, ni le
  cache lumineux. L'environnement versionné a été résolu via Kaimon avec PSE
  `592307c`, sans chemins vers des checkouts voisins. Les anciens contrôles de
  masses fixes et de reports d'organes sont remplacés par ceux de construction
  réalisée. La limite reste neuf captures par cas ; échec, annulation et réglages
  périmés préservent la dernière comparaison complète.
  **4 545 assertions ciblées passent via Kaimon**, dont 4 170 sur le contrôleur
  scientifique et les captures, les vrais widgets et rendus, le cas sans réserve
  et les points d'entrée existants. L'encodage des observations ignore désormais
  les octets de remplissage non déterministes de la sérialisation ; les sept
  champs du RNG et ses 624 × 50 mots restent intégralement comparés, sans changer
  le générateur ni les tirages. Les deux runs et leurs dix captures prennent
  à chaud 90,00 ms pour Merisier et 151,72 ms pour Rauh ; publication 4,55/4,66 ms,
  puis rendu avec synchronisation/lecture pixels 12,04/13,55 ms, mesurés séparément.
  Les répétitions chaudes n'ont aucune compilation ; le premier cas reste
  coûteux à compiler. Les neuf enfants sont arrêtés et le visualiseur utilisateur
  préservé. Voir les [mesures, aperçus et limites](dev/evidence/native-coupled-viewer-2026-10-29/README.md).
  Guide et captures : [comparaison native](examples/interactive_growth/README.md#compare-lightcarbongrowth-scenarios).
- [ ] **UI-4 — relier sélection botanique et 3D (P2 ; après UI-3).** Picking,
  visibilité/isolation et accès aux paramètres par organe/axe/catégorie, avec
  correspondance bidirectionnelle entre arbre botanique et rendu. Réutiliser
  les run records existants.
  **Acceptation :** aucune confusion entre primitive rendue et propriétaire
  botanique, y compris après croissance, reconstruction et scènes multi-plantes.

Les dépendances GUI restent optionnelles, dans une application dédiée.
L'éditeur Bonito de scène déjà présent est un acquis ; il ne constitue pas
l'éditeur complet des paramètres AMAPsim.

### Couplages et rétroaction fonctionnelle

**Architecture de couplage retenue : PlantSimEngine.** Composer les processus
dans un `CompositeModel` sur les objets de la scène, avec `Object`, `ModelSpec`,
sélecteurs et contrats de variables explicites. Les modèles conservent leurs noyaux
scientifiques propres ; PlantSimEngine porte les dépendances, l'ordonnancement,
les appels couplés, le partage des statuts et le cycle de vie des organes.

| Échelle | Applications du scénario cible |
| --- | --- |
| Scène | `ArchimedLightModel` calcule l'interception PAR/NIR dans la scène PlantGeom et distribue les sorties aux organes par `OutputTo`, avec identités propriétaires complètes et couverture exacte. Les autres objets restent présents pour l'ombrage même sans modèle physiologique. |
| Plante | Développement AMAPSim, intentions de croissance, demande, réserves et allocation de carbone ; ces applications échangent avec les organes dans le même scénario PlantSimEngine. |
| Feuille | PlantBiophysics `Monteith` (bilan d'énergie), `Fvcb` (photosynthèse FvCB) et `Medlyn` (conductance stomatique), couplés par leurs ports et appels PlantSimEngine, notamment pour l'itération température–photosynthèse–conductance. |

L'assemblage visé est donc **AMAPSim + ArchimedLight + Monteith + Fvcb + Medlyn**,
complété par les modèles de demande/allocation et les adaptateurs nécessaires.
La composition doit utiliser les interfaces publiques PlantSimEngine ; une
succession d'appels manuels suivie de jointures de tableaux ne constitue pas
le couplage cible. Déclarer les unités et bases d'aire des flux lumineux,
`aPPFD`, `Ra_SW_f` et du carbone. Relier directement des contrats compatibles ;
si les aires radiative et botanique diffèrent, utiliser un adaptateur nommé qui
conserve l'énergie ou le flux de photons, sans appliquer deux fois la conversion.
La fraction de ciel et les forçages météorologiques doivent aussi avoir une
source et un contrat explicites pour Monteith.

Le [scénario annuel](docs/src/58-yearly-light-coupling.md) mesure la lumière
sans rétroaction sur la croissance. La [boucle avec bilan d’énergie](docs/src/59-leaf-photosynthesis-and-allocation.md)
fonctionne déjà sur de petites plantes synthétiques et sur les cas courts
Rauh et Merisier décrits dans COUP-3. Le caféier Rubi permet d’étudier en
plus la réponse locale des bourgeons à la lumière.

- [x] **COUP-1 — premier contrat temps, demande et croissance potentielle (P1 ;
  après BASE-1).** Prototype validé le 24 octobre sur une microplante puis sur
  de petits cas ramifiés avec de vrais entre-nœuds et feuilles. Un modèle
  remplaçable convertit une durée explicite en secondes par `Δstage = taux ×
  durée_s`, sans taux par défaut. Selon le choix utilisateur, l'architecture
  expose **une intention immutable par organe**, avant sa création. Sa clé
  comprend l'identité PlantSimEngine complète de la plante, le bourgeon source,
  l'EventID, le symbole et l'index local de l'organe ; le rang du phytomère
  situe seulement son support. Un hard call déclaré dans le même
  `CompositeModel` calcule la demande avant matérialisation. Chaque type d'organe
  a une masse sèche et un coefficient gC/gMS explicitement fournis, sans repli
  implicite pour un type absent. Aucune allométrie ni calibration n'est déduite
  des FPA. La démo crée un entre-nœud et deux feuilles, avec trois demandes
  distinctes et un total illustratif de 0,022 gC.
  **Acceptation bornée satisfaite via Kaimon :** 3 035 assertions en 132 s sur
  300 s, sans échec, erreur ni test `broken`, sous Julia 1.13.1 et PlantSimEngine
  enregistré 0.15.1. Les observations précèdent les organes réels ; lecture et
  réévaluation ne mutent ni MTG ni RNG. L'historique ne double pas une clé et
  distingue plusieurs organes partageant un événement, y compris deux du même
  type avec des index différents. Les types absents et les nouveaux devis
  incompatibles sont refusés avant mise à jour du statut. Float32/Float64,
  valeurs invalides, erreurs d'appel, subdivision physique et comportement
  historique sont vérifiés. Les rejeux courts Rauh/Merisier passent.
  Voir [l'exemple](examples/growth_demand/run.jl), ses
  [modèles explicites](examples/growth_demand/models.jl), les
  [tests](test/test-growth-intents.jl) et le
  [contrat documenté](docs/src/55-architecture-model.md#demand-before-creating-an-organ).
  **Limites :** le noyau apical actuel crée un organe principal par événement ;
  les organes des axes latéraux ont leurs propres intentions lors de leur
  création. Les conteneurs, naissances d'axes et scaffolds initiaux ne sont pas
  des demandes d'organes. Le mode demande seule réalise normalement ; le
  financement et le report optionnels sont décrits dans COUP-2. Le slot
  d'intentions est transitoire et les appels sont sans publication intermédiaire.
  La préparation complète des ramifications et de leurs tirages, l'expansion,
  les dimensions finales et l'ordonnancement entre conversions temporelles
  différentes restent ouverts. La démonstration utilise une plante et un pas
  physique constant par simulation ; ses coefficients sont illustratifs, sans
  validation biologique.
- [x] **COUP-2 — allouer puis réaliser (P1 ; après COUP-1).** Prototype borné
  validé le 24 octobre : une allocation entière par organe finance sa demande
  ou diffère seulement cet organe. Un organe coûteux refusé en tête de file
  n'empêche pas un autre bourgeon existant de produire une feuille moins chère.
  Les descendants restent dépendants de la création de leur support.
  `CarbonReserveAllocation` est une hypothèse remplaçable du même
  `CompositeModel`, avec réserve initiale et apports cumulés en gC explicitement
  fournis. Le devis ne débite rien ; le règlement intervient après la réussite
  de l'événement complet et conserve une seule écriture par identité d'organe.
  Bilan vérifié à chaque étape : réserve initiale + apports crédités = réserve
  restante + dépenses réglées. Les apports sont crédités à chaque pas, même
  sans croissance due. Ni crédit ni débit ne sont répétés lors d'un nouvel appel. Les valeurs invalides et décisions absentes/ambiguës sont
  refusées avant matérialisation.
  Les intentions différées gardent leur EventID, état apical potentiel et
  tirages préparés. Le moteur essaie chacune au plus une fois par pas puis
  poursuit les autres bourgeons ; annulations et élagages retirent les plans
  orphelins. Une erreur pendant la matérialisation ou le règlement interdit de
  reprendre cette simulation partiellement modifiée.
  **Acceptation bornée via Kaimon :** 3 415 assertions en 156 s sur
  300 s, sans échec, erreur ni test `broken`. Cas abondant identique au mode
  historique : MTG, événements, file, états des bourgeons et RNG complet.
  Cas limité : financement indépendant d'un organe moins coûteux, reports
  répétés sans nouveaux tirages apicaux, recharge puis règlement unique,
  conservation du carbone, Float32/Float64 et erreur de replanification testés.
  Les rejeux courts Rauh/Merisier restent validés.
  **Contrat RNG choisi :** l'allocateur ne consomme aucun aléa et chaque intention
  apicale est préparée une seule fois. Sous limitation, l'ordre de création
  peut changer l'affectation des tirages ultérieurs de ramification du flux
  partagé ; l'identité des trajectoires limitées et abondantes n'est pas promise.
  **Limites :** priorité de la file et financement entier, sans optimisation
  globale ni croissance partielle. Dates virtuelles d'origine conservées,
  horloge potentielle poursuivie pendant l'attente ; les dates de réalisation
  physiques demandent une politique temporelle distincte. Pas de photosynthèse,
  entretien, respiration ni calibration implicites. Mode coordonné multi-plantes,
  croissance radiale et expansion restent hors de ce prototype.
  Voir [l'exemple](examples/growth_demand/run.jl), les
  [tests](test/test-growth-allocation.jl) et le
  [guide](docs/src/55-architecture-model.md#allocate-each-organ-or-defer-it).
- [ ] **COUP-3 — fermer le cycle dynamique complet (P1 ; après COUP-2).**
  **Première tranche validée le 24 octobre, lot encore partiel :**
  [scénario dynamique](examples/ecophysiology/dynamic_growth.jl) dans un seul
  `CompositeModel`, avec ArchimedLight distribué à couverture exacte,
  `Monteith` → `Fvcb` → `Medlyn`, conversion de l'échange net foliaire en gC,
  réserve et création/report indépendants par organe. Le programme synthétique
  produit de nouvelles feuilles sur six intervalles d'une heure (0 → 18 feuilles) ;
  géométrie et propriétaires sont reconstruits au pas suivant. Les nouveaux
  organes ne photosynthétisent pas rétroactivement. Le bilan signé conserve
  réserve initiale + échanges nets positifs = réserve + construction + échanges
  nets négatifs, y compris dans l'obscurité. Avec une réserve limitée, le carbone
  des feuilles finance une construction supérieure à la réserve initiale ;
  une graine sans réserve ne crée ni feuille ni assimilation fictive.
  **Validation Kaimon : 452 assertions dynamiques**, dont l'identité complète
  topologie/bourgeons/file d'événements/RNG avec l'historique en cas abondant.
  Le lot complet de l'exemple passe **1662 assertions en 73,4 s**, et les
  régressions allocation/architecture/imports/rejeu passent **3 407 assertions
  en 152 s**, chaque processus sous un plafond de **300 s**. Julia 1.13.1,
  PlantSimEngine 0.15.1, ArchimedLight 0.2.0, PlantBiophysics 0.18.1 et
  PlantGeom 0.20.0 enregistrées ; AMAPSim chargé depuis ce checkout. Le scénario
  café figé utilise désormais les contrats de surface courants ; ses attentes
  obsolètes de 14 feuilles sont réconciliées avec les 20 feuilles déjà protégées
  par `8ae56d0`, avec contrôle des identités exactes. Voir le
  [guide et ses limites](docs/src/59-leaf-photosynthesis-and-allocation.md) et les
  [tests](examples/ecophysiology/test/dynamic_runtests.jl).
  **Extension à deux plantes validée le 24 octobre :**
  [deux MTG sources](examples/ecophysiology/two_plant_growth.jl) avec les mêmes
  IDs bruts, conservés intacts. Les copies d'exécution ont des IDs courants
  uniques, exigés par le MTG partagé ; `source_topology_id` conserve les IDs
  sources et les nouvelles identités locales continuent indépendamment.
  Les feuilles ont des IDs sources identiques dans deux namespaces lumineux
  distincts ; leurs clés complètes sont reliées aux exacts objets enregistrés.
  Une vérification indépendante fondée sur les plantes placées détecte une
  inversion de racines, et permuter l'ordre des paires de racines ne change pas
  la correspondance. Sur six pas, **18 feuilles par plante** en cas abondant ;
  bilans signés séparés, collecte par sous-arbre, RNG et structure normalisée
  identiques aux scénarios mono-plante. Une graine sans réserve reste sans
  feuille ni carbone, malgré sa voisine financée ; son collet géométrique reste
  présent pour l'ombrage. Rejeu déterministe vérifié.
  **2 796 assertions de l'exemple passent en 107 s via Kaimon**, sous un
  plafond de **300 s**, mêmes versions enregistrées que ci-dessus. Le contrôle
  numérique mono-plante avant/après passe également (55 assertions exactes).
  Les [tests à deux plantes](examples/ecophysiology/test/two_plant_runtests.jl)
  couvrent les correspondances physiques et l'absence de subvention croisée.
  Ce prototype n'est pas un importeur général d'une forêt déjà développée avec
  ses états privés ; il projette deux graines botaniques puis les fait croître
  dans le même `CompositeModel` et la même scène ArchimedLight.
  **Expansion progressive validée le 24 octobre :** option explicite
  `expansion=(maturation_seconds=7200.0, birth_fraction=0.25)` sur les deux
  plantes. Chaque organe paie une seule fois sa construction à la naissance ;
  l'expansion cinématique déploie cette construction préfinancée, sans nouvelle
  allocation ni tirage. Les parts déployée et encore engagée sont des
  équivalents de coût de construction, pas des stocks de carbone tissulaire.
  Leur somme retrouve la construction payée par plante ; le bilan de réserve
  signé reste inchangé. L'âge physique d'un nouvel organe commence à zéro à sa
  réalisation effective. Les dimensions potentielles AMAPSim restent intactes ;
  les dimensions courantes alimentent la physiologie et des vues géométriques
  jetables complètes, avec reconstruction des repères puis conversion cm → m.
  Après chaque changement accepté, l'invalidation explicite actualise la
  géométrie, la lumière et ses propriétaires au pas suivant, même sans naissance.
  Les reconstructions cessent une fois tous les organes matures.
  Les [tests d'expansion](examples/ecophysiology/test/expansion_runtests.jl)
  vérifient surfaces foliaires, dimensions physiologiques, propriétaires exacts,
  comptes séparés et absence de croissance fictive de la plante non financée.
  En cas abondant, architecture, dimensions potentielles, événements,
  allocations et état RNG sont identiques au mode instantané.
  **10 058 assertions de l'exemple et 55 comparaisons numériques exactes du mode
  antérieur passent via Kaimon en 123 s**, chargement et compilation inclus
  (103,5 s de compilation mesurée dans le lot), sous un plafond de **300 s**.
  Mêmes versions et provenance du checkout vérifiées que ci-dessus.
  **Abscission foliaire validée le 24 octobre :** option explicite
  `abscission=(lifespan_seconds=7200.0,)`, seule ou avec expansion, sur deux
  plantes aux mêmes IDs sources bruts. L'âge commence à zéro à la réalisation
  effective ; la feuille contribue pendant son dernier intervalle puis disparaît
  à son endpoint. Suppression par le cycle de vie public PlantSimEngine puis
  retrait du MTG ; applications, collectes carbone, géométrie et propriétaires
  lumineux sont actualisés pour le pas suivant, y compris jusqu'au couvert
  foliaire vide. Les sorties antérieures et les paiements restent historiques.
  Aucun remboursement ni transfert tissu → litière n'est inféré : construction
  payée = coût actif + coût abscisé ; les bilans signés par plante restent fermés.
  La part active se décompose encore en déployée et non déployée si expansion.
  Le phytomère conserve une marque d'abscission et un snapshot scalaire pour
  ses repères, sans surface ni référence au nœud supprimé. Les positions des
  survivants au retrait sont protégées ; la croissance ultérieure reste valide.
  Les tables de provenance libèrent les nœuds détachés ; un maximum entier
  par plante empêche toute réutilisation d'ID. En cas abondant, RNG, bourgeons,
  événements, sites et allocations sont identiques au contrôle sans abscission,
  hors retrait intentionnel des feuilles. Les [tests dynamiques](examples/ecophysiology/test/abscission_runtests.jl)
  couvrent le jour/la nuit, les comptes séparés, la reprise de croissance,
  l'absence de cibles périmées et la conservation de leur historique numérique.
  **Validation Kaimon : 12 290 assertions de l'exemple en 163 s,
  plus 55 comparaisons numériques exactes du mode antérieur ; 4 040
  assertions du noyau et de géométrie en 165 s.** Chaque processus reste
  sous son plafond de **300 s**, chargement et compilation inclus ; mêmes
  versions/provenance du checkout vérifiées que ci-dessus. Les [tests natifs](test/test-leaf-abscission.jl)
  protègent aussi les erreurs de structure et l'égalité géométrique au retrait.
  **Historiques natifs — intégration du 25 octobre :** la
  [PR PlantSimEngine #224](https://github.com/VirtualPlantLab/PlantSimEngine.jl/pull/224)
  est fusionnée en `f118bc475fbe83606aa127da03fef11314e3b2bd`, après succès de la CI.
  Le contrôle des requêtes nommées a ensuite révélé des bornes de naissance
  et de retrait erronées pour les producteurs appelés manuellement. Le
  [correctif complémentaire #225](https://github.com/VirtualPlantLab/PlantSimEngine.jl/pull/225)
  est maintenant fusionné par l'utilisateur en
  `aa93452a1cbaac4a895ef2d08ab833492b0f4859`, après succès de sa CI. Le projet
  optionnel `examples/ecophysiology` épingle cette révision de `main` par URL ;
  PlantSimEngine enregistré 0.15.1 reste affecté. Les exemples
  acceptent une sélection `outputs`, avec le défaut `:none` inchangé ; les
  observations par intervalle dans `frames` restent disponibles.
  Les [tests maintenus](examples/ecophysiology/test/native_history_runtests.jl)
  comparent `:all` et une requête dynamique nommée au contrôle `:none` sur deux
  plantes avec expansion et abscission : valeurs et dates exactes, aucun
  échantillon avant la première activité foliaire ni doublon, historique des
  feuilles retirées conservé, comptes carbone séparés et architecture/RNG
  inchangés. Un workflow CI dédié exécute ce contrôle dans son environnement
  optionnel. **13 789 assertions passent via Kaimon en 222,18 s**, chargement et
  compilation inclus, sous le plafond de 300 s. Les résultats sont consignés dans les
  [preuves du 25 octobre](dev/evidence/coup3-native-history-2026-10-25/README.md).
  **Petits Rauh/Merisier issus des FPA validés le 25 octobre :**
  [exemple maintenu](examples/ecophysiology/fpa_growth.jl) avec les fichiers
  historiques inchangés et tous leurs coefficients conservés. Seuls les
  programmes explicitement nommés Rauh LP3 `feuille` et Merisier LP2 `feuilles`
  reçoivent le rôle natif `Leaf` ; aucune conversion générale de Nature 2.
  Le même graphe exécute ArchimedLight → Monteith/Fvcb/Medlyn → bilan signé →
  allocation par organe → croissance. Rauh atteint 1,5 stade en trois intervalles
  horaires, Merisier 2 stades en quatre, avec seed 1 et coûts illustratifs explicites.
  Les cas abondants et limités ferment les bilans ; Merisier finance une
  construction supérieure à sa réserve initiale par assimilation, tandis que
  Rauh limité paie un échange net négatif sans dette et diffère des organes.
  Le cas abondant retrouve exactement la structure, les dimensions potentielles,
  les bourgeons, sites, événements et files du contrôle architectural sans
  couplage ; le RNG sérialisé est aussi identique au contrôle FPA brut.
  **1 265 assertions passent via Kaimon en 118,92 s**, chargement et compilation
  inclus, sous un plafond de 280 s. Les probes/tests cumulés restent sous 600 s.
  Voir les [tests](examples/ecophysiology/test/fpa_runtests.jl) et les
  [preuves](dev/evidence/coup3-fpa-coupling-2026-10-25/README.md).
  Le calendrier, les masses et la physiologie restent non calibrés ; ces deux
  trajectoires courtes ne valident pas tous les profils ou tailles de scène.
  **Limites :** paramètres illustratifs non calibrés, réserve initiale explicite,
  croissance instantanée ou expansion cinématique préfinancée optionnelle,
  sans paiement incrémental de l'expansion ; une ou deux plantes, pas de respiration
  non foliaire ni dette implicite (épuisement de réserve par échange négatif
  signalé comme erreur). Abscission limitée aux feuilles terminales, sans
  retrait d'axes/entre-nœuds/sous-arbres ni modèle calibré de sénescence.
  La scène finale correspond au début du dernier pas ; naissances, expansion
  et retraits en fin de pas modifient la lumière au pas suivant. Les autres
  changements de géométrie requièrent une invalidation explicite.
  **Généralisation encore ouverte au-delà des cas synthétiques ci-dessus :**
  Généraliser les cycles création, expansion et abscission, reconstruire
  la géométrie et actualiser scène lumineuse/propriétaires avec PlantGeom et
  le `scene_provider` d'`ArchimedLightModel`. Faire fonctionner l'interception
  ArchimedLight, le couplage PlantBiophysics `Monteith` + `Fvcb` + `Medlyn` et
  l'allocation comme applications du même `CompositeModel`, sur plusieurs pas
  et plusieurs plantes. Respecter les dépendances et appels couplés déclarés
  des modèles, plutôt que fixer un ordre arbitraire d'exécution.
  **Acceptation :** identités et couverture exactes, conversions explicites
  (cm/m, aire radiative/botanique, flux/intégrales), nouveaux organes initialisés,
  organes supprimés nettoyés, historique conservé et bilans carbone/énergie
  vérifiés. Tester lumière nulle, feuilles éclairées/ombragées et changement
  de géométrie sans réutilisation d'une scène lumineuse périmée. Tester des
  plantes sources ayant les mêmes IDs MTG bruts et un rejeu déterministe.
  Préciser les coûts/réserves
  inclus ou exclus ; la calibration physiologique reste une validation distincte.
- [ ] **COUP-4 — étendre les effets environnementaux (P2 ; après COUP-3).**
  Le prototype Rubi traite l'orientation et l'élongation des nouvelles
  pousses dans l'exemple optionnel. Il reste à calibrer ces réponses,
  à les généraliser et à vérifier la sensibilité au pas de couplage.
  Une réponse au rapport rouge/rouge lointain nécessiterait un
  forçage spectral distinct du PAR.
  Site à l'initialisation, forçages temporels et réponses locales via entrées
  explicites ou modificateurs typés avec contexte plante/organe/temps/environnement.
  Évaluer les contrats encore incomplets dans les modèles partenaires.
  **Acceptation :** modèles substituables, unités et sens temporel vérifiés,
  exemples de rythmes différents et aucune mutation cachée des paramètres FPA.
  La direction lumineuse du mode d'insertion 8 reste une entrée explicite issue
  d'un modèle de lumière, sans direction inventée par PlantMeteo.
- [ ] **COUP-5 — porter les couplages dans l'API native et TOML (P2 ; après
  COUP-3, avec UI-3/UI-4).** Le scénario physiologique utilise actuellement
  `ModelSpec(outputs_to=...)` directement ; `Apply` et le TOML ne représentent
  pas encore toutes les destinations et tous les bindings PlantSimEngine.
  Ajouter les représentations nécessaires, leur registre et leur migration
  de schéma, puis les exposer dans l'éditeur sans code Julia arbitraire.
  **Acceptation :** round-trip de writers de lumière et d'allocation ; sélecteurs,
  couverture, agrégation, politiques temporelles, schedule et valeurs préservés.
  La sérialisation des overrides par objet reste un besoin distinct à justifier.
- [x] **COUP-6 — vérifier les contrats à travers les wrappers (P1 ; avant
  COUP-2).** Défaut reproduit via Kaimon : `SwitchingModel` perdait les contrats
  scientifiques malgré la conservation des ports. Le wrapper délègue désormais
  `variable_contracts_` au premier modèle, dont l'interface complète est déjà
  vérifiée identique à celle des autres variantes. Les unités, bases, temporalités,
  agrégations et étendues sont conservées, y compris dans un wrapper imbriqué.
  **Acceptation satisfaite le 24 octobre :** 83 assertions ciblées puis 629
  d'intégration, sans échec, erreur ni test `broken`, via Kaimon sous Julia 1.13.1
  et PlantSimEngine enregistré 0.15.1 ; lots de 33 s et 31 s sur 180 s chacun.
  Variantes et connexions incompatibles rejetées ; politiques d'exécution et
  cas sans contrat préservés. Applications natives, qualité et rejeux courts
  Rauh/Merisier passent ; moteur architectural et code RNG inchangés.
  Voir les [tests dédiés](test/test-switching-contracts.jl) et le
  [guide des modèles commutables](docs/src/39-templates-and-scenes.md).

La boucle cible est : développement potentiel → demande → allocation →
création/expansion → géométrie → rayonnement → photosynthèse → ressource disponible.
Le contrat doit représenter les besoins fonctionnels du bourgeon et les stocks
avant la naissance de l'organe ; la politique d'ordonnancement évite toute
dépendance implicite sur un organe pas encore enregistré.

### Extensions et travaux différés

- [ ] **EXT-1 — feuilles composées et sous-organes (P2 ; après COUP-3).**
  Ajouter les besoins justifiés de Petiole/Rachis/Leaflet et d'import VPalm :
  schéma, développement, géométrie, cycle de vie et agrégation au Leaf propriétaire.
  **Acceptation :** feuille VPalm non aplatie, IDs sources, unités, rangs et
  provenance préservés ; sous-organes géométriques distincts des objets
  fonctionnels, pas de double comptage d'aire/carbone et scénario composé
  dynamique validé. Aucun sous-organe ou coût fonctionnel supplémentaire
  obligatoire pour les feuilles simples.
  Ne jamais convertir toute production historique `Nature == 2` en Leaf.
- [ ] **EXT-2 — évaluation et calibration (P2 ; après UI-3).** Réutiliser
  observations, ensembles de seeds et run records ; objectifs, unités, données
  ajustées/holdout, incertitude et coûts de calcul explicites. Les améliorations
  scientifiques coffee portent notamment sur dimensions, survie foliaire,
  remplissage secondaire et posture, sans servir d'oracle de parité C++.
  **Acceptation :** résultats reproductibles, séparation ajustement/évaluation
  et aucune confusion entre ajustement visuel et calibration statistique.
- [ ] **EXT-3 — sélectionner les autres extensions (P3).** Writer FPA/autres
  versions, CFG et plugins historiques, OPS liés/LineTree, checkpoint exact
  RNG/files/état privé, packaging autonome, simplification topologique, racines,
  organes reproducteurs, tropismes et biomécanique supplémentaires.
  **Acceptation :** un besoin concret, un propriétaire et des critères propres
  avant d'ouvrir chaque chantier. Aucun n'est un prérequis implicite au MVP.
- [ ] **EXT-4 — feuilles paramétriques texturées et réalisme visuel (P3 ;
  différé, vers la fin du programme).** Développer d'abord le générateur
  générique dans PlantGeom, puis l'utiliser dans AMAPSim. Inspiration :
  [prototypes d'organes Helios](https://plantsimulationlab.github.io/Helios/_plant_architecture_doc.html#PlantArchOrgans)
  et [générateur foliaire de référence](https://github.com/PlantSimulationLab/Helios/blob/e9dccdd19961d287f310c1d94f685416d7a15fc1/plugins/plantarchitecture/src/Assets.cpp#L437-L595).
  Ce lot reste indépendant des critères de parité et ne conditionne pas le MVP.

    1. **PlantGeom — consolider le générateur de limbes.** Réutiliser
       `lamina_refmesh`, les déformations `LaminaMidribMap`,
       `LaminaTwistRollMap` et `LaminaAnticlasticWaveMap`, ainsi que
       `PointMapPrototype`. Compléter ce socle par une description cohérente du
       contour, du rapport largeur/longueur, du pli médian, des courbures,
       de la torsion, des ondulations et de la résolution. Fixer le repère local,
       la normalisation, les unités et l'ordre forme intrinsèque → dimensions
       → déformation physique éventuelle → pose, en conservant le pipeline
       existant. Distinguer longueur nominale, longueur de la nervure et aire
       après déformation. Fournir des prototypes partageables et des variantes bornées ;
       la réalisation consomme des paramètres explicites.
       **Acceptation :** géométrie finie, normales cohérentes, dimensions et aire
       vérifiées sur des formes simples puis convergence avec la tessellation ;
       aucune mutation d'un prototype partagé lors de la déformation d'une feuille.

    2. **PlantGeom — compléter la chaîne de texture.** Produire les UV du
       limbe et introduire un contrat de matériau avec image, ressources et
       transparence, compatible avec les matériaux existants. Les UV sont déjà
       stockables dans `RefMesh` et échangeables en OPF ; leur présence ne vaut
       pas support du rendu texturé. Les transmettre avec l'image aux recettes
       Makie, préserver leur association aux sommets pendant les déformations
       et documenter éclairage, recto/verso et ressources exportées.
       Adapter matérialisation, fusion de scène et caches aux groupes de
       matériaux/textures en conservant la correspondance faces/organes.
       Pour le premier chemin scientifique, retenir une silhouette maillée
       conforme au contour physique ; un masque alpha qui modifie la surface
       occultante exige un support explicite du moteur de rayonnement.
       L'alpha d'affichage reste distinct de la transmissivité physique.
       **Acceptation :** motif UV de contrôle correctement posé et déformé,
       contour visible cohérent avec la géométrie, export/relecture vérifié sur
       le format retenu et limitation explicite des formats sans textures.
       Distinguer aire botanique, aire du maillage et aire occultante ; vérifier
       que le rendu des deux faces ne double pas la surface scientifique.

    3. **AMAPSim — brancher les prototypes sur les feuilles natives.**
       Après les étapes PlantGeom, utiliser le point d'entrée
       `build_geometry!(...; organ_prototypes=...)` et adapter la transmission
       des attributs de forme si nécessaire. AMAPSim conserve dimensions,
       développement, pose botanique, expansion et abscission ; PlantGeom
       réalise la géométrie et le matériau. Tirer les variantes une fois dans
       des sous-flux géométriques dédiés, dérivés de la graine et d'une identité
       persistante, puis conserver les réalisations pour reconstruire sans
       rééchantillonnage. Partager les ressources et borner les caches.
       **Acceptation :** rejeu identique, topologie, événements et RNG botanique
       inchangés ; propriétaires préservés et aucune feuille résiduelle après
       abscission. L'intégration dynamique réutilise COUP-3 ; EXT-1 n'est requis
       que pour une extension ultérieure aux feuilles composées.

    4. **Démonstration et mesures — comparer à architecture égale.** Partir
       du caféier existant et ajouter un limbe rubané pour exercer deux formes.
       Fournir textures et variantes avec provenance/licence, paramètres et
       seeds, puis comparer géométrie actuelle et version texturée sur la même
       architecture, avec éclairage et caméra contrôlés. Mesurer construction,
       reconstruction, triangles, mémoire et rendu sur au moins deux résolutions,
       selon PERF-1 ; fixer les budgets à partir de ces mesures. Vérifier la
       cohérence aire/rayonnement avec ArchimedLight sur un cas borné et intégrer
       ensuite les réglages utiles dans l'éditeur, après UI-3.
       **Acceptation :** exemple reproductible, comparaison visuelle documentée,
       quantités scientifiques cohérentes selon des tolérances déclarées et coût
       mesuré. Le réglage esthétique reste distinct de la calibration EXT-2.

  La flexion sous poids propre et le vieillissement mécanique pourront utiliser
  ultérieurement le point d'extension de déformation physique. Ils restent des
  modèles optionnels à valider dans EXT-3, avec leurs propres paramètres et
  unités ; ils ne sont pas nécessaires à cette première amélioration visuelle.

## Règles de validation et de mise à jour

Chaque tâche terminée reçoit une référence de commit, les dépendances exactes,
le cas exercé et ses résultats. Mettre à jour cette feuille de route plutôt que
créer un nouveau `TEMP_*` ou dupliquer les détails déjà maintenus dans les guides.
Documenter un écart restant plutôt que modifier une attente pour faire passer un test.

Toute exécution Julia passe par Kaimon, avec le projet et les packages chargés
vérifiés. Comparer d'abord événements, identités, topologie et quantités ; le
rendu ne doit pas masquer une erreur botanique. La géométrie consomme les
réalisations architecturales sans rééchantillonner leurs paramètres.
Les variables gardent leur sens scientifique ; échelle et contrats portent
l'étendue, la base et le temps. Toute conversion scientifique reste explicite.

Les captures historiques restent immuables, leur acquisition séparée des tests
hermétiques. Les budgets de performance viennent de mesures comparables ; les
critères scientifiques précèdent les ensembles. Fusion, publication et
enregistrement de packages constituent des actions séparées de cette feuille de route.

## Traçabilité de la consolidation

Le plan général alimente les acquis et les tâches de parité. Le plan et le
journal natifs couvrent templates, overrides, TOML et éditeur de scène.
Les travaux sur les sorties distribuées et la topologie alimentent les acquis,
COUP-3, COUP-5 et EXT-1 ; le compromis de performance Task 13 reste documenté
dans le [guide de performance](docs/src/75-performance.md).
La dette de conception est clôturée ; ses responsabilités restent celles
énoncées ici. Le démonstrateur coffee est acquis, ses améliorations relèvent
d'EXT-2. Le plan interactif est repris dans UI-1 à UI-4 et PERF-1/PERF-3.

Les huit documents auparavant suivis restent récupérables dans l'historique Git
du commit historique `f178132a4a7b4c652113874e13d1c4fd7aa13690`. Une sauvegarde
compacte des neuf originaux,
y compris le plan interactif auparavant non suivi, est conservée hors du
repository AMAPSim.jl ; elle ne constitue pas une seconde feuille de route.
