module CherryReference
import AMAPSim
import JSON
import TOML
include(joinpath(pkgdir(AMAPSim), "dev", "native", "native.jl"))

const FILE = joinpath(pkgdir(AMAPSim), "test", "fixtures", "native_originals", "merisier.fpa")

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
            emit((0, axis.initial_age-1, 0))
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

function generate(path; seeds=1:100)
    cpp = TOML.parsefile(joinpath(dirname(FILE), "reference.toml"))
    fixture = only(case for case in cpp["cases"] if case["name"] == "merisier")
    write(path * ".cpp.json", JSON.json((; fixture,
        atol=cpp["absolute_tolerance"], rtol=cpp["relative_tolerance"])))
    parameters = AMAPSim.read_parameters(FILE)
    open(path,"w") do io
        for seed in seeds
            model = NativeAMAP.NativeModel(parameters; seed)
            for stage in 1:6
                NativeAMAP.advance_to!(model, stage)
                record(io, model, stage, seed)
            end
        end
    end
    return 6 * length(seeds)
end
end
