# PAR-3 — évaluateur d’incertitude et proposition de campagne

Ce lot implémente un évaluateur **hors ligne**, sur des observations déjà extraites. Aucun modèle AMAPSim, aucune calibration et aucun holdout Rauh/Merisier n’a été lancé pour ce lot. La parité de distributions reste à établir.

## Ce qui est implémenté

Le [noyau Julia](../../distribution_uncertainty.jl) compare deux échantillons non appariés :

- deux contrastes de Welch pour l’équivalence du rapport des moyennes, avec une variance et des degrés de liberté propres à chaque borne ;
- distance exacte entre CDF empiriques, puis deux bandes DKW marginales réunies par une borne d’union ;
- inversion des bandes CDF par l’inverse empirique gauche (type 1), puis bornes sur les rapports des quantiles.

Les marges sont des critères d’ingénierie proposés, sans calibration sur des résultats Rauh/Merisier. Le résultat reste inconclusif si les effectifs sont insuffisants, si les dénominateurs sont indéfinis, si une queue n’a pas de borne finie, si les deux échantillons constants donnent une erreur standard nulle, ou si les hypothèses d’échantillonnage ne sont pas confirmées. Une déclaration explicite est nécessaire pour les hypothèses iid et d’indépendance des flux ; des entiers de graines différents ne les prouvent pas.

Les valeurs négatives, manquantes, non finies ou perdant leur identité après conversion en Float64 sont refusées. Les tests comprennent des échantillons constants distincts, dont le calcul naïf de variance peut créer une fausse équivalence par arrondi.

L’[adaptateur](../../evaluate_distribution_validation.jl) sélectionne une partition avant d’ouvrir les observations et vérifie les identités, graines prévues, captures techniques et reçus hachés. Les répétitions techniques ne contribuent pas à N. Son [contrat d’entrée](adapter-schema.md) décrit ses contrôles et les responsabilités restantes du producteur amont. L’extraction des sorties brutes réelles reste à implémenter/pinner ; un champ « validé » isolé ne suffit pas à admettre une cohorte.

## Validation

La validation Kaimon finale passe **424 assertions ciblées**, sans échec :

- 285 pour le noyau, avec [reçu](core-test-receipt.toml) et [journal](core-tests.log) ;
- 58 pour l'admission des cohortes et 81 régressions de préparation, avec [reçu](cohort-test-receipt.toml) et [journal](cohort-tests.log).

Les fichiers testés sont restés inchangés pendant ces passages. Le chemin du package chargé a été vérifié ; les processus contrôlés par Kaimon utilisent Julia 1.13.1 et le projet `test`, avec Distributions 0.25.132 et TestItemRunner 1.3.2. Aucune nouvelle suite complète du package n'est revendiquée.

Le schéma du protocole final réellement proposé a également été contrôlé via Kaimon. Une demande de holdout avec un index inexistant est refusée par la garde de phase, avant lecture de cet index ([reçu](proposal-schema-receipt.json)). Le [bilan de vérification](validation.json) conserve les empreintes et confirme la préservation des 38 fichiers de référence historiques, des 157 fichiers de mécanismes C++ et de la préparation précédente.

Les oracles Welch sont calculés indépendamment avec `stats::t.test` dans R sur des vecteurs fixés ; les rayons DKW et les cas de CDF/quantiles ont des résultats analytiques. Ni R ni Python ne sont une dépendance des tests Julia.

Les passages de développement rendus obsolètes par une correction de source ne constituent pas une validation du code final. Les reçus distinguent ces tentatives des passages terminés sur des fichiers inchangés.

## Décision proposée avant toute exécution

Le [protocole final proposé](../../../reference/legacy/distributions/final-proposal-v1/README.md) conserve séparément 32 plantes de calibration et 512 de holdout par profil et moteur, avec quatre listes de graines disjointes. Il fixe les sources, la projection, les observables, méthodes et règles de décision. `execution_allowed=false`, `freeze_allowed=false` et les hypothèses non confirmées restent explicites.

Le [budget détaillé](../../../reference/legacy/distributions/final-proposal-v1/budget.toml) distingue les deux étapes. La revue des marges, des hypothèses et des expositions de graines hors inventaire reste nécessaire. La première autorisation éventuelle doit porter sur la calibration seule ; une décision distincte doit précéder le holdout après recalage des coûts réels et gel d’un nouveau protocole.

| Étape proposée | Invocations avec répétitions | Sorties C++ brutes extrapolées | Durées séquentielles historiques extrapolées |
| --- | ---: | ---: | ---: |
| Calibration | 196 | 5,25 Go | 7,41 h |
| Holdout, après décision distincte | 3 076 | 83,98 Go | 113,09 h |
| Campagne complète | 3 272 | 89,23 Go | 120,51 h |

Les durées sont des sommes de temps écoulés historiques, sans mesure de puissance ni prévision de production. Le timer Julia `generate_plant`, en `--compile=yes -O0`, exclut notamment l'écriture des manifests et l'authentification. Recalage du pipeline complet, mémoire et nombre de workers restent nécessaires après une calibration autorisée.

La réservation proposée est de 12 Go pour la calibration et de 200 Go pour la campagne complète. L'instantané `df` local rapporte environ 90,1 Go disponibles ; il ne permet pas de réserver la campagne complète et peut changer. Un autre stockage ou une libération d'espace doit être décidé avant holdout. Aucun nettoyage supplémentaire n'est entrepris dans ce lot.

## Fondements des méthodes

Les tests d’équivalence exigent des bornes définies avant les observations ([Lakens, 2017](https://journals.sagepub.com/doi/10.1177/1948550617697177)). Les bornes CDF utilisent l’inégalité DKW marginale avec constante 2 ([Massart, 1990](https://doi.org/10.1214/aop/1176990746)) et une borne d’union entre moteurs. Elles évitent de supposer une constante à deux échantillons universellement valable en effectif fini ([Wei et Dudley](https://arxiv.org/abs/1107.5356)). La couverture est conjointe entre les deux moteurs pour une métrique ; elle n’est pas revendiquée simultanée sur toutes les métriques et profils.
