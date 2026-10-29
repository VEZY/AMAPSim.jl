"""Matched native resource-control measurements; load through Kaimon in the test environment.

Before including, set ENV["AMAPSIM_NATIVE_BASELINE"] to the native directory
extracted from Git commit 5ff5dce. The baseline stays independent of this checkout.
"""
module NativeGrowthControlBenchmark
using AMAPSim, Statistics, TOML, SHA
const ROOT = pkgdir(AMAPSim)
const CPU_CLOCK_TICKS_PER_SECOND = Sys.iswindows() ? 1_000.0 : 1_000_000.0
include(joinpath(ROOT, "test", "native_growth_allocation_checks.jl"))
const Candidate = NativeGrowthAllocationChecks.Native
module FrozenBaseline
const DIRECTORY = get(ENV, "AMAPSIM_NATIVE_BASELINE", "")
isfile(joinpath(DIRECTORY, "native.jl")) || error(
    "Set AMAPSIM_NATIVE_BASELINE to the native directory extracted from Git 5ff5dce")
include(joinpath(DIRECTORY, "native.jl"))
end
const Baseline = FrozenBaseline.NativeAMAP

function metric(f)
    before = ccall(:clock, Culong, ())
    t = @timed Base.invokelatest(f)
    return t.value, Dict("cpu_seconds"=>Float64(ccall(:clock, Culong, ())-before)/CPU_CLOCK_TICKS_PER_SECOND,
        "seconds"=>t.time, "allocated_bytes"=>t.bytes, "gc_seconds"=>t.gctime,
        "compile_seconds"=>t.compile_time, "recompile_seconds"=>t.recompile_time)
end

function perform(parameters, horizon, variant, steps)
    if variant === :baseline
        model = Baseline.NativeModel(parameters; seed=1)
        for _ in 1:steps
            Baseline.advance_to!(model, model.plant.time+horizon/steps; geometry=true)
        end
        return model
    end
    model = Candidate.NativeModel(parameters; seed=1)
    control = variant === :no_policy ? nothing : Candidate.GrowthControl()
    for _ in 1:steps
        Candidate.advance_to!(model, model.plant.time+horizon/steps;
            growth_control=control, geometry=true)
    end
    return model
end

function execute_case(input, horizon; output_path, steps=4, warm_samples=3)
    steps>0 && warm_samples>0 || throw(ArgumentError("positive steps/samples required"))
    ispath(output_path) && error("Preserve existing measurements: $output_path")
    parameters = AMAPSim.read_parameters(input)
    hashes(directory) = Dict(name=>bytes2hex(sha256(read(joinpath(directory,name))))
        for name in readdir(directory) if endswith(name,".jl"))
    report = Dict{String,Any}("complete"=>false, "input"=>input,
        "input_sha256"=>bytes2hex(sha256(read(input))), "horizon"=>Float64(horizon),
        "steps"=>steps, "julia"=>string(VERSION), "rows"=>Any[],
        "candidate_source_sha256"=>hashes(joinpath(ROOT,"dev","native")),
        "baseline_source_sha256"=>hashes(FrozenBaseline.DIRECTORY),
        "benchmark_sha256"=>bytes2hex(sha256(read(@__FILE__))),
        "clock_contract"=>"Fresh initialization+growth+analytic geometry at equal boundaries. No PSE or carbon history model in clock. Three variants share actual native results/RNG/events/trace. First observation excluded; order rotates.")
    save() = open(output_path,"w") do io; TOML.print(io,report;sorted=true); end
    expected = nothing
    variants = (:baseline, :no_policy, :accept)
    try
        for index in 0:warm_samples, offset in eachindex(variants)
            variant = variants[mod1(index+offset,length(variants))]
            GC.gc()
            model, time = metric(()->perform(parameters,horizon,variant,steps))
            state = NativeGrowthAllocationChecks.native_snapshot(model)
            expected===nothing && (expected=state)
            equal = isequal(state,expected)
            push!(report["rows"], Dict("variant"=>string(variant), "sample"=>index,
                "equal_full_native_state"=>equal, "metric"=>time))
            save()
            @assert equal "Native architecture, RNG, events or trace differ"
            index==0 || @assert(time["compile_seconds"]==time["recompile_seconds"]==0)
        end
        report["warm_summary"] = Dict(string(v)=>Dict(k=>median(row["metric"][k]
            for row in report["rows"] if row["variant"]==string(v) && row["sample"]>0)
            for k in keys(first(report["rows"])["metric"])) for v in variants)
        report["complete"] = true
        save()
    catch error
        report["failure"]=sprint(showerror,error,catch_backtrace());save();rethrow()
    end
    return report
end
end
