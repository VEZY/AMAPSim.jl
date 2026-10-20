# PAR-3 — microplante à un tirage partagé

Le prototype exécute une vraie microplante, à l'horizon 1, avec une seule
Bernoulli de survie de probabilité 0,5. Toutes les autres probabilités sont
déterministes. Le C++ et Julia lisent les mêmes fichiers de cinq octets :
`0.25\n` et `0.75\n`. Il n'y a ni géométrie, ni ensemble statistique.

| Tirage | Résultat Bernoulli C++ / Julia | Bourgeon après croissance | Entre-nœuds réalisés |
| --- | --- | --- | --- |
| 0,25 | 1 / 1 | vivant / vivant | 1 / 1 |
| 0,75 | 0 / 0 | mort / mort | 1 / 1 |

La croissance précède le test de mortalité : la mort du bourgeon n'efface pas
l'entre-nœud déjà réalisé. Les deux cas ont un événement, à t=1, et consomment
exactement une valeur.

## Implémentation

`rng_factory(seed)` est optionnel dans `build_model` et `generate_plant`.
Il intervient avant l'initialisation botanique ; le défaut reste `Xoshiro(seed)`.
Le [rejeu Julia](../../deterministic_replay.jl) autorise la Bernoulli déclarée,
refuse les tirages manquants ou restants et conserve un curseur indépendant
lorsque le runtime copie le RNG pour un événement.

Le [producteur C++](../../../reference/legacy/cpp/REPLAY.md) instrumente une
copie de la source historique. Il observe la valeur uniforme et le résultat de
la vraie fonction Bernoulli, puis contrôle la consommation complète. Les
[fichiers de référence](../../../test/fixtures/deterministic_replay/index.toml)
proviennent exclusivement de ces deux captures C++, avec empreintes de la source,
du compilateur, du binaire, de l'entrée, des tirages et des sorties brutes.

Les tests Julia lisent les fichiers de tirages conservés et comparent décisions,
événements et comptes botaniques aux observations C++. Les tests courants
ne démarrent ni Docker ni compilation C++.

## Validation et coût

Le passage ciblé Kaimon passe **333 assertions en 18,1 secondes**, hors démarrage
Julia et chargement des dépendances : 244 pour le rejeu et 89 pour les
régressions du contrat retiré. Les contrôles hors ligne du producteur C++
passent 5 tests ; les 6 contrôles isolés du header passent également.
Aucune nouvelle suite complète du package n'est revendiquée.

Le [reçu](validation.json) identifie les fichiers testés, l'environnement Kaimon,
le résultat et le temps du passage retenu. Le [journal](tests.log) distingue le
chargement des dépendances du temps des tests. Le premier passage de développement
dans le REPL avec compilation normale a été interrompu et n'est pas utilisé
comme validation ; le passage final utilise un sous-processus Kaimon avec
`--compile=min -O0` et un plafond de deux minutes.

Le point d'entrée [run_deterministic_replay_tests.jl](../../run_deterministic_replay_tests.jl)
copie les deux fichiers de tests à l'identique dans un dossier temporaire pour
éviter la découverte de tous les sources/exemples du dépôt. Le package chargé,
le projet de tests et les entrées restent ceux du vrai checkout. Lancer ce
script dans un sous-processus créé depuis Kaimon, avec le projet `test` et les
options `--startup-file=no --compile=min -O0`.

La légère évolution des sources invalide volontairement le protocole statistique
retiré, qui pinne les anciennes sources. Ses tests de contrat utilisent désormais
un miroir temporaire explicitement synthétique ; les vrais protocoles et reçus
ne sont pas repinnés. Un test vérifie que les nouvelles sources sont bien refusées
par les anciens pins.

## Périmètre démontré

Le prototype valide ces deux transitions avec une Bernoulli à 0,5 et les valeurs
exactement représentables 0,25/0,75. Ce n'est pas un échantillonneur compatible
C++ général : les seuils, la précision et les transformations des autres lois
restent à traiter séparément. La source C++ recompilée n'est pas identifiée au
binaire historique archivé. Les anciens fichiers de référence restent inchangés.
