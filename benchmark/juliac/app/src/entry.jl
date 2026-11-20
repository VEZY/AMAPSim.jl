# All preparation uses the same maintained fixture and canonical PSE execution.
import PlantSimEngine as PSE
include("fixture.jl")
const F = DownstreamAMAPSimFixture
include("case.jl")
const CONFIGS = map(MATRIX_CASES) do case
    input = case.profile === :branch46 ?
        joinpath(F.ROOT,"test","fixtures","native_arena","branch46.fpa") :
        joinpath(F.ROOT,"test","fixtures","native_originals","merisier.fpa")
    F.config(; nplants=case.nplants,steps=case.steps,outputs=case.outputs,
        increment=case.increment,seed=case.seed,input)
end
const CONFIG = CONFIGS.branch46_1_all
include("encoding.jl")
include("observations.jl")
include("prepare.jl")
const _GEOMETRY_PREPARATION = Ref{Any}(map(prepare_geometry_domain, CONFIGS))
const _GEOMETRY_TYPES = let types = DataType[]
    for evidence in values(_GEOMETRY_PREPARATION[]), T in fieldtypes(evidence.geometry_types)
        T in types || push!(types,T)
    end
    Tuple{types...}
end
const _MATRIX_GEOMETRY_CHECKS = map(_GEOMETRY_PREPARATION[]) do evidence
    check = evidence.geometry_check
    (equal_cross_type=check.equal_cross_type,equal_invalidations=check.equal_invalidations,
        ordinary_changed_invalidations=check.ordinary_changed_invalidations,
        admitted_changed_invalidations=check.admitted_changed_invalidations,
        original_trajectory_untouched=check.original_trajectory_untouched)
end
const _GEOMETRY_PREPARATION_CHECKS = _MATRIX_GEOMETRY_CHECKS.branch46_1_all
F.Adapter._native_geometry_types(::F.Adapter.NativeArchitecture) = Val(_GEOMETRY_TYPES)
const PREPARED_CASES = map(prepare_finite_case, CONFIGS, _GEOMETRY_PREPARATION[])
_GEOMETRY_PREPARATION[] = nothing
const PREPARED = PREPARED_CASES.branch46_1_all
const FIXTURE = PREPARED.fixture
const SIMULATION = PREPARED.simulation

function _run_case!(prepared, config)
    simulation, fixture = prepared.simulation, prepared.fixture
    PSE.current_step(simulation) == 0 || return Cint(1)
    emit_ordinary(Core.stdout,simulation,fixture,config)
    for _ in 1:config.steps
        PSE.step!(simulation)
        emit_ordinary(Core.stdout,simulation,fixture,config)
    end
    return Cint(0)
end

function (@main)(args)
    length(args) <= 1 || return Cint(2)
    selected = isempty(args) ? "branch46-1-all" : args[1]
    if selected == "branch46-1-all"
        return _run_case!(PREPARED_CASES.branch46_1_all,CONFIGS.branch46_1_all)
    elseif selected == "branch46-1-none"
        return _run_case!(PREPARED_CASES.branch46_1_none,CONFIGS.branch46_1_none)
    elseif selected == "branch46-4-all"
        return _run_case!(PREPARED_CASES.branch46_4_all,CONFIGS.branch46_4_all)
    elseif selected == "branch46-4-none"
        return _run_case!(PREPARED_CASES.branch46_4_none,CONFIGS.branch46_4_none)
    elseif selected == "merisier"
        return _run_case!(PREPARED_CASES.merisier,CONFIGS.merisier)
    end
    return Cint(2)
end
