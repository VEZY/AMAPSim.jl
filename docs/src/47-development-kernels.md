# [Apical development kernels](@id development-kernels)

```@meta
CurrentModule = AMAPSim
```

The first botanical kernels expose the legacy growth-unit timing,
polycyclism, shifted-count, and vigor-transition equations as small functions.
They are independent from PlantSimEngine orchestration, so their botanical
semantics can be tested before they mutate a plant graph.

All curve positions in this layer use the normalized, zero-based reference age
defined by [`ParameterCurve`](@ref). Public inputs such as
`initial_vigor_state` accept a one-based physiological age and perform that
conversion explicitly.

## Growth-unit timing

[`growth_unit_timing`](@ref) reproduces the reference duration
`1 / rhythm / local_growth_rhythm`. It truncates the parameterized maximum
number of tests to an integer and divides the duration evenly between them.

```@example development-kernels
using AMAPSim
using AMAPSim.Modeling

constant_curve(value) = ParameterCurve([0.0], [value])

growth = ParameterGroup((;
    local_growth_rhythm=constant_curve(2.0),
    maximum_test_count=constant_curve(4.9),
))

growth_unit_timing(growth, 0.0; rhythm=0.5)
```

## Polycyclism

[`sample_polycyclism`](@ref) advances the two-state legacy automaton. The
previous state is `nothing` for the first growth unit, `false` for a
monocyclic growth unit, and `true` for a polycyclic one. A polycyclic result
then draws a cycle count from two through five.

```@example development-kernels
using Random

polycyclism = ParameterGroup((;
    initial_polycyclism_probability=constant_curve(0.0),
    remaining_monocyclic_probability=constant_curve(1.0),
    remaining_polycyclic_probability=constant_curve(1.0),
    two_cycle_probability=constant_curve(0.0),
    three_cycle_probability=constant_curve(1.0),
    four_cycle_probability=constant_curve(0.0),
))

sample_polycyclism(Xoshiro(42), polycyclism, 0.0)
```

The fifth-cycle probability is the remaining mass after the two-, three-, and
four-cycle probabilities. Invalid probability mass is rejected rather than
silently normalized.

## Cycle initialization

[`initialize_cycle`](@ref) selects the dedicated first-cycle, second-cycle, or
later-cycle parameter family. It samples whether the cycle has a neoformed
zone, then samples its preformed test and realized-product counts. These counts
retain their historical internode interpretation for compatible programs. For
cycles after the first, tests already completed in the growth unit reduce the
available count.

The sign of the neoformation parameter (`rtneon1`, `rtneon2`, `rtneona`)
selects the count distribution. For example, −3.1 selects a negative binomial
with shape 3.1 and requires a positive success probability. The historical
end-of-cycle mortality loop uses the signed sum, truncated to an integer.
There are no extra tests when the bound is at or below the completed count.

The returned [`CycleInitialization`](@ref) is a pure description. A later
event handler uses it to create zones, private developmental records, and
realized phytomeres. Keeping the sampling step independent makes its random
draw order and parameter routing directly testable.

For a neoformed zone, check `NeoformedTestResult.created_site` to see
whether a numerical test took place. If `realized` is true, the active
program's `organ_symbol` determines which organ grows at that site.

The C++ reference has a counterintuitive preformation cap: in some over-limit
cases, it replaces the distribution shift with the entire available count. The
Julia compatibility kernel preserves and tests this behavior. It is recorded
as legacy semantics rather than silently changed during the port.

[`sample_neoformed_test`](@ref) preserves the separate neoformed-zone draw
order. On entry, a nested shifted count may end the cycle without creating a
developmental attempt. A successful entry then realizes the current test as a
canonical phytomere and independently resamples the stopping count. Every
later test resamples that stopping count again. [`NeoformedTestResult`](@ref)
makes the no-test, unrealized-test, and realized-product outcomes explicit for
the graph-mutating event layer. The event uses the active program's
`organ_symbol` when it creates that product; the sampling kernel does not infer
identity from a legacy nature code.

## Shifted counts and vigor

[`sample_shifted_count`](@ref) is the standard-sampling equivalent of the
legacy `binodec` helper. A non-negative trial count selects the binomial law;
a negative count selects the negative-binomial law. The truncated shift is
added after sampling.

[`VigorState`](@ref) stores the current reference age, the reference age for
the next growth unit, and the remaining residence stock. [`advance_vigor`](@ref)
decrements that stock. At expiry, it samples a signed transition: positive
values are relative jumps, while negative values encode an absolute target as
`-jump - 1`. The target is clamped so vigor cannot rejuvenate.

These functions take an explicit random-number generator and use the same
[`AbstractSamplingPolicy`](@ref) boundary as the lower-level stochastic laws.
Deterministic branches do not advance the random stream. An exact legacy
random policy remains a later validation decision.

## Initial dormancy

[`sample_initial_dormancy`](@ref) implements the initial proleptic-delay code
that is active in the inspected C++ revision. It samples a bounded run of
growth-unit delays and then selects among positive binomial, zero-count
geometric, signed negative-binomial, or lag-only test
delay branches. [`InitialDormancy`](@ref) reports both delays, the immediate
death flag, and whether physiological age progresses during the growth-unit
delay.

When `rtproln = 0` and `rtprolp = 1`, the bud skips both delays and proceeds
to its first growth and survival test. In the archived DRP profiles, the
temporary death flag in `initProlepticSleep` is overwritten by `testBudDeath`
during the same event. The separate `0xffff` sentinel in the signed branch
still signals fatal dormancy.

The architecture model evaluates this law at each root or lateral bud's first
scheduled event. A positive growth-unit delay schedules one later wake event;
when aging is enabled, the vigor automaton advances once per sleeping growth
unit as in the source. Test delays are aggregated only for the non-aging,
no-growth-unit-sleep path used by `initProlepticSleep()`. Otherwise they remain
one queue event per test, preserving chronological interleaving and allowing
vigor and test timing to change at growth-unit boundaries. Fatal dormancy marks
the bud and its unsprouted axis dead and leaves no continuation event.

The signed `test_dormancy_trial_count` is intentionally retained by the
version-2 parser because its sign selects the stochastic law. The C++ negative
branch adds its lag once inside `binodec` and once again afterward; the
compatibility kernel preserves that behavior. In contrast, ordinary dormancy
inside later growth units is hard-coded active in this source revision, so no
inactive-growth-unit sampler is introduced for code that is not executed.

## Mortality position and survival

[`mortality_position`](@ref) converts the configured topology counting base
and unit into the zero-based basal position used by the survival surface. It
supports numerical developmental-test or realized-phytomer counts within the
current growth unit, growth cycle, or whole axis. Failed tests and cycle tails
therefore remain represented by the private ledger and scope counters without
public placeholder nodes. A selected completed count of zero yields position
`-1`.

[`sample_bud_survival`](@ref) evaluates the two-dimensional survival
probability at the current reference age and position. Position `-1` survives
without consuming randomness, exactly as in `testBudDeath`; ordinary positions
use the explicit RNG and sampling-policy boundary.

When a cycle has ended and mortality uses developmental-test positions,
[`sample_cycle_tail_mortality`](@ref) reproduces the reference tail loop. It
fills every remaining theoretical test position, samples successive survival
probabilities only until the first death, and reports both the filled and
actually sampled counts. Keeping this as a pure kernel lets the live topology
integration record the corresponding unrealized tails transactionally without
creating botanical MTG nodes.

## Progressive-pruning action

[`sample_progressive_pruning_step`](@ref) pins the time-independent action
selection used by `Bud::pruning`. Once a progressive-pruning event has been
scheduled, only the fractional part of the configured coefficient is used: it
is the probability of switching to total axis pruning; otherwise the terminal
growth unit is removed. An axis with no remaining growth unit switches to
total pruning without consuming randomness.

The live architecture applies the source scheduling gate after apical death or
normal axis completion. Total pruning is scheduled at the minimum applicable
lag; normal completion retains the historical `2e-6` offset. A positive
coefficient selects progressive pruning only when the next unit clock tick is
strictly earlier than total pruning. Each progressive event either removes the
terminal growth unit and every branch borne within it, then schedules the next
tick, or removes the complete axis. Whole-axis removal cancels every descendant
event and removes the corresponding PlantSimEngine objects, bud states, and MTG
subtree.

These values still use AMAPSim's internal scheduler type. Implementing the
source clock faithfully does not define a public calendar, thermal-time, or
stage API.
