# [Branching kernels](@id branching-kernels)

```@meta
CurrentModule = AMAPSim
```

The branching state machines are part of the explicit model-implementer
surface. Import them with `using AMAPSim.Modeling`; ordinary plant generation
needs only `using AMAPSim`.

AMAPSim implements its short branching processes directly rather than adding a
general Markov-chain dependency. The transition probabilities depend on the
bearer physiological age, topology position, lateral-production type, and
zone, while branch emission changes the MTG and event queue. Keeping these
small decisions explicit makes random-draw order and legacy differences
testable.

## Immediate Markov state

[`sample_immediate_markov_state`](@ref) advances the two-state immediate
branching process. With no previous state it uses the configured initial branch
probability. An unbranched position branches with one minus its stay
probability, while a branched position remains branched with its stay
probability. Deterministic zero and one probabilities do not consume the RNG.
The returned transition also records the current initial probability and
whether a change from the preceding position reset the state before sampling.

[`is_immediate_production_position`](@ref) applies the inclusive legacy basal
window after converting its one-based bounds to zero-based positions. An
apically counted production zone evaluates the current tip at every step;
[`is_outside_apical_production_window`](@ref) identifies earlier branches that
have moved beyond that floating window while limiting removal to the current
topology-counting scope.

[`advance_immediate_semimarkov_state`](@ref) carries the alternative model's
explicit state and remaining positional stock. At stock expiry the two states
alternate, sample the shifted residence law used by the source, add its
one-position offset, and cap residence at the next positional probability
control point. This makes residence and random consumption inspectable without
introducing a generic state-machine package.

[`is_immediate_state_reset_position`](@ref) reproduces the legacy reset scope.
The automaton restarts at the first test of each growth unit when topology is
growth-unit-counted, at the first test of each growth cycle when it is
cycle-counted, and only at the first test of the axis otherwise. The live model
applies the same reset to Markov state and semi-Markov residence stock before
evaluating the current position.

## Axillary whorls

[`sample_axillary_whorl`](@ref) samples each requested axillary slot
independently and returns its one-based slot index. Retaining slot identity is
necessary for stable branch indices and later whorl geometry; replacing this
step with only a binomial count would lose that information.

## Delayed Markov state

[`sample_delayed_markov_state`](@ref) implements the reference three-state
automaton directly. Its result always reports semantic probabilities in the
order unbranched, delayed type 1, delayed type 2, making the source transition
rows and residual probability explicit. Deterministic rows do not consume the
RNG. Scanning bearer positions and creating delayed child axes at a completed
growth unit remain orchestration steps.

[`sample_delayed_branch_initialization`](@ref) applies the separate type-1 and
type-2 jump, variation, and rhythm surfaces. It preserves absolute negative
jumps, the zero-jump reference-axis-progression rule, fallback to the bearer's
post-growth-unit vigor, and the source's `99999` inhibited-age sentinel.

[`sample_cycle_delayed_branch_initialization`](@ref) applies the distinct
cycle-delayed jump, variation, and rhythm surfaces. Its zero-jump fallback uses
the bearer reference age plus one without the ordinary delayed progression
test, matching the separate source branch.

[`sample_traumatic_branch_initialization`](@ref) uses the traumatic jump,
variation, and rhythm surfaces. It retains the reference-axis progression rule
for a zero jump and the ordinary delayed `99999` inhibition boundary at
physiological age one.

## Reiteration classification

[`reiteration_order`](@ref) applies the source classification after any branch
initializer has selected child vigor. A child at no more than the bearer
reference age plus two is reiterative. Its order increments the parent axis's
reiteration order and is rejected when that parent already reached the maximum
indexed by the axis's initial reference age. Non-reiterative children receive
order zero. The live immediate, ordinary delayed, cycle-delayed, and traumatic
paths perform this classification before sampling axillary slots, so an
inhibited whorl consumes no axillary RNG draws. Every realized axis stores its
result in the `ReiterationOrder` MTG attribute; the initial axis starts at zero.

[`advance_delayed_semimarkov_state`](@ref) implements the alternative
three-state process with explicit residence stock. On expiry it samples the
source transition row, selects the new state's shifted residence law, caps the
stock at the next positional stay-probability control point, and reports
whether the current position actually emits a type-1 or type-2 branch.

## Cycle-delayed Markov state

[`sample_cycle_delayed_markov_state`](@ref) implements the only cycle-delayed
path activated by the inspected source. Its two-state transition mirrors the
immediate process while using dedicated initial and stay-probability surfaces,
including the positional initial-probability reset. The legacy semi-Markov flag
for this mode is parsed but its call is commented out in the reference and is
therefore not invented in Julia.

At an internal cycle boundary, the architecture model scans the realized sites
of that cycle in the configured basal or apical direction. It resets the
cycle-delayed state for that scan, preserves occupied immediate sites, creates
functional child buds for emitted whorls, and schedules them at the source's
parent priority plus 11. A semi-Markov third flag leaves this path inactive,
matching the commented reference call.

## Traumatic Markov state

[`sample_traumatic_markov_state`](@ref) implements the two-state traumatic
transition used when a terminal bud death activates a lateral production. It
uses the traumatic initial and stay-probability surfaces and applies the same
positional initial-probability reset as the other two-state Markov processes.
Scanning the current growth unit and placing children at the source event time
remain orchestration steps.

[`advance_traumatic_semimarkov_state`](@ref) implements the alternative
two-state residence process. The pinned source stores a newly sampled branched
residence in a different member array, leaving the local traumatic stock equal
to one position. AMAPSim.jl preserves this observable behavior explicitly,
while unbranched residence and both control-point caps follow their configured
surfaces normally.

When a terminal bud dies and a lateral production enables bearing-axis death
influence, the live model scans the current growth unit before ordinary delayed
branching. The Markov path creates traumatic children only on unoccupied sites,
dates them at the parent bud's previous event time, and schedules their first
events at parent priority plus 11. Ordinary delayed branching can then process
the remaining unoccupied sites at the death event time, matching the inspected
source ordering.

The live semi-Markov flag uses the same death-time scan and scheduling path. In
accordance with the source, its first expired state becomes branched without
consulting the traumatic initial-probability surface, and its scan can add a
traumatic whorl to a site already occupied by an earlier branching mode.

## Child vigor and rhythm

[`sample_immediate_branch_initialization`](@ref) converts the immediate
branch's signed vigor-jump surface into both zero-based reference age and the
one-based physiological age stored on the MTG. Negative jumps are absolute;
non-negative jumps are constrained not to start below the bearer's current
vigor. A zero jump follows the reference fallback, including use of the
post-transition bearer vigor at a growth-unit boundary. The same kernel samples
the jump variation and reads the child rhythm without exposing either age
convention ambiguously to the topology layer.
