# Archived MTG projection controls

`index.toml` retains five deterministic observations from the independently
captured, authenticated archived C++ engine. The authored FPA inputs and
prospective amendment5 were committed and pushed in `503fd0d` before any capture.
The engine's source revision is unknown.

The shared `protocol`, `observations` and `provenance` tables pin repository
paths and SHA256 hashes. Each case provides its package-relative FPA path/hash,
stage/seed, frozen gate results, declared raw MTG classes, and counts of exported
rows. `global_counts` uses `P/B/U/C/Z/E`; `branch_orders[].counts` uses
`B/U/C/Z/E` and sums only rows owned by axes in that branching-order stratum.
A zero means no exported row. It does not mean no logical botanical container.

Each of the two `captures` records pins raw MTG, timestamp-only canonical MTG,
and capture-manifest hashes. Full captures and authenticated provenance remain
in the external `archive/validation/par3-projection-2026-10-19` directory; no raw
legacy assets are distributed in this fixture.

These expectations use no Julia outputs. They cover global C/Z masks and masks
influenced by filtered empty or Nature2 axes, with the exact limits recorded in
the public observations. Missing OPF GU records are not reconstructed. This is
not evidence of geometry parity, distribution equivalence or whole-model parity.
