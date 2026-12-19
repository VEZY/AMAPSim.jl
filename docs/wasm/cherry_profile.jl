# Extract the growth-unit laws, never a realized tree. This specialization
# applies only to the six integer horizons in the original merisier profile.
module CherryProfile
import AMAPSim as A
import SHA
import ..Cherry
import ..NativeAMAP as Native
const Engine = Native.NativeAMAPScientificCore
const RandomLP64 = Native.NativeAMAPLegacyRNG
const val = A.valueat
const FILE = joinpath(pkgdir(A), "test", "fixtures", "native_originals", "merisier.fpa")

# A unit has a deterministic number and sequence of preformed and neoformed
# sites. Native apical development still consumes a residence draw at its end.
function unit_zones(p, age)
    rng = RandomLP64.UniformTape(fill(0.5, 3))
    state = Engine.initialize_apical(p, rng, age + 1)
    @assert rng.draws == 2 && state.time_per_test == (age == 600 ? 1/9999 : 1/400)
    zones = Int[]
    while true
        plan = Engine.apical_test!(state, p, rng, state.next_time)
        @assert plan.realized && plan.creates_site && !plan.bud_died && plan.cycle_tail_test_count == 0
        push!(zones, plan.branching_zone_index)
        plan.growth_unit_ended && break
    end
    @assert rng.draws == 3 && state.vigor.reference_age == age + 1
    return zones
end

function site_laws(p, geometry, age, zones, i)
    lp, leaves = p.lateral_productions
    zone = lp.zones[zones[i]]
    position = length(zones) - i
    probability(k) = val(getproperty(zone.branching, k), age, position)
    initial = probability(:delayed_initial_state_0_probability)
    stay0 = probability(:delayed_state_0_stay_probability)
    stay1 = probability(:delayed_state_1_stay_probability)
    @assert val(zone.branching.immediate_initial_probability, age, i-1) == 0
    @assert initial + probability(:delayed_initial_state_1_probability) >= 1
    @assert stay0 + probability(:delayed_state_0_to_1_probability) >= 1
    @assert stay1 + probability(:delayed_state_1_to_0_probability) >= 1
    # In this file the type-1 jump, including any variation, is deterministic.
    child = A.sample_delayed_branch_initialization(RandomLP64.UniformTape(Float64[]),
        zone, p.axis.growth, age, position, A.DelayedType1; current_reference_age=age+1)
    @assert child.rhythm == 1
    leaf = age != 600 && A.is_immediate_production_position(leaves, age, i-1) &&
           val(leaves.global_parameters.axillary_probability, age) == 1
    ratio = val(geometry.initial_length_ratio_along_growth_unit, age, i-1)
    return (; initial, stay0, stay1, child=Int(child.physiological_age)-1, leaf, ratio)
end

function laws()
    # This bounded solver relies on the dormancy, vigor, unit timing,
    # pruning and branching conventions of this particular FPA.
    bytes2hex(SHA.sha256(read(FILE))) ==
        "052ed21866f4ee31e3126cf26c2db99d8d0d87fd75e9a190d14c9f05bf3591ce" ||
        error("Recheck the merisier specialization against the new input")
    model = Native.NativeModel(FILE)
    p = model.plant.parameters
    lp, leaves = p.lateral_productions
    g = model.geometry_parameters.axis.geometry
    phase = lp.global_parameters
    @assert val(phase.delayed_branch_counting_direction, 0) == 1
    @assert val(p.axis.topology.pruning_lag_after_axis_end, 600) == 1
    # Index the packed table by zero-based reference age. Each record
    # starts with a unit header, followed by one site record per node.
    table = zeros(Float64, Cherry.LEAF + 1)
    pending = Dict(0 => Cherry.MAX_STAGE, Cherry.LEAF => 1)
    seen = Set{Int}()
    while !isempty(pending)
        age = minimum(keys(pending))
        remaining = pop!(pending, age)
        age in seen && continue
        push!(seen, age)
        zones = unit_zones(p, age)
        n = length(zones)
        occurrence = val(phase.axillary_probability, age)
        @assert 0 <= occurrence < 1
        sites = [site_laws(p, g, age, zones, i) for i in 1:n]
        @assert n <= 40 && val(g.insertion_type, age) == (age == 600 ? 6 : 1)
        @assert val(g.length_variation_ratio, age) == 1 && val(g.conicity, age) == 0
        @assert val(g.diameter_variation_lag, age) == 0
        @assert val(phase.phyllotaxy_angle, age+1) == val(leaves.global_parameters.phyllotaxy_angle, age+1)
        @assert val(phase.axillary_phase_angle, age) == val(leaves.global_parameters.axillary_phase_angle, age)
        table[age+1] = length(table)
        header = (; count=n, occurrence, length=val(g.initial_organ_length, age),
            diameter=val(g.initial_organ_diameter, age), thickening=val(g.diameter_variation_ratio, age),
            thickening_zone=val(g.diameter_variation_zone, age), angle=val(g.initial_organ_insertion_angle, age),
            angle_ratio=val(g.insertion_angle_variation_ratio, age), angle_zone=val(g.insertion_angle_variation_zone, age),
            young=val(g.young_modulus, age), noise=val(g.geometric_randomness_ratio, age),
            straightening=val(g.straightening_angle, age), terminal_zone=val(g.straightening_zone, age),
            inflexion=val(g.bending_force_location_ratio, age+1), divergence=val(phase.phyllotaxy_angle, age+1),
            phase=val(phase.axillary_phase_angle, age))
        @assert keys(header) == keys(Cherry.UNIT) && keys(first(sites)) == keys(Cherry.SITE)
        append!(table, values(header))
        for s in sites
            append!(table, values(s))
        end
        if remaining > 1
            pending[age+1] = max(get(pending,age+1,0), remaining-1)
            if occurrence > 0
                for s in sites
                    pending[s.child] = max(get(pending,s.child,0), remaining-1)
                end
            end
        end
    end
    return table
end
end
