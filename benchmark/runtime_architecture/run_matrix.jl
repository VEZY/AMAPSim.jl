"""Run the bounded architecture experiment through a controlled Kaimon session.

Use a disposable process with an external deadline. No GUI, light or physiology
is run. Each case is checkpointed after each complete sample. Hashing is outside
clocks; ordinary MTG projection for the arena is inside the complete pipeline.
"""
module RuntimeArchitectureMatrix
if !isdefined(Main,:RuntimeArchitectureComparison)
    Base.include(Main,joinpath(@__DIR__,"compare.jl"))
end
if !isdefined(Main,:AMAPSimRuntimeParameters)
    Base.include(Main,joinpath(@__DIR__,"runtime_parameters.jl"))
end
const Comparison=Main.RuntimeArchitectureComparison
const RuntimeParameters=Main.AMAPSimRuntimeParameters
function run_matrix(;output,cases=((:rauh,8.0),(:merisier,6.0)),repetitions=2)
    Comparison.REPORT["metadata"]=Dict(
        "scope"=>"Full architecture growth; unchanged native geometry bookkeeping cadence; no explicit mesh/light/physiology; ordinary MTG projection charged; all fingerprints outside clocks",
        "seed"=>1,"cpu"=>Sys.CPU_NAME,"machine"=>Sys.MACHINE,
        "warm_rule"=>"Report complete samples with zero compilation and recompilation; first observation is retained separately and is not a fresh-process startup measurement")
    for (profile,stage) in cases
        for variant in (:current,:indexed,:shared,:arena)
            Comparison.run_case(profile,stage,variant;output,repetitions)
        end
        Comparison.run_case(profile,stage,:current;output,repetitions,
            prepare_parameters=RuntimeParameters.prepare_runtime_parameters,label="runtime_parameters")
        Comparison.run_case(profile,stage,:arena;output,repetitions,
            prepare_parameters=RuntimeParameters.prepare_runtime_parameters,label="arena_parameters")
    end
    return (;cases=length(cases),variants=6,observations_per_case=repetitions+1,output)
end
end
