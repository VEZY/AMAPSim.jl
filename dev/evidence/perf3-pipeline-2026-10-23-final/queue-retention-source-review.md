# Independent bounded-queue retention source review

Date: 2026-10-23. Static source analysis only; no Julia process launched by this reviewer. The parent agent manages executable validation and its budget.

The full O2 run's first Rauh cycle reported both coordinate and owner vectors alive for evicted horizons 1.75 and 2.0. All other retired frames were collected; only 2.75 and 3.0 should remain in the two-frame logical history.

The original controller helper uses `push!(items, value)` followed by `popfirst!(items)` when capacity is exceeded. Installed Julia 1.13.1's `base/array.jl` implements this sequence with a moving logical reference into a backing Memory:

- Backing Memory capacity grows 0 -> 3 -> 9 for this queue (`overallocation`, lines 1089-1099).
- `_deletebeg!` clears the removed logical first slot, then advances the array reference (lines 1259-1277).
- `_growend_internal!` can recenter data within the same backing Memory (lines 1169-1189). It copies the live entries to an earlier offset but does not unset the vacated source slots in that in-place branch.
- The analogous in-place branch of `_growbeg_internal!` explicitly unsets vacated slots (lines 1124-1127), demonstrating the missing counterpart.

For the exact 13-frame sequence with a capacity of two, the offset arithmetic predicts the observed horizons:

1. Before pushing horizon 2.25, the logical frames 1.75 and 2.0 occupy backing slots 8 and 9, with logical offset 8 and backing length 9.
2. The next push requires slot 10, triggering in-place recentering. Slots 8/9 are copied to 1/2 and remain initialized in 8/9.
3. Subsequent pushes through horizon 3.0 only overwrite slots up to 6. Final logical frames 2.75/3.0 occupy slots 5/6; stale 1.75/2.0 remain at 8/9.

The parent agent's Kaimon-controlled synthetic queue probe confirms the exact pattern: after 13 pushes, the retained zero-based indices are `[7, 8, 11, 12]`, corresponding to horizons 1.75, 2.0, 2.75 and 3.0. Its actual process elapsed time is 4.661786916 s. The probe uses no GL or biological computation. Post-fix executable verification and repeated full validation remain the parent agent's responsibility.

A minimal controller-only remedy is to retain a stable vector length and offset once full: shift the `capacity - 1` live entries left and overwrite the last entry with the new value; otherwise use `push!`. This preserves chronological selection, capacity bounds and returned values. It changes no biological or geometry computation and avoids queue recentering entirely. Capacities are already restricted to 1:256, so bounded shifting is appropriate. The capacity-one path uses no shift.

Installed sources inspected:

- `/Users/rvezy/.julia/juliaup/julia-1.13.1+0.aarch64.apple.darwin14/share/julia/base/array.jl`
- `/Users/rvezy/.julia/juliaup/julia-1.13.1+0.aarch64.apple.darwin14/share/julia/base/genericmemory.jl`

SHA-256: `array.jl` = `7452476e6bd6152f0df52417fb469c29a319682b739bee8b22e85e3224ca28cb`; `genericmemory.jl` = `a73c0acda148643d65f373c65f8f1654b9811101423e0e657f76b038c2531972`.
