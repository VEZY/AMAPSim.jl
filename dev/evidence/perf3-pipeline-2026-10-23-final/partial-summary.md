# Incomplete bounded O2 pipeline measurements

Status: failed. 36/78 frames; 21/48 positive-horizon warm frames. Error: `pipeline soft budget exhausted before frame`.

Actual cumulative child elapsed: 595.265820041 s /600 s. All children are stopped. This is not a completed pipeline validation.

| Process | Elapsed s | Exit | Signal | Timeout |
| --- | ---: | ---: | ---: | --- |
| figure-probe | 31.049255250 | 0 | 0 | False |
| full | 261.352929375 | 1 | 0 | False |
| history-probe | 4.661786916 | 0 | 0 | False |
| correction-smoke | 23.084242375 | 0 | 9 | True |
| final | 275.117606125 | 0 | 9 | True |

## Startup and first-use compilation

| Operation | Wall s | Compile s | Recompile s | Allocated MiB |
| --- | ---: | ---: | ---: | ---: |
| module_loading | 3.284110 | 0.186138 | 0.096483 | 198.728 |
| oracle_preparation | 24.893994 | 16.697634 | 0.000000 | 2909.315 |
| rauh:create_viewer | 50.003081 | 49.614207 | 5.181031 | 7084.067 |

Nested timers and compiler counters overlap; they must not be added or subtracted from wall time. Diagnostic/reference time remains outside frame timers.

## Observed positive-horizon warm frames

| Profile | Phase | n | Min ms | Median ms | p95 ms | Max ms | Median allocated MiB | Median allocations |
| --- | --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| rauh | complete measured frame | 21 | 17.845 | 48.915 | 267.152 | 404.395 | — | — |
| rauh | simulation | 21 | 0.073 | 6.675 | 172.705 | 323.843 | 12.973 | 43596 |
| rauh | snapshot_copy | 21 | 1.816 | 4.680 | 14.122 | 14.245 | 2.871 | 69821 |
| rauh | geometry | 21 | 1.735 | 10.352 | 39.993 | 41.153 | 9.374 | 144000 |
| rauh | mesh | 21 | 0.055 | 0.344 | 1.612 | 1.672 | 2.245 | 15015 |
| rauh | cpu_buffers | 21 | 0.002 | 0.013 | 0.088 | 0.102 | 0.274 | 16 |
| rauh | engine_call_including_nested_core_phases | 21 | 5.279 | 30.169 | 224.204 | 377.281 | 45.105 | 363135 |
| rauh | publication_call | 21 | 2.042 | 4.450 | 5.018 | 5.683 | 2.267 | 35762 |
| rauh | synchronized_render_and_readback | 21 | 9.643 | 13.479 | 42.532 | 45.534 | 0.726 | 8513 |

Render timing includes synchronization and CPU pixel readback; it is not pure GPU time. Descriptive timings cover an incomplete Rauh trajectory sample and cannot stand for the requested two-profile pilot.

## Available full-GC cycle observations

| Profile | Cycle | Current RSS MiB | GC live MiB | Controller MiB | Frames | Metrics | Collected retired pairs | Prior scene collected |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | --- |
| rauh | 0 | 1993.031 | 293.677 | 13.042 | 2 | 13 | 11 | True |
| rauh | 1 | 1991.516 | 294.942 | 13.042 | 2 | 13 | 11 | True |

Current RSS, Julia live heap and cumulative peak RSS are distinct. These observations include compiler/oracle fixtures and do not qualify VRAM or long-term leakage. Figure/Screen collectability was qualified by the separate replacement probe; the incomplete O2 driver did not reach its post-profile replacement or real controls probes.

Exact scientific checks cover only the observed rows. Architecture RNG is compared directly as complete serialized state. Actual capture geometry RNG remains internal; reference geometry RNG plus unchanged-source preceding104-pair qualification are separate evidence. No new Merisier frames or controls are claimed.
