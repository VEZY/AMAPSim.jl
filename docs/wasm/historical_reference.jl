module HistoricalReference
import AMAPSim
import JSON
import TOML
include(joinpath(pkgdir(AMAPSim), "dev", "native", "native.jl"))

include("profiles.jl")

# Independent of the compiled code and its table. Keep the fixture local to
# the test run and stream one case at a time in the Node comparison.
function record(io, model, stage, seed)
    plant = model.plant
    rows = sum(a -> a.active ? max(1,length(a.organ_ids)) : 0, plant.axes)
    axes = count(a -> a.active, plant.axes)
    organs = count(o -> o.active, plant.organs)
    emit(xs) = foreach(x -> write(io, htol(Float64(x))), xs)
    emit((stage, seed, rows, axes, organs, plant.rng.draws))
    for (id, axis) in enumerate(plant.axes)
        axis.active || continue
        bearer = axis.parent == 0 ? 0 : plant.sites[axis.bearer_site].axis_organ
        head = (id, axis.parent, bearer, axis.order, axis.initial_age-1, axis.birth)
        if isempty(axis.organ_ids)
            emit(head)
            emit((0, axis.initial_age-1, length(axis.gu_ids)))
            emit(ntuple(_ -> 0., 18))
        end
        for (rank, oid) in enumerate(axis.organ_ids)
            organ = plant.organs[oid]
            site = plant.sites[organ.site]
            @assert organ.active
            emit(head)
            emit((rank, site.reference_age, plant.growth_units[site.gu].index))
            emit(organ.base)
            emit(organ.tip)
            emit((organ.diameter_bottom, organ.diameter_top))
            foreach(emit, organ.frame)
            emit((organ.length,))
        end
    end
end

function adjusted_rauh(input, branching, leaf_angle)
    # Reparse a copy so LP64 geometry also sees the original degree units.
    p = AMAPSim.read_parameters(input)
    probability = first(p.lateral_productions).global_parameters.axillary_probability
    @assert probability.source_values == [1, 1, 0]
    probability.source_values[1:2] .= branching / 100
    angle = p.axis.geometry.initial_organ_insertion_angle
    @assert angle.source_positions[end] == 80 && angle.source_values[end] == 45
    angle.source_values[end] = leaf_angle
    io = AMAPSim._write_legacy_parameters(IOBuffer(), p)
    return AMAPSim.read_parameters(seekstart(io))
end

# (seed, branching percent, leaf insertion in degrees). Include both limits,
# the guide's comparison and mixed changes on other seeds.
const RAUH_TRIALS = [(1, 60, 45), (2, 60, 45), (1, 0, 45), (1, 100, 5),
                     (100, 100, 120), (70, 60, 90), (27, 95, 115), (43, 5, 15)]

function generate(path, spec; seeds=1:100)
    cpp = TOML.parsefile(joinpath(FIXTURES, "reference.toml"))
    fixture = only(case for case in cpp["cases"] if case["name"] == spec.name)
    trials = spec.name == "rauh" ? RAUH_TRIALS : NTuple{3,Int}[]
    write(path * ".cases.json", JSON.json((; fixture, seeds=collect(seeds), trials,
        atol=cpp["absolute_tolerance"], rtol=cpp["relative_tolerance"])))
    input = joinpath(FIXTURES, spec.file)
    parameters = AMAPSim.read_parameters(input)
    open(path,"w") do io
        function series(parameters, seed)
            model = NativeAMAP.NativeModel(parameters; seed)
            for stage in 1:spec.stages
                NativeAMAP.advance_to!(model, stage)
                record(io, model, stage, seed)
            end
        end
        for seed in seeds
            series(parameters, seed)
        end
        for (seed, branching, angle) in trials
            series(adjusted_rauh(input, branching, angle), seed)
        end
    end
    return spec.stages * (length(seeds) + length(trials))
end
end
