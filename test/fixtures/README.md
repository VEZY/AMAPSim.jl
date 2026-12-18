# Package reference fixtures

This directory contains small immutable inputs and expected outputs consumed by
the hermetic Julia package suite. It never invokes Docker, `gaspp`, AMAPStudio,
or the network.

`index.toml` is the package-test entry point. Each row pins one fixture
manifest by SHA-256. A fixture manifest then pins its parameter input and
normalized expected output, declares whether the case is synthetic or a
private reference, and records the comparison contract and provenance.

The first twelve bundles are deliberately small authored version-2 cases:

- `synthetic_unbranched_stage1` pins two apical events and a complete
  16-row scene topology without lateral production;
- `synthetic_immediate_stage1` forces one two-axis immediate whorl in its
  single parent event and pins the complete 20-row scene topology;
- `synthetic_delayed_stage1` forbids immediate branching, then forces two
  delayed axes at parent growth-unit completion and pins the complete 22-row
  scene topology;
- `synthetic_cycle_delayed_stage1` forces one axis at an internal cycle
  boundary in a three-event parent trace and pins the complete 24-row scene
  topology;
- `synthetic_traumatic_stage1` forces one axis during a fatal parent event
  and pins the complete 17-row scene topology;
- `synthetic_dormancy_stage3` pins a two-unit initial growth-unit dormancy,
  wake-up, two apical events, and the resulting 16-row scene topology;
- `synthetic_immediate_semimarkov_stage1` selects the immediate semi-Markov
  law, forces one two-axis whorl, and pins the complete 20-row scene topology;
- `synthetic_progressive_pruning_stage5` pins two growth-unit completions,
  two terminal growth-unit removals, total axis removal, and the final
  two-row scene/plant topology;
- `synthetic_failed_test_stage1` pins one unrealized private developmental
  test without a public phytomere or internode; the bud remains on the scaffold
  zone;
- `synthetic_death_total_pruning_stage1` pins deterministic apical mortality,
  a same-time total-pruning event, and complete removal of the dead axis;
- `synthetic_independent_two_plant_stage1` pins a complete two-plant shared
  scene, independently derived seeds, and per-plant equivalence with isolated
  runs after removing scene-global node identities;
- `synthetic_coupled_two_plant_stage1` pins five globally interleaved events
  and the observations made by a deterministic cross-plant modifier after each
  event. The modifier injects a target-plant event at legacy horizon 0.75,
  proving that an explicit PlantSimEngine hard call sees updated scene state
  before the coordinator selects the next event.

Each bundle also checks structural counts and per-plant floating-point length
of developed internodes only, explicitly excluding the parameter-derived runtime
scaffold, with an unchanged explicit tolerance. Normalization version 3 retains the explicit `missing` and `nothing`
representation and records canonical MTG v0.3 identities: realized units are
`Phytomer` nodes and failed attempts remain private. The test verifies
that the archived test-site fields are empty or zero and compares recorded
internode identities with the current `organ_id` for these woody examples. These are algorithmic
regressions, not biological validation or evidence of legacy-executable
parity. Every parameter file is a standalone copy so its bundle remains
self-contained; the hash in `fixture.toml` owns that copy independently of
examples elsewhere in the repository.

Expected files are evidence, not disposable test output. Package tests only
read them. To add or change a fixture:

1. prepare the input and expected result outside the test run;
2. review the case definition and expected values independently;
3. record input and expected-output hashes in `fixture.toml`;
4. record the fixture-manifest hash in `index.toml`;
5. submit the fixture or fixture update as a separate provenance change.

Never update an expected file merely to make a failure pass. A changed
expectation needs an explained scientific or implementation reason and a new
review of every affected hash.

Run the standalone ledger check without loading AMAPSim:

```sh
julia --project=test test/fixture_integrity.jl check
```

The reusable core workflow writes a complete SHA-256 snapshot before
`Pkg.test()`, verifies the same snapshot afterward, and uploads it together
with the resolved manifest status as a CI artifact for each Julia-version job.
The snapshot must live outside
`test/fixtures/`; the verifier refuses to publish generated evidence inside
the immutable fixture tree.
