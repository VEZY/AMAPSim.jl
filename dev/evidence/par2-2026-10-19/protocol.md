# PAR-2 mechanism comparison protocol

Baseline: 28a0385, 19 October 2026. Scope: authored algorithmic inputs,
independent observations from historical C++ source and an archived gaspp
cross-check. No species calibration or same-seed stochastic identity claim.

Cases: unbranched baseline, initial dormancy, immediate whorl, delayed whorl,
bud mortality, total/progressive pruning, and elementary geometry.
Existing twelve synthetic fixture expectations are not C++ evidence and remain
unchanged. New expectations must be extracted only from C++ raw captures.

Before comparison:
- Capture the exact same input/horizon/seed twice in fresh C++ processes.
- Pin input, source/build/instrumentation, binary, capture and extractor hashes.
- Keep source compatibility patches distinct from observer instrumentation.
- Preserve event order and exact discrete states/counts/branch identity where
  actually observed; do not infer branch mechanism from final export topology.
- Use strict matched horizons; retain death, wake-up and pruning transitions.
- Pass topology simplification -S0 and geometry simplification -s0 explicitly
  to source-built gaspp; its default topology mode is simplified.
- Keep source-built C++ provenance distinct from the archived binary; its
  matching source revision is unknown. A build of one is not a build of both.
- Compare explicit coordinates, lengths and diameters in native legacy model length
  units using absolute tolerance 1e-7 (no implicit unit conversion) and relative tolerance 1e-12. This
  accommodates single precision legacy parameter storage and double precision
  Julia arithmetic on tiny fixtures; no whole-plant/species tolerance follows.
- Archived writer coordinates have fewer printed digits: retain that raw
  precision limit separately from instrumented full-precision observations.
- Where active choices are fully deterministic, test a second seed separately;
  do not generalize this to arbitrary stochastic C++/Julia sequences.
- Missing/extra events/organs and unavailable observations remain explicit.
  A scalar tolerance cannot accept a missing event or organ.

Ordinary Julia tests consume compact committed numeric reference data, with no
C++ compiler, Docker, legacy installation or capture-regeneration requirement.
Fixture provenance/tamper checks are separate from biological comparisons.
