# Extract bounded unit programs from the native planner, never realized trees.
module HistoricalProfile
import AMAPSim
const A = AMAPSim
import SHA
import ..Historical as H
import ..NativeAMAP as Native
const Engine = Native.NativeAMAPScientificCore
const FCONV = Native.NativeAMAPLegacyParameters.DEGREE_TO_RADIAN
const RandomLP64 = Native.NativeAMAPLegacyRNG
const val = A.valueat
include("profiles.jl")

function unit_plan(p, age, interval, leaf)
    rng = RandomLP64.UniformTape(fill(0.0, 4))
    state = Engine.initialize_apical(p, rng, age + 1)
    @assert rng.draws == 2 && state.time_per_test == (leaf ? 1/9999 : interval)
    zones = Int[]
    while true
        plan = Engine.apical_test!(state, p, rng, state.next_time)
        @assert plan.realized && plan.creates_site && !plan.bud_died && plan.cycle_tail_test_count == 0
        push!(zones, plan.branching_zone_index)
        plan.growth_unit_ended && break
    end
    @assert state.vigor.reference_age == age + 1 && length(zones) <= 40
    probability = 1.0
    if rng.draws == 4
        # A single preformed test followed by the normal residence draw.
        @assert state.ended && zones == [1]
        probability = val(p.axis.growth.first_cycle_preformed_elongation_probability, age)
        @assert 0 < probability < 1
    else
        @assert rng.draws == 3
    end
    # Each supported growth unit advances reference age by one. Both
    # limits are sampled once, on initialization of the axis.
    lifetime = max(1, min(state.maximum_growth_unit_count, Int(state.maximum_reference_age) - age))
    @assert state.ended == (lifetime == 1)
    return zones, lifetime, probability
end

const DISABLED = (initial=1., stay0=1., stay1=0., child=0)
function scan(p, age, zone_id, lane, i, n, occurrence)
    occurrence == 0 && return DISABLED
    lp = p.lateral_productions[lane]
    zone = lp.zones[zone_id]
    position = lane == 1 ? n-i : i-1
    probability(k) = val(getproperty(zone.branching, k), age, position)
    initial = probability(:delayed_initial_state_0_probability)
    stay0 = probability(:delayed_state_0_stay_probability)
    stay1 = probability(:delayed_state_1_stay_probability)
    @assert val(zone.branching.immediate_initial_probability, age, i-1) == 0
    @assert initial + probability(:delayed_initial_state_1_probability) >= 1
    @assert stay0 + probability(:delayed_state_0_to_1_probability) >= 1
    @assert stay1 + probability(:delayed_state_1_to_0_probability) >= 1
    # An empty tape also verifies that the jump consumes no random draws.
    child = A.sample_delayed_branch_initialization(RandomLP64.UniformTape(Float64[]),
        zone, p.axis.growth, age, position, A.DelayedType1; current_reference_age=age+1)
    @assert child.rhythm == 1
    return (; initial, stay0, stay1, child=Int(child.physiological_age)-1)
end

function profile(spec)
    file = joinpath(FIXTURES,spec.file)
    bytes2hex(SHA.sha256(read(file))) == spec.sha ||
        error("Recheck the bounded profile against the new input: $(spec.file)")
    params = A.read_parameters(file)
    # These two archived LP64 tables store lateral phases in Float64
    # using the historical factor. Other geometry angles come from the
    # independent Float32 importer below.
    for lp in params.lateral_productions
        law = lp.global_parameters
        for angle in (law.phyllotaxy_angle, law.axillary_phase_angle)
            angle.values .= angle.source_values .* FCONV
        end
    end
    model = Native.NativeModel(params)
    p = model.plant.parameters
    g = model.geometry_parameters.axis.geometry
    topology = p.axis.topology
    productions = p.lateral_productions
    leaves = last(productions)
    phase = first(productions).global_parameters
    order = val(topology.maximum_branching_order_nature_zero, 0)
    interval = Engine.initialize_apical(p, RandomLP64.UniformTape([.5,.5]),1).time_per_test
    @assert 2 <= length(productions) <= 3
    @assert val(topology.pruning_lag_after_axis_end, spec.leaf) == 1
    prefix = (; stages=spec.stages, max_order=order, interval, leaf_age=spec.leaf)
    @assert keys(prefix) == keys(H.PROFILE)
    table = vcat(Float64[values(prefix)...], zeros(Float64, spec.leaf+1))
    # A delayed child starts in the following season. Enumerate only ages
    # reachable with at least one season remaining, including terminal units.
    pending = Dict(0 => spec.stages, spec.leaf => 1)
    seen = Set{Int}()
    while !isempty(pending)
        age = minimum(keys(pending))
        remaining = pop!(pending, age)
        age in seen && continue
        push!(seen, age)
        leaf = age == spec.leaf
        zones, lifetime, elongation = unit_plan(p,age,interval,leaf)
        n = length(zones)
        @assert val(topology.maximum_branching_order_nature_zero,age) == order
        @assert val(g.length_variation_ratio,age) == 1 && val(g.conicity,age) == 0
        @assert val(g.diameter_variation_lag,age) == val(g.insertion_angle_variation_lag,age) == 0
        # Insertion mode is read at the axis's initial age, never at renewal.
        for (index, lp) in enumerate(productions)
            law = lp.global_parameters
            @assert val(law.phyllotaxy_angle,age+1) == val(phase.phyllotaxy_angle,age+1)
            @assert val(law.axillary_phase_angle,age) == val(phase.axillary_phase_angle,age)
            @assert val(law.axillary_count,age) == 1
            index == length(productions) && continue
            @assert val(law.delayed_branch_counting_direction,age) == val(law.delayed_branch_strength_direction,age) == (index == 1)
        end
        occurrence = val(phase.axillary_probability,age)
        secondary = length(productions) == 3 ? val(productions[2].global_parameters.axillary_probability,age) : 0.
        lag = val(topology.pruning_lag_after_axis_end,age)
        @assert 0 <= occurrence <= 1 && 0 <= secondary <= 1
        @assert lifetime > 1 || lag >= 1
        @assert elongation == 1 || occurrence == secondary == 0
        table[length(H.PROFILE)+age+1] = length(table)
        header = (; count=n, occurrence, length=val(g.initial_organ_length,age),
            diameter=val(g.initial_organ_diameter,age), thickening=val(g.diameter_variation_ratio,age),
            thickening_zone=val(g.diameter_variation_zone,age), angle=val(g.initial_organ_insertion_angle,age),
            angle_ratio=val(g.insertion_angle_variation_ratio,age), angle_zone=val(g.insertion_angle_variation_zone,age),
            young=val(g.young_modulus,age), noise=val(g.geometric_randomness_ratio,age),
            straightening=val(g.straightening_angle,age), terminal_zone=val(g.straightening_zone,age),
            inflexion=val(g.bending_force_location_ratio,age+1), divergence=val(phase.phyllotaxy_angle,age+1),
            phase=val(phase.axillary_phase_angle,age), bend=val(g.organ_bending_angle,age), lifetime, lag,
            elongation, secondary)
        @assert keys(header) == keys(H.UNIT)
        append!(table,values(header))
        for i in eachindex(zones)
            zone = leaves.zones[zones[i]]
            emit = !leaf && A.is_immediate_production_position(leaves,age,i-1) &&
                   val(leaves.global_parameters.axillary_probability,age) == 1 &&
                   val(zone.branching.immediate_initial_probability,age,i-1) == 1
            pos = val(g.geometry_counting_direction,age) == 0 ? i-1 : n-i
            site = (leaf=emit, ratio=val(g.initial_length_ratio_along_growth_unit,age,pos))
            @assert keys(site) == keys(H.SITE)
            append!(table,values(site))
            for (lane,probability) in enumerate((occurrence,secondary))
                s = scan(p,age,zones[i],lane,i,n,probability)
                @assert keys(s) == keys(H.SCAN)
                append!(table,values(s))
                if remaining > 1 && probability > 0 && (s.initial < 1 || s.stay0 < 1)
                    @assert val(g.insertion_type,s.child) == 1
                    pending[s.child] = max(get(pending,s.child,0), remaining-1)
                end
            end
        end
        if remaining > 1 && lifetime > 1
            pending[age+1] = max(get(pending,age+1,0), remaining-1)
        end
    end
    function drawing(age, kind)
        d = A._drawing_at_age(params, age)
        @assert d.kind === kind && (kind != :leaf || val(g.insertion_type,age)==6)
        return (; age, name=d.name)
    end
    result = (; name=spec.name, stages=spec.stages, table, leaf=drawing(spec.leaf,:leaf),
              flower=isnothing(spec.flower) ? nothing : drawing(spec.flower,:flower))
    spec.name == "rauh" || return result

    # Export zero-based offsets for the browser from the kernel's own layout.
    # Only the two nonzero steps of the branches production are adjustable.
    probability = first(params.lateral_productions).global_parameters.axillary_probability
    @assert probability.positions == [0, 70, 75] && probability.values == [1, 1, 0]
    branching = [H.unit(table,age) + H.UNIT.occurrence - 1 for age in sort!(collect(seen))
                 if val(probability,age) == 1]
    leafAngle = H.unit(table,spec.leaf) + H.UNIT.angle - 1
    radiansPerDegree = Float64(Float32(FCONV))
    @assert table[leafAngle+1] == Float32(45 * radiansPerDegree)
    return (; result..., controls=(; branching, leafAngle, radiansPerDegree))
end
end
