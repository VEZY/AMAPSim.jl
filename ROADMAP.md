# Feuille de route AMAPSim.jl

Mise à jour : **14 octobre 2026**. Ce document est l'unique feuille de route
active du projet. Les acquis, décisions et travaux restants des neuf anciens
plans et journaux temporaires ont été consolidés ici. Ces documents ont été
retirés du repository ; leurs anciennes cases à cocher, propositions d'API
et listes de blocages ne constituent plus une liste de tâches à exécuter.

## Objectif et périmètre

Lire les paramétrages historiques AMAPsim, reproduire son développement
architectural, puis permettre des simulations enrichies : organes explicites,
géométrie, visualisation progressive et modèles de croissance couplés.
L'écriture de fichiers FPA n'est pas une priorité. Le produit doit rendre la
paramétrisation et les simulations plus accessibles sans multiplier les moteurs,
formats internes ou couches de configuration.

La répartition reste : **AMAPSim** pour les règles botaniques et les événements ;
**MultiScaleTreeGraph** pour la topologie et les attributs scientifiques ;
**PlantSimEngine** pour l'exécution, les contrats, le statut fonctionnel et le
cycle de vie ; **PlantGeom** pour la géométrie ; **ArchimedLight** pour le
rayonnement ; **PlantBiophysics** et les modèles de demande/allocation/croissance
pour leurs hypothèses scientifiques. L'interface utilise ces mêmes objets.

Le mode fidèle aux règles AMAPsim reste reproductible. Les améliorations sont
des modèles ou options explicites, avec leurs propres validations.

## État de référence et sens des statuts

Le checkout audité est `canonical-botanical-mtg`, commit
`f178132a4a7b4c652113874e13d1c4fd7aa13690`. La migration vers les dépendances
enregistrées existe sur `codex/registered-pse-015`, commit
`c4de32de5edd8150c82c4812cb262d4a111ebacb`, dans la [PR #10](https://github.com/VEZY/AMAPSim.jl/pull/10),
encore ouverte en brouillon lors de l'audit. Elle ne modifie pas le moteur
architectural ni le calcul physiologique de l'exemple.

Les résultats distants ont été vérifiés le 14 octobre 2026 :
[matrice Julia 1.10/version courante, CLI, extensions, outils de référence et benchmark de contrôle](https://github.com/VEZY/AMAPSim.jl/actions/runs/35599669279),
[tests automatiques de la PR](https://github.com/VEZY/AMAPSim.jl/actions/runs/35599666532)
et [documentation](https://github.com/VEZY/AMAPSim.jl/actions/runs/35599666262)
réussissent. Le job optionnel de génération coffee est ignoré dans la matrice ;
sa provenance et ses comparaisons ont des preuves séparées dans la PR.
Localement, les 79 tests Python des outils de référence ont réussi lors de
l'audit. Aucun test, build ou benchmark Julia n'a été réexécuté localement :
les outils Kaimon n'étaient pas disponibles.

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
| Lecture FPA | Fait | Parseur version 2, validation, indices historiques, courbes/surfaces et provenance. La lecture exhaustive du corpus reste à vérifier. |
| Développement architectural | Fait | Files d'événements, dormance, croissance préformée/néoformée, mortalité, ramifications et réitération, élagage et coordination multi-plantes. La parité authentique complète reste ouverte. |
| Topologie et organes | Fait | Schéma natif v0.3, phytomères réalisés, registre privé des tentatives, Leaves natives créées par le développement ; ajout, suppression et réorganisation via PlantSimEngine. |
| API native | Fait | Catégories d'axes, sélecteurs botaniques, applications nommées, templates, scènes hétérogènes, overrides par instance et par objet, remplacement et switching. Les contrats scientifiques des wrappers restent à vérifier (COUP-6). |
| Échange natif | Partiel | TOML versionné avec registre de modèles, MTG natif et OPF autonome. Overrides par objet et certains bindings restent script-only ; destinations distribuées et format complet de paramètres restent ouverts. |
| Géométrie et feuilles | Partiel | Dimensions, phyllotaxie, insertion, flexion, maillages foliaires partagés et reconstruction PlantGeom. Géométrie historique globale et feuilles composées restent à traiter. |
| Exemple coffee | Fait | Leaves natives, géométrie, cycle de vie, croissance radiale, provenance et ensemble de seeds. Démonstrateur documenté, sans calibration générale de l'espèce ni calendrier validé. |
| Lumière dynamique | Partiel | Exemple de croissance avec actualisation géométrique et lumineuse ; correspondance propriétaire botanique/rendu. Couplage à sens unique avec calendrier exploratoire. |
| Photosynthèse et allocation | Partiel | ArchimedLight → conversion explicite d'aire → FvCB/Medlyn → gain de carbone → allocation par fractions. Une heure sur une architecture figée ; aucune rétroaction sur sa croissance. |
| Interface | Partiel | Éditeur Bonito de composition de scène et rendu Makie. Éditeur botanique, simulation progressive et comparaison interactive restent à développer. |
| Validation et performance | Partiel | Douze fixtures synthétiques hachées, captures/comparateurs historiques, tests, CI, documentation et benchmarks avec provenance. Critères authentiques et budgets temps réel restent ouverts. |
| Dette de conception | Fait | Chantier local clôturé dans l'historique du projet : identité/statut, mutations MTG, contrats et migrations ont été traités. Ne pas rouvrir les anciens problèmes sans régression démontrée. |
| Dépendances enregistrées | À intégrer | PR #10 validée avec PlantSimEngine 0.15, PlantGeom 0.20 et exemples adaptés ; consolidation de la base encore nécessaire. |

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
| 2 | P0 | PAR-1 à PAR-4 | Corpus FPA vérifié, mécanismes comparés, écarts Rauh/Merisier analysés et acceptation bornée. |
| 3 | P1 | PERF-1, UI-1 | Petit visualiseur progressif instrumenté et choix de backend fondé sur les mesures. |
| 4 | P1 | COUP-6, COUP-1 à COUP-3 | Contrats vérifiés et premier cycle demande → allocation → croissance sur plusieurs pas. Peut avancer en parallèle du lot 3. |
| 5 | P1/P2 | UI-2, UI-3, PERF-2, PERF-3 | Édition botanique, comparaison de candidats et optimisations justifiées par le prototype. |
| 6 | P2 | PAR-5, COUP-4, COUP-5, UI-4, EXT-1 | Imports historiques, contexte environnemental, échange des couplages, sélection 3D et organes composés. |
| 7 | P2/P3 | EXT-2, EXT-3 | Évaluation/calibration et fonctionnalités supplémentaires selon les besoins. |

### Base et documentation

- [ ] **BASE-1 — choisir et consolider la base validée (P0).** Utiliser les
  travaux existants de la PR #10 plutôt que refaire la migration. Retenir un
  commit, ses dépendances et les environnements résolus. Une éventuelle fusion
  est une action distincte de cette consolidation documentaire.
  **Acceptation :** installation sans chemins privés vers des siblings,
  environnement enregistré, fixtures inchangées et validations du commit retenu.
- [ ] **DOC-1 — réconcilier les bilans maintenus (P0).** Actualiser les anciens
  inventaires de dépendances, totaux de tests et blocages de release à partir du
  candidat retenu. Distinguer cette feuille de route, les frontières publiques
  et les preuves datées ; utiliser l'historique Git pour les anciens incréments.
  **Acceptation :** aucun ancien blocage présenté comme actuel sans vérification,
  liens valides et build documentaire sur l'environnement retenu.

### Parité AMAPsim

- [ ] **PAR-1 — couvrir le corpus historique (P0 ; après BASE-1).** Inventorier
  les 298 FPA version 2 observés et les ressources associées ; expliquer les
  différences avec la liste historique de cas. Lire le corpus en lot, conserver
  noms, hashes, familles de mécanismes et erreurs.
  **Acceptation :** chaque entrée a un résultat explicite ; les adaptations
  nécessaires sont testées sans modifier les valeurs sources.
- [ ] **PAR-2 — comparer les mécanismes indépendamment (P0 ; après PAR-1).**
  Capturer de petits cas déterministes de dormance, ramifications, mortalité,
  élagage et géométrie, avec oracle C++ indépendant des attentes Julia.
  **Acceptation :** traces, événements et topologie concordent sur le périmètre
  déclaré ; fixtures compactes, hachées et utilisables sans exécutable historique.
- [ ] **PAR-3 — valider la topologie et les distributions (P0 ; après PAR-2).**
  Analyser le résidu latéral Merisier et conserver la concordance structurelle
  Rauh. Fixer métriques, seuils et partitions calibration/holdout avant les
  ensembles ; promouvoir les références authentiques avec leur provenance.
  **Acceptation :** critères passés séparément sur chaque partition, ou écarts
  et limites annoncés explicitement. L'identité à seed C++/Julia identique n'est
  pas promise par défaut ; un besoin d'identité exacte ouvrirait un lot distinct.
- [ ] **PAR-4 — terminer la comparaison géométrique globale (P0 ; peut avancer
  avec PAR-2/PAR-3).** Expliquer les 627 positions Rauh sans géométrie Julia,
  l'écart d'enveloppe atteignant 70,807 cm et les différences de maillage.
  **Acceptation :** causes localisées ; correspondance des organes, coordonnées,
  enveloppes et tessellation évaluées séparément selon des critères justifiés.
  Une tolérance ne doit pas masquer une position ou un organe manquant.
- [ ] **PAR-5 — importer des plantes historiques (P2 ; après PAR-1).** Ajouter
  un adaptateur explicite pour les MTG historiques `P/B/U/Z/E` et OPF non natifs
  utiles aux utilisateurs. Le `read_plant` actuel attend le schéma natif.
  **Acceptation :** attributs, unités, pertes et géométrie documentés, provenance
  préservée ; aucune promesse de restaurer RNG, files d'événements ou état privé.

La compatibilité initiale vise le moteur architectural aérien et FPA version 2.
Les anciennes versions et plugins ne deviennent prioritaires qu'avec un cas
utilisateur. Voir [les limites historiques](docs/src/91-legacy-boundaries.md).

### Optimisation et visualisation progressive

- [ ] **PERF-1 — établir les mesures actuelles (P1 ; après BASE-1, avec UI-1).**
  Mesurer petits, moyens et grands cas protégés : compilation, développement,
  cycle de vie, extraction/capture, géométrie, préparation/transfert des maillages
  et rendu. Séparer démarrage et exécution chaude ; enregistrer événements,
  nœuds, feuilles, primitives, latence et mémoire retenue.
  **Acceptation :** répétitions comparables et rapport complet ; budgets définis
  ensuite, sans transformer le benchmark de contrôle CI en seuil temps réel.
- [ ] **PERF-2 — optimiser les coûts mesurés (P1/P2 ; après PERF-1).** Étudier
  la reconstruction des seuls organes modifiés, les mises à jour groupées du
  cycle de vie, la réutilisation des maillages, les sorties demandées et les
  caches bornés. Ce sont des pistes, pas des goulots déjà démontrés.
  **Acceptation :** amélioration du parcours complet avec comportement botanique,
  ordre des événements, tirages RNG, identités et outputs inchangés.
- [ ] **PERF-3 — vérifier la réactivité dans la durée (P1 ; avec UI-3/COUP-3).**
  Mesurer navigation, publication de frames, annulation et mémoire sur des runs
  répétés. Découpler fréquence d'affichage et cadence biologique.
  **Acceptation :** budgets mesurés respectés aux tailles annoncées, caches bornés
  et absence de croissance mémoire inexpliquée.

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
- [ ] **UI-2 — construire le noyau d'édition (P1 ; peut avancer avec UI-1).**
  Descripteurs stables, unités/domaines, scalaires, courbes, surfaces irrégulières,
  probabilités et angles ; patches versionnés liés au FPA source, diff, reset
  et undo/redo. Le TOML natif de scène ne sérialise pas tous ces paramètres.
  **Acceptation :** copies sans aliasing ; saisie invalide préserve le candidat
  accepté ; save/reload détecte un changement de base et reproduit les edits.
- [ ] **UI-3 — livrer la boucle d'ajustement manuel (P1/P2 ; après UI-1/UI-2).**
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

- [ ] **COUP-1 — définir temps, demande et croissance potentielle (P1 ; après
  BASE-1).** Choisir un premier scénario et un adaptateur explicite du temps
  physique vers le développement. Exposer une intention de création/expansion
  avant réalisation ; un modèle de demande calcule son coût, avec unités,
  base, durée et identité du bourgeon/organe. Garder le mode AMAPsim fidèle.
  **Acceptation :** contrats documentés, décisions scientifiques visibles et
  absence de nouveau tirage botanique simplement parce que le carbone manque.
- [ ] **COUP-2 — allouer puis réaliser (P1 ; après COUP-1).** Retourner des
  allocations par identité et les consommer pour créer, différer ou limiter
  la croissance selon une hypothèse remplaçable. Les callbacks après événement
  existants ne remplacent pas une étape de décision avant sa réalisation.
  **Acceptation :** cas abondant et limité, conservation du carbone, état cohérent
  et maintien du comportement du mode historique. La croissance radiale actuelle
  par allométrie de conduction ne vaut pas modèle de demande en carbone.
- [ ] **COUP-3 — fermer le cycle dynamique complet (P1 ; après COUP-2).**
  Initialiser les nouveaux organes, gérer expansion et abscission, reconstruire
  la géométrie et actualiser scène lumineuse/propriétaires ; faire fonctionner
  photosynthèse et allocation sur plusieurs pas et plusieurs plantes.
  **Acceptation :** identités et couverture exactes, conversions explicites
  (cm/m, aire radiative/botanique, flux/intégrales), nouveaux organes initialisés,
  organes supprimés nettoyés, historique conservé et bilan conservé. Tester des
  plantes sources ayant les mêmes IDs MTG bruts et un rejeu déterministe.
  Préciser les coûts/réserves
  inclus ou exclus ; la calibration physiologique reste une validation distincte.
- [ ] **COUP-4 — étendre les effets environnementaux (P2 ; après COUP-3).**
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
- [ ] **COUP-6 — vérifier les contrats à travers les wrappers (P1 ; avant
  COUP-2).** L'audit statique de `SwitchingModel` ne trouve pas de délégation
  `variable_contracts_`, malgré celle des ports et traits. Vérifier ce point
  sur l'environnement retenu avant de conclure à un défaut puis corriger si nécessaire.
  **Acceptation :** contrats d'entrée/sortie préservés pour un modèle enveloppé,
  rejet d'une variante ou connexion incompatible et politiques d'exécution inchangées.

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
du commit de référence ci-dessus. Une sauvegarde compacte des neuf originaux,
y compris le plan interactif auparavant non suivi, est conservée hors du
repository AMAPSim.jl ; elle ne constitue pas une seconde feuille de route.
