# [Sampling and bud events](@id stochastic-events)

```@meta
CurrentModule = AMAPSim
```

AMAPSim keeps stochastic choices and event scheduling explicit. Botanical
kernels receive a random-number generator, while every plant will own its own
generator and event queue at the orchestration layer.

## Standard sampling

[`StandardSampling`](@ref) delegates established Bernoulli, binomial,
negative-binomial, and categorical laws to Distributions.jl. The wrapper
functions validate their inputs and handle deterministic boundary cases without
advancing the random stream.

```@example stochastic
using AMAPSim
using AMAPSim.Modeling
using Random

rng = Xoshiro(42)

occurs = sample_bernoulli(rng, 0.4)
realized = sample_binomial(rng, 12, 0.6)
failures = sample_negative_binomial(rng, 3, 0.75)
category = sample_categorical(rng, [1, 2, 1])

(; occurs, realized, failures, category)
```

`sample_negative_binomial` returns failures before the requested number of
successes. `sample_categorical` accepts non-negative weights and returns a
one-based index. Simulation code should retain its RNG, seed, Julia version, and
manifest as provenance; StableRNGs is used only by package tests.

An exact `LegacySampling` policy is intentionally absent. It will be added only
if reference validation establishes a need for same-seed C++ trace parity.

## Stable event queue

[`BudEventQueue`](@ref) uses DataStructures.jl for heap mechanics and AMAPSim
for event semantics. Events are ordered by
`(time, legacy_priority, sequence)`, so equal-time ties never depend on the
container's undocumented stability. This is the default public
`ordering=:insertion` policy.

Generated architecture models use `BudEventQueue{T}(ordering=:legacy)`. This
policy follows the historical C++ scheduler: increasing time, decreasing
numeric priority, then decreasing persistent bud process ID. A process keeps
its ID when its bud changes action or schedules another event. Equal keys for
the same process use the newest insertion first. Bud node IDs do not determine
process order; the process ID is allocated when a bud is first scheduled.

```@example stochastic
queue = BudEventQueue{Float64}()

growth = schedule_event!(queue, 10, 2.0, :growth; legacy_priority=1)
branch = schedule_event!(queue, 10, 2.0, :branching; legacy_priority=2)

next_event = peek_event(queue)
reschedule_event!(queue, branch, 1.5)
cancel_event!(queue, growth)
processed = pop_event!(queue)

(;
    initially_next=next_event.process,
    processed=processed.process,
    empty=isempty(queue),
)
```

Scheduling returns an [`EventID`](@ref) that remains stable across
rescheduling. Cancellation is idempotent and returns `nothing` for an unknown
or already removed ID. Rescheduling preserves the event identity and process,
but gives the event a new sequence number. Insertion queues put it at the end
of a tie; legacy queues preserve process precedence before considering that
sequence number.

The queue's time type is deliberately explicit and generic over `Real`. This is
the representation of AMAPSim's legacy virtual developmental coordinate, not a
requirement that it be `Float64` and not an assignment of a physical-time unit.
