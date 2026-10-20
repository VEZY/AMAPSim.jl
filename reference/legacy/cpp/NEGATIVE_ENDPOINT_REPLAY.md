# Resume authentic profiles after the residence endpoint correction

The historical `binodecf` requests one uniform even for the deterministic
negative-binomial endpoint `p=1`. Production `_vigor_residence` now calls the
private `_sample_legacy_shifted_count`: it validates and evaluates the existing
standard shifted sampler, then consumes that threshold for `n<0,p=1` under
`StandardSampling`. This applies to primary and lateral residence calls.
The public standard samplers, other shifted-count call sites and custom
policies retain their behavior. Probabilities merely rounding to one in
Float32 are outside this narrowly tested correction.

The original one-call fixtures remain immutable. Their current Julia audit
reports a matched checkpoint with one consumed uniform; this does not complete
initialization. A new independent source-built observer records subsequent
residences and actual bud dispatches in the authentic Rauh and Merisier FPAs.
The stage request is 1, seed 1, with simplification and geometry disabled.
The prescribed values are `[.25,.75,.125,.625]` repeated sixteen times. Native
C++ random generation is never used as a fallback.

`capture_negative_endpoint_replay.py` and `negative_endpoint_replay.hpp` are
separate from the historical capture tools. Their roles distinguish constructor
residence (4) and differentiation residence (5). They observe query and current
reference age separately; before attachment, growth-unit/cycle/test indices
are unavailable (`-1`). Source-local construction ordinals identify axes.
Record and strict replay run in separate processes with the same uniforms.

Capture failure is retained as failure: an exhausted tape, unfinished event
or unsupported stochastic law is not a completed plant. Offline audit tools
qualify only closed events, branches and completed residence calls, while
retaining the original raw suffix and process/harness status. Capture horizons
are bounded by 64 uniforms, 512 dispatches and a short process timeout.
Inputs, raw record/replay prefixes, manifests and expected projections are
bound by SHA-256 in `test/fixtures/negative_endpoint_replay/index.toml`.

`dev/residence_profile_replay.jl` invokes the real Julia initialization and
ordinary `ArchitectureDevelopment` event loop. Its RNG supplies a uniform only
inside the observed production residence call, after checking actual runtime
context against C++. Stream position, construction ordinals and successful
observations are copied with each transactional candidate; only the first
stop diagnostic is shared. Raw or unrelated stochastic requests stop explicitly.

The RNG's `before_copy` observer checks the last committed event and its
branches before the next candidate is created. It then checks the actual
pending actor and time. A final flush checks the last event at a horizon.
This preserves the ordinary engine's event order, including historical backward
time jumps; using the cross-plant coordinator would introduce its stricter
chronological contract. Shared semantic fields are compared directly; C++-only
fields remain explicitly outside the comparison. No geometry export is requested.

The first context, result, consumption, event, branch or pending-event mismatch
stops replay immediately. A matched bounded prefix, exhausted reference,
unsupported law and true divergence have distinct statuses. Reports retain
the consumed prefix and unused supplied suffix; they make no global parity
claim. Full private source, build, binary and process evidence stay outside Git
under the parent workspace's `archive/validation/negative-endpoint-replay-2026-10-20`.

Run Julia checks through Kaimon using the focused replay runner. Ordinary tests
consume frozen fixtures; they do not build C++ or run Docker. Tests also check
the public deterministic shortcuts, real RNG stream position, candidate-copy
isolation, input/reference identity and first-stop behavior. No statistical
ensemble is required for these deterministic comparisons.
