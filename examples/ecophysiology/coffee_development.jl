# Rubi-specific conversion between thermal time and AMAPSim's relative
# rhythms. The temperature response itself is shared with other plants.
"""
    thermal_profile(; base_temperature_C=10., trunk=300., primary=nothing, secondary=nothing)

Return `clock` and `parameters` for `run_days` or `run_example`. Phyllochrons
are degree-days per metamer on an active axis. One opposite leaf pair counts
once. By default the lateral axes keep their FPA rhythms relative to the trunk.

The base temperature comes from DynACof.jl v1.0.0 (`MinTT`). Its application
to vegetative growth and the illustrative trunk phyllochron need testing
against Rubi observations.
"""
function thermal_profile(; base_temperature_C=10., trunk=300., primary=nothing, secondary=nothing)
    phyllochron(x) = x isa Real && !(x isa Bool) && isfinite(x) && x > 0 ?
        Float64(x) : throw(ArgumentError("provide a positive finite phyllochron in °C d"))
    parameters = Rubi.coffee_parameters()
    # One stage spans eight active trunk tests in the Rubi profile. Retain
    # the virtual coordinate used by leaf expansion and other existing laws.
    scale = phyllochron(trunk) / AMAPSim.growth_unit_timing(parameters, 0).time_per_test
    clock = ThermalDevelopment(; base_temperature_C, degree_days_per_stage=scale)
    isnothing(primary) && isnothing(secondary) && return (; clock, parameters)

    # Rubi keeps PA fixed. The FPA curves use zero-based reference ages.
    # Override only wood PA2/PA3. PA4 schedules the leaf products.
    axis = parameters.axis
    original = axis.growth.local_growth_rhythm
    rates = copy(original.values)
    for (age, interval) in ((1, primary), (2, secondary))
        isnothing(interval) && continue
        tests = AMAPSim.growth_unit_timing(parameters, age).test_count
        index = only(findall(==(age), original.positions))
        rates[index] = scale / (phyllochron(interval) * tests)
    end
    rhythm = AMAPSim.ParameterCurve(original.positions, rates; interpolation=original.interpolation)
    growth = AMAPSim.ParameterGroup(merge(axis.growth.values, (local_growth_rhythm=rhythm,)))
    updated = AMAPSim.AxisParameters(axis.topology, axis.differentiation, growth, axis.geometry)
    parameters = AMAPSimParameters(parameters.source, parameters.initialization, updated,
        parameters.lateral_productions, parameters.legacy)
    return (; clock, parameters)
end

function checked_temperatures(values)
    values isa Union{Tuple,AbstractVector} && !isempty(values) &&
        all(x -> x isa Real && !(x isa Bool) && isfinite(x), values) ||
        throw(ArgumentError("provide a nonempty sequence of finite air temperatures in °C"))
    return collect(Float64, values)
end

"""
    run_days(temperature_C; clock, parameters)

Run potential Rubi architecture from virtual age zero with one mean air
temperature per day. Count newly emitted internodes by physiological age,
cumulatively, without light or carbon limitation. Day 1 is the first
forcing row, independent of the field planting date.
"""
function run_days(temperature_C; clock, parameters)
    temperatures = checked_temperatures(temperature_C)
    environment = [(; T, duration=Day(1), duration_seconds=86400.) for T in temperatures]
    topology = build_initial_topology(parameters)
    applications = (ModelSpec(clock; name=:physical_development, on=Many(scale=:Plant)),)
    model = build_model(topology; parameters, seed=UInt64(Rubi.CANONICAL_SEED),
        development_increment=0., development_increment_contract=AMAPSim.DEVELOPMENT_INCREMENT_CONTRACT,
        environment, applications)
    simulation = PSE.run!(model; steps=0, outputs=:none)
    s = PSE.model_status(model, topology.plant)
    counts = zeros(Int, 3)
    days = map(eachindex(temperatures)) do day
        previous = length(s.event_trace)
        PSE.step!(simulation)
        for i in previous+1:length(s.event_trace)
            e = s.event_trace[i]
            hasproperty(e, :organ_symbol) && e.organ_symbol === :Internode || continue
            node = PSE.source_node(model, e.organ_id)
            counts[Int(node[:PhysiologicalAge])] += 1
        end
        (; day, temperature_C=temperatures[day], timing(s)..., stage=s.development_time,
            trunk=counts[1], primary=counts[2], secondary=counts[3])
    end
    return (; days, model, simulation, topology)
end

timing(s) = (; development_increment=s.development_increment,
    thermal_time_increment=hasproperty(s, :thermal_time_increment) ? s.thermal_time_increment : nothing,
    thermal_time=hasproperty(s, :cumulative_degree_seconds) ? s.cumulative_degree_seconds / 86400 : nothing)
