# CHANGELOG

All notable changes to this project will be documented in this file.

The format is based on [Keep a Changelog],
and this project adheres to [Semantic Versioning].

## [Unreleased]

### Added

- Complete reader, validator, provenance model, and canonical writer for
  version-2 AMAPSim `.fpa` parameter files.
- Explicit stochastic kernels and stable per-plant bud event queues.
- PlantSimEngine-backed initial proleptic dormancy, apical development,
  mortality, all source-activated lateral-production modes, reiteration order,
  and natural pruning.
- Dynamic MultiScaleTreeGraph topology with PlantSimEngine lifecycle
  synchronization and coordinated multi-plant event ordering.
- PlantGeom reconstruction for implemented internode dimensions, phyllotaxy,
  branch insertion, planar sympodial orientation, and positive-probability
  sympody in either the current local frame or the reference's fixed
  near-vertical world-axis mode.
- Pure source-faithful multi-internode mechanical-bending initialization,
  per-internode flexion/reversal, terminal straightening, and signed
  one-internode flexion kernels.
- Parameter-aware sequential mechanical bending during PlantGeom
  reconstruction, with persisted internode rotations and repeatable lateral
  Young-modulus draws for parameter-free MTG reconstruction.
- Source insertion-mode-1 geometric randomization, with one persisted axis draw
  shared by insertion angle, phyllotaxy, and the lateral Young-modulus
  multiplier, plus straight insertion mode 3, world-up secondary-axis mode 6,
  and deterministic parameter-free reconstruction for all three modes.
- Absolute-gravity insertion mode 4 and random-absolute insertion mode 7,
  using PlantGeom's validated generic frame hook and persisted complete frame
  vectors for deterministic parameter-free reconstruction.
- Pure source formulas for mode-2 higher-order phyllotaxy, mode-5 nonlinear
  pseudo-plagiotropy compression, and mode-7 absolute random angles, separated
  from the still-deferred live frame conventions of modes 2 and 5.
- Light-directed insertion mode 8 with an explicit reconstruction-time light
  vector, source-threshold projection behavior, and persisted light and frame
  attributes for parameter-free reconstruction.
- Source-ordered ended-axis geometry projection against the internal output
  clock, refreshing dimension and terminal-straightening attributes without
  adding botanical events or choosing public Time and stage semantics.
- MTG input and output, standalone embedded OPF 2.0 geometry interchange
  delegated to PlantGeom with centimetre-preserving coordinates,
  including multi-plant native scenes in one self-contained OPF,
  Tables-compatible event, structural, and reconstructed geometry-coordinate
  results, and deterministic TOML run manifests with opt-in legacy-compatible
  geometry envelopes.
- Optional Makie visualization through a package extension, with an isolated
  headless CairoMakie test environment.
- Hermetic package tests and an opt-in, provenance-preserving legacy reference
  capture testbed with structural and tolerance-based geometry-envelope
  comparison.
- Maintained parameter-unit documentation covering centimetres, source-degree
  to normalized-radian conversion, physiological age, unresolved development
  time and mechanical units, and the current no-Unitful core boundary.
- Bonito v5 documentation rendering in the isolated docs environment, with
  pinned developed sibling packages and a CI static-export integrity check.

### Development status

- This is an unreleased implementation. The reference harness can compare
  opt-in tip-coordinate and top-diameter envelopes, while per-internode and
  mesh comparisons, insertion modes 2 and 5, and validation against promoted
  legacy fixtures remain incomplete.
- The high-level stage-based generation API and separate CLI are deferred until
  the public Time and stage semantics are selected.
- MTG is the complete architectural and restart-oriented interchange format;
  standalone OPF 2.0 is supported for embedded materialized geometry, including
  several plants in one native scene. OPS scene bundles and linked multi-file
  OPF packages remain deferred.
- Documentation uses Bonito 5.1.1 through `Bonito.DocumenterBonito()` in the
  docs environment only. The clean compatibility spike and full docs build use
  HTTP 2.6.1 with the recorded PlantSimEngine and PlantMeteo `main` revisions;
  interactive WGLMakie examples and their non-WebGL fallbacks remain pending.

<!-- Links -->

[keep a changelog]: https://keepachangelog.com/en/1.1.0/
[semantic versioning]: https://semver.org/spec/v2.0.0.html

<!-- Versions -->

[unreleased]: https://github.com/VEZY/AMAPSim.jl/commits/main
