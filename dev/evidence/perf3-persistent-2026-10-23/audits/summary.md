# Persistent geometry view: short paired gate

Audit **passed**: 1855 checks; all attempted children 153.710/240 s; 0 failed child attempts.

One priming and two warm transitions per accepted profile, 2.0 → 2.25. Each frame matches complete recorded attributes/geometry/meshes and full serialized geometry RNG; architecture RNG is frozen provenance. No biological simulation runs in this gate.

Full and persistent paths use ordinary merged materialization. Constructor cost is charged in the startup-inclusive sum of the two measured frame totals. Input copies and exact diagnostics are excluded. Positive paired changes increase cost. Percentages are medians of individual paired changes, which can differ from percentages calculated from pooled medians. This is a cheap rejection gate, not statistical performance validation.

## Rauh

| Profile / stage | Full median ms | Persistent median ms | Paired time change | Paired byte change | Faster / equal / slower |
| --- | ---: | ---: | ---: | ---: | ---: |
| rauh / 2.0 geometry | 10.082 | 9.635 | -4.431% | -3.131% | 2 / 0 / 0 |
| rauh / 2.0 materialization | 0.404 | 0.383 | -5.180% | +0.000% | 2 / 0 / 0 |
| rauh / 2.0 frame_total | 10.487 | 10.018 | -4.461% | -2.534% | 2 / 0 / 0 |
| rauh / 2.25 geometry | 32.710 | 30.724 | -6.018% | -4.381% | 2 / 0 / 0 |
| rauh / 2.25 materialization | 1.351 | 1.389 | +3.613% | +0.000% | 1 / 0 / 1 |
| rauh / 2.25 frame_total | 34.062 | 32.114 | -5.649% | -3.534% | 2 / 0 / 0 |
| rauh / constructor | 0.000 | 0.012 | — | — | — |
| rauh / startup-inclusive two-frame sum | 44.549 | 42.144 | -5.366% | -3.286% | 2 / 0 / 0 |

**rauh: strict performance gate passed.** 6 exact frame pairs; 24 warm phase records and 4 warm constructor records have zero compile/recompile counters.
- Warm cycle 1: target time/bytes ratios 0.9162/0.9552; startup-inclusive time/bytes ratios 0.9277/0.9600.
- Warm cycle 2: target time/bytes ratios 0.9709/0.9741; startup-inclusive time/bytes ratios 0.9650/0.9743.

## Merisier

| Profile / stage | Full median ms | Persistent median ms | Paired time change | Paired byte change | Faster / equal / slower |
| --- | ---: | ---: | ---: | ---: | ---: |
| merisier / 2.0 geometry | 2.466 | 2.374 | -3.724% | -3.232% | 2 / 0 / 0 |
| merisier / 2.0 materialization | 0.103 | 0.098 | -5.163% | +0.000% | 2 / 0 / 0 |
| merisier / 2.0 frame_total | 2.570 | 2.472 | -3.781% | -2.610% | 2 / 0 / 0 |
| merisier / 2.25 geometry | 8.639 | 7.998 | -7.427% | -4.499% | 2 / 0 / 0 |
| merisier / 2.25 materialization | 0.326 | 0.308 | -5.281% | +0.000% | 2 / 0 / 0 |
| merisier / 2.25 frame_total | 8.966 | 8.307 | -7.350% | -3.640% | 2 / 0 / 0 |
| merisier / constructor | 0.000 | 0.009 | — | — | — |
| merisier / startup-inclusive two-frame sum | 11.536 | 10.788 | -6.484% | -3.422% | 2 / 0 / 0 |

**merisier: strict performance gate passed.** 6 exact frame pairs; 24 warm phase records and 4 warm constructor records have zero compile/recompile counters.
- Warm cycle 1: target time/bytes ratios 0.9260/0.9636; startup-inclusive time/bytes ratios 0.9381/0.9657.
- Warm cycle 2: target time/bytes ratios 0.9270/0.9636; startup-inclusive time/bytes ratios 0.9322/0.9658.

Constructor relative changes/counts are omitted because the full-path constructor is a no-op; the measured absolute persistent constructor cost remains charged in the startup-inclusive sum.

Merisier status: `run`.

All child attempts and incomplete/failed reports remain listed in audit.json; accepted report paths bind normal-exit process receipts. Source nodes collect with the populated private view retained. Reachable buffer sizes and before/after source hashes remain in the raw reports. Rendering/FPS, longer-term memory behavior and general geometry support are outside this gate.
